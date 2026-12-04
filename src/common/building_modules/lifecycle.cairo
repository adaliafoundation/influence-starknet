use cubit::f64::{Fixed, FixedTrait, ONE};
use influence::{components, config};
use influence::components::{
    Building, BuildingTrait, BuildingModules, BuildingModule, ModuleInstallation, Crew, CrewTrait,
    Ship, ShipTrait, Celestial, Inventory, InventoryTrait, Delivery
};
use influence::components::modifier_type::types as modifiers;
use influence::common::{
    crew::{CrewDetails, CrewDetailsTrait}, source_allocations::SourceAllocation, inventory,
    logistics, position, math::RoundedDivTrait
};
use influence::types::{Entity, EntityTrait, Context, InventoryItem, InventoryItemTrait};
use influence::common::source_allocations;
use super::{catalog, initialize, module_at, building_type, assert_settled, production_building};

fn clear_installation(building: Entity) {
    components::set::<
        ModuleInstallation
    >(
        building.path(),
        ModuleInstallation {
            operation_id: 0,
            slot: 0,
            module_type: 0,
            finish_time: 0,
            arrival_time: 0,
            asteroid: 0,
            lot: 0
        }
    );
}

fn owner(building: Entity, caller: Entity, context: Context, ready: bool) -> CrewDetails {
    assert(super::enabled(), 'building modules disabled');
    let mut crew = CrewDetailsTrait::new(caller);
    if ready {
        crew.assert_all_ready_within(context.caller, context.now);
    } else {
        crew.assert_delegated_to(context.caller);
    }
    caller.assert_controls(building);
    components::get::<Building>(building.path()).expect('building not found').assert_operational();
    crew
}

fn travel(building: Entity, ref crew: CrewDetails, now: u64) -> u64 {
    let (asteroid, lot) = building.to_position();
    assert(
        crew.asteroid_id() == asteroid && lot != 0 && crew.lot_id() != 0,
        'invalid module crew location'
    );
    let celestial = components::get::<
        Celestial
    >(EntityTrait::new(config::entities::ASTEROID, asteroid).path())
        .expect('asteroid not found');
    let hopper = crew.bonus(modifiers::HOPPER_TRANSPORT_TIME, now);
    let distance = crew.bonus(modifiers::FREE_TRANSPORT_DISTANCE, now);
    position::hopper_travel_time(crew.lot_id(), lot, celestial.radius, hopper, distance)
}

fn busy(ref crew: CrewDetails, now: u64, duration: u64) {
    let mut data = crew.component;
    data.add_busy(now, duration);
    components::set::<Crew>(crew.entity.path(), data);
    let (ship, mut ship_data) = crew.ship();
    if ship != crew.entity {
        ship_data.extend_ready(data.ready_at);
        components::set::<Ship>(ship.path(), ship_data);
    }
}

fn start(
    building: Entity,
    slot: u64,
    module_type: u64,
    sources: Span<SourceAllocation>,
    caller: Entity,
    context: Context
) -> ModuleInstallation {
    let mut crew = owner(building, caller, context, true);
    let mut layout = initialize(building);
    assert(
        components::get::<ModuleInstallation>(building.path()).is_none(), 'installation pending'
    );
    super::assert_can_install(building, slot, module_type);
    if production_building(building) {
        assert_settled(building, context.now);
    }
    let recipe = catalog::recipe(module_type);
    let supplied = source_allocations::consume(
        sources, recipe.inputs, building, ref crew, context.now
    );
    let material_path = array![building.into(), super::materials_slot(slot).into()].span();
    if let Option::Some(previous) = components::get::<Inventory>(material_path) {
        previous.assert_empty();
    }
    let mut materials = InventoryTrait::new(influence::components::inventory_type::types::MODULE_MATERIALS);
    inventory::add_unchecked(ref materials, recipe.inputs);
    materials.disable();
    components::set::<Inventory>(material_path, materials);
    let crew_travel = travel(building, ref crew, context.now);
    let bonus = crew.bonus(modifiers::CONSTRUCTION_TIME, context.now);
    let (work, _) = influence::systems::production::helpers::time(
        recipe.time, 0, false, FixedTrait::ONE(), bonus
    );
    let start = crew.component.busy_until(context.now);
    let ready = cmp::max(supplied.ready_delay, crew_travel);
    let (asteroid, lot) = building.to_position();
    layout.nonce += 1;
    let installation = ModuleInstallation {
        operation_id: layout.nonce,
        slot,
        module_type,
        finish_time: start + ready + work,
        arrival_time: start + supplied.ready_delay,
        asteroid,
        lot
    };
    assert(installation.finish_time <= logistics::MAX_FINISH, 'module finish exceeds limit');
    components::set::<BuildingModules>(building.path(), layout);
    components::set::<ModuleInstallation>(building.path(), installation);
    busy(ref crew, context.now, ready + work.div_ceil(8) + crew_travel);
    installation
}

fn finish(
    building: Entity, operation_id: u64, caller: Entity, context: Context
) -> ModuleInstallation {
    owner(building, caller, context, false);
    let install = components::get::<ModuleInstallation>(building.path())
        .expect('no module installation');
    assert(
        install.operation_id == operation_id && context.now >= install.finish_time,
        'installation not finished'
    );
    super::assert_can_install(building, install.slot, install.module_type);
    let module = BuildingModule {
        module_type: install.module_type, virtual: false
    };
    components::set::<BuildingModule>(array![building.into(), install.slot.into()].span(), module);
    super::activate_equipment(building, module, install.slot);
    clear_installation(building);
    install
}

fn recovered(building: Entity, slot: u64, virtual: bool, bonus: Fixed) -> Span<InventoryItem> {
    let mut items = array![];
    if virtual {
        return items.span();
    }
    assert(!bonus.sign && bonus.mag != 0, 'invalid recovery bonus');
    let loss = FixedTrait::new(ONE / 4, false) / bonus;
    assert(loss.mag <= ONE, 'recovery loss exceeds payment');
    let path = array![building.into(), super::materials_slot(slot).into()].span();
    let paid = components::get::<Inventory>(path).expect('module materials missing');
    assert(paid.status == 0, 'module materials unlocked');
    for input in paid.contents {
        let amount: u64 = (FixedTrait::new_unscaled(*input.amount, false) * loss)
            .ceil()
            .try_into()
            .unwrap();
        let amount = *input.amount - amount;
        if amount > 0 {
            items.append(InventoryItemTrait::new(*input.product, amount));
        }
    };
    let mut cleared = InventoryTrait::new(influence::components::inventory_type::types::MODULE_MATERIALS);
    cleared.disable();
    components::set::<Inventory>(path, cleared);
    items.span()
}

fn recover(
    building: Entity,
    asteroid: u64,
    lot: u64,
    departure: u64,
    items: Span<InventoryItem>,
    destination: Entity,
    destination_slot: u64,
    ref crew: CrewDetails,
    now: u64
) -> (Entity, u64) {
    if items.is_empty() {
        return (EntityTrait::new(0, 0), 0);
    }
    source_allocations::assert_accessible(destination, destination_slot, true);
    let (dest_ast, dest_lot) = destination.to_position();
    assert(dest_ast == asteroid && dest_lot != 0, 'invalid recovery location');
    let celestial = components::get::<
        Celestial
    >(EntityTrait::new(config::entities::ASTEROID, asteroid).path())
        .expect('asteroid not found');
    let hopper = crew.bonus(modifiers::HOPPER_TRANSPORT_TIME, now);
    let distance = crew.bonus(modifiers::FREE_TRANSPORT_DISTANCE, now);
    let travel = position::hopper_travel_time(lot, dest_lot, celestial.radius, hopper, distance);
    let path = array![destination.into(), destination_slot.into()].span();
    let inventory = components::get::<Inventory>(path).expect('inventory not found');
    let handling = logistics::incoming(
        destination, destination_slot, inventory, items, logistics::context(crew.entity, now)
    );
    let finish_time = departure + travel + handling;
    crew.entity.assert_can_until(destination, config::permissions::ADD_PRODUCTS, finish_time);
    let delivery = EntityTrait::new(
        config::entities::DELIVERY, influence::entities::next_id(config::entities::DELIVERY.into())
    );
    assert(logistics::new_delivery(delivery), 'invalid recovery cutover');
    components::set::<
        Delivery
    >(
        delivery.path(),
        Delivery {
            status: influence::components::delivery::statuses::SENT,
            origin: building,
            origin_slot: 0,
            dest: destination,
            dest_slot: destination_slot,
            finish_time,
            contents: items
        }
    );
    (delivery, handling)
}

fn cancel(
    building: Entity,
    operation_id: u64,
    destination: Entity,
    destination_slot: u64,
    caller: Entity,
    context: Context
) -> Entity {
    // Cancellation does not require the installing crew to have become ready again.
    let mut crew = owner(building, caller, context, false);
    let install = components::get::<ModuleInstallation>(building.path())
        .expect('no module installation');
    assert(install.operation_id == operation_id, 'wrong installation operation');
    let bonus = crew.bonus(modifiers::DECONSTRUCTION_YIELD, context.now);
    let items = recovered(building, install.slot, false, bonus);
    let (delivery, _) = recover(
        building,
        install.asteroid,
        install.lot,
        cmp::max(context.now, install.arrival_time),
        items,
        destination,
        destination_slot,
        ref crew,
        context.now
    );
    clear_installation(building);
    delivery
}

fn dismantle(
    building: Entity,
    slot: u64,
    destination: Entity,
    destination_slot: u64,
    caller: Entity,
    context: Context
) -> Entity {
    let mut crew = owner(building, caller, context, true);
    initialize(building);
    assert(
        components::get::<ModuleInstallation>(building.path()).is_none(), 'installation pending'
    );
    assert(slot > 0 && slot <= catalog::slots(building_type(building)), 'invalid module slot');
    let module = module_at(building, slot);
    assert(module.module_type != 0, 'module slot empty');
    let crew_travel = travel(building, ref crew, context.now);
    components::set::<
        BuildingModule
    >(array![building.into(), slot.into()].span(), super::empty_module());
    super::assert_removal_fits(building, module, slot, caller, context.now);
    let bonus = crew.bonus(modifiers::DECONSTRUCTION_YIELD, context.now);
    let items = recovered(building, slot, module.virtual, bonus);
    let (asteroid, lot) = building.to_position();
    let (delivery, handling) = recover(
        building,
        asteroid,
        lot,
        crew.component.busy_until(context.now) + crew_travel,
        items,
        destination,
        destination_slot,
        ref crew,
        context.now
    );
    busy(ref crew, context.now, crew_travel * 2 + handling);
    delivery
}
