use influence::common::crew::{CrewDetailsTrait, CrewDetails};
use influence::common::building_modules;
use cubit::f64::{FixedTrait, ONE};
use influence::{components, config};
use influence::common::{
    building_modules::{catalog, lifecycle}, source_allocations::{SourceAllocation}, inventory,
    logistics
};
use influence::components::{
    Building, BuildingModules, BuildingModule, ModuleInstallation, Processor, ProcessorTrait,
    ProductType, Inventory, InventoryTrait, InventoryLogistics, LogisticsApproval, Location,
    LocationTrait, Control, ControlTrait, Crew, Delivery
};
use influence::types::{
    Entity, EntityTrait, InventoryItem, InventoryItemTrait, InventoryContentsTrait
};
use influence::test::{helpers, mocks};
use influence::components::modifier_type::types as modifiers;

fn setup() -> (Entity, Entity, Entity) {
    helpers::init();
    mocks::constants();
    config::set('INVENTORY_V2_ENABLED', 1);
    config::set('BUILDING_MODULES_ENABLED', 1);
    influence::test::module_config::seed();
    let asteroid = mocks::asteroid();
    let crew = mocks::delegated_crew(1, 'PLAYER');
    let habitat = mocks::public_habitat(crew, 1);
    let refinery = mocks::public_refinery(crew, 2);
    let warehouse = mocks::public_warehouse(crew, 3);
    components::set::<
        Location
    >(habitat.path(), LocationTrait::new(EntityTrait::from_position(asteroid.id, 500)));
    components::set::<
        Location
    >(refinery.path(), LocationTrait::new(EntityTrait::from_position(asteroid.id, 500)));
    components::set::<
        Location
    >(warehouse.path(), LocationTrait::new(EntityTrait::from_position(asteroid.id, 1000)));
    components::set::<Location>(crew.path(), LocationTrait::new(habitat));
    mocks::modifier_type(modifiers::CONSTRUCTION_TIME);
    mocks::modifier_type(modifiers::DECONSTRUCTION_YIELD);
    mocks::modifier_type(modifiers::INVENTORY_MASS_CAPACITY);
    mocks::modifier_type(modifiers::INVENTORY_VOLUME_CAPACITY);
    mocks::modifier_type(modifiers::HOPPER_TRANSPORT_TIME);
    mocks::modifier_type(modifiers::FREE_TRANSPORT_DISTANCE);
    let info = starknet::get_tx_info().unbox();
    components::set::<
        LogisticsApproval
    >(
        array!['Active'].span(),
        LogisticsApproval {
            transaction_hash: info.transaction_hash,
            account: info.account_contract_address,
            max_delay: 10000000,
            delay: 0,
            active: true
        }
    );
    (crew, refinery, warehouse)
}

fn supply(warehouse: Entity, module_type: u64) -> Span<SourceAllocation> {
    let recipe = catalog::recipe(module_type);
    for item in recipe
        .inputs {
            components::set::<
                ProductType
            >(array![(*item.product).into()].span(), ProductType { mass: 1, volume: 1 });
        };
    let path = array![warehouse.into(), 2].span();
    let mut data = components::get::<Inventory>(path).unwrap();
    inventory::add_unchecked(ref data, recipe.inputs);
    components::set::<Inventory>(path, data);
    array![SourceAllocation { inventory: warehouse, slot: 2, items: recipe.inputs }].span()
}

fn paid(module_type: u64) -> BuildingModule {
    BuildingModule { module_type, virtual: false }
}

#[test]
#[available_gas(30000000)]
fn building_modules_legacy_grants_are_lazy_and_never_regranted() {
    let (_, building, _) = setup();
    assert(components::get::<BuildingModules>(building.path()).is_none(), 'unexpected migration');
    assert(building_modules::module_at(building, 1).virtual, 'legacy grant missing');
    assert(
        building_modules::production_bonus(building, FixedTrait::ONE()).mag == ONE, 'legacy nerfed'
    );
    building_modules::initialize(building);
    components::set::<
        BuildingModule
    >(array![building.into(), 1].span(), building_modules::empty_module());
    building_modules::initialize(building);
    assert(building_modules::module_at(building, 1).module_type == 0, 'virtual grant repeated');
    assert(
        building_modules::production_bonus(building, FixedTrait::ONE()).mag == ONE * 2 / 3,
        'wrong base rate'
    );
}

#[test]
#[available_gas(30000000)]
fn building_modules_planned_sites_use_new_rules_and_under_construction_is_legacy() {
    let (_, building, _) = setup();
    let mut data = components::get::<Building>(building.path()).unwrap();
    data.status = 2;
    components::set::<Building>(building.path(), data);
    assert(building_modules::module_at(building, 1).virtual, 'construction uncompensated');
    data.status = 1;
    components::set::<Building>(building.path(), data);
    building_modules::start_new_building(building);
    data.status = 3;
    components::set::<Building>(building.path(), data);
    assert(
        building_modules::module_at(building, 1).module_type == 0, 'new construction compensated'
    );
}

#[test]
#[available_gas(150000000)]
fn building_modules_install_finish_transfer_and_paid_recovery() {
    let (crew, building, warehouse) = setup();
    let sources = supply(warehouse, 306);
    let install = lifecycle::start(building, 2, 306, sources, crew, mocks::context('PLAYER'));
    assert(
        install.operation_id == 1 && install.arrival_time <= install.finish_time,
        'bad installation timing'
    );
    assert(building_modules::setup_divisor(building) == 1, 'pending module active');
    let other = mocks::delegated_crew(2, 'OTHER');
    components::set::<Control>(building.path(), ControlTrait::new(other));
    starknet::testing::set_block_timestamp(install.finish_time);
    lifecycle::finish(building, install.operation_id, other, mocks::context('OTHER'));
    assert(building_modules::setup_divisor(building) == 2, 'module not active');
    assert(
        components::get::<ModuleInstallation>(building.path()).is_none(), 'installation retained'
    );
    let items = lifecycle::recovered(building, 2, false, FixedTrait::ONE());
    assert(items.amount_of(213) == 8, 'computer loss rounding');
    assert(items.amount_of(149) == 2, 'vessel loss rounding');
}

#[test]
#[available_gas(150000000)]
fn building_modules_cancel_waits_for_arrivals_and_return_survives_origin_changes() {
    let (crew, building, warehouse) = setup();
    let sources = supply(warehouse, 306);
    let source_path = array![warehouse.into(), 2].span();
    let mut queue = logistics::read(source_path);
    queue.handling_ready_at = starknet::get_block_timestamp() + 5000;
    components::set::<InventoryLogistics>(source_path, queue);
    let install = lifecycle::start(building, 2, 306, sources, crew, mocks::context('PLAYER'));
    let busy_before = components::get::<Crew>(crew.path()).unwrap().ready_at;
    let delivery = lifecycle::cancel(
        building, install.operation_id, warehouse, 2, crew, mocks::context('PLAYER')
    );
    let returned = components::get::<Delivery>(delivery.path()).unwrap();
    assert(returned.finish_time > install.arrival_time, 'return departed before arrival');
    assert(
        components::get::<ModuleInstallation>(building.path()).is_none(),
        'cancellation lock remains'
    );
    assert(building_modules::module_at(building, 2).module_type == 0, 'cancelled slot occupied');
    assert(
        components::get::<Crew>(crew.path()).unwrap().ready_at == busy_before,
        'cancel refunded crew time'
    );
    let mut original = components::get::<Building>(building.path()).unwrap();
    original.status = 1;
    components::set::<Building>(building.path(), original);
    components::set::<Control>(building.path(), ControlTrait::new(EntityTrait::new(1, 999)));
    starknet::testing::set_block_timestamp(returned.finish_time);
    let mut state = influence::systems::deliveries::ReceiveDelivery::contract_state_for_testing();
    influence::systems::deliveries::ReceiveDelivery::run(
        ref state, delivery, crew, mocks::context('PLAYER')
    );
    let destination = components::get::<Inventory>(source_path).unwrap();
    assert(
        destination.contents.amount_of(213) == returned.contents.amount_of(213),
        'return not received'
    );
    assert(logistics::read(source_path).incoming_operations == 0, 'return commitment retained');
}

#[test]
#[available_gas(100000000)]
fn building_modules_virtual_removal_has_no_return_or_regrant() {
    let (crew, building, _) = setup();
    let delivery = lifecycle::dismantle(
        building, 1, EntityTrait::new(0, 0), 0, crew, mocks::context('PLAYER')
    );
    assert(delivery.id == 0, 'virtual material recovery');
    assert(building_modules::module_at(building, 1).module_type == 0, 'virtual regrant');
    building_modules::assert_no_modules(building);
}

#[test]
#[available_gas(35000000)]
fn building_modules_equipment_membership_preserves_gaps() {
    let (_, building, _) = setup();
    building_modules::initialize(building);
    let module = paid(303);
    components::set::<BuildingModule>(array![building.into(), 2].span(), module);
    building_modules::activate_equipment(building, module, 2);
    components::set::<
        BuildingModule
    >(array![building.into(), 1].span(), building_modules::empty_module());
    assert(building_modules::active_slot(building, 1, 3), 'built in line missing');
    assert(!building_modules::active_slot(building, 2, 3), 'hole became active');
    assert(building_modules::active_slot(building, 3, 3), 'line renumbered');
    assert(
        components::get::<Processor>(array![building.into(), 3].span()).is_some(),
        'line not created'
    );
}

#[test]
#[available_gas(35000000)]
fn building_modules_storage_capacity_restores_and_cross_storage_is_separate() {
    let (_, _, warehouse) = setup();
    let path = array![warehouse.into(), 2].span();
    let original = influence::components::InventoryTypeTrait::by_type(10);
    assert(
        building_modules::inventory_config(path, 10).mass == original.mass, 'legacy storage shrank'
    );
    building_modules::initialize(warehouse);
    components::set::<
        BuildingModule
    >(array![warehouse.into(), 1].span(), building_modules::empty_module());
    assert(
        building_modules::inventory_config(path, 10).mass == original.mass / 2,
        'storage not reduced'
    );
    let tank = influence::components::InventoryType {
        mass: 200,
        volume: 400,
        modifiable: true,
        products: array![InventoryItemTrait::new(1, 4294967295)].span()
    };
    components::set::<influence::components::InventoryType>(array![19].span(), tank);
    components::set::<BuildingModule>(array![warehouse.into(), 2].span(), paid(1001));
    building_modules::activate_equipment(warehouse, paid(1001), 2);
    let cross = building_modules::inventory_config(array![warehouse.into(), 3].span(), 19);
    assert(
        cross.mass == 100 && cross.volume == 200 && cross.products.len() == 1,
        'cross-storage mask lost'
    );
    assert(
        building_modules::inventory_config(path, 10).mass == original.mass / 2,
        'storage types merged'
    );
}

#[test]
#[available_gas(50000000)]
fn building_modules_recovery_uses_q32_before_per_ingredient_rounding() {
    let (crew, building, warehouse) = setup();
    let sources = supply(warehouse, 306);
    lifecycle::start(building, 2, 306, sources, crew, mocks::context('PLAYER'));
    assert(
        lifecycle::recovered(building, 2, true, FixedTrait::ONE())
            .len() == 0,
        'virtual recovery'
    );
    let recovered = lifecycle::recovered(building, 2, false, FixedTrait::new(ONE * 5 / 4, false));
    assert(recovered.amount_of(213) == 8, 'bonus recovery rounding');
    assert(recovered.amount_of(149) == 2, 'atomic recovery rounding');
}

#[test]
#[available_gas(5000000)]
fn building_modules_sources_require_exact_totals_and_allow_split_products() {
    let a = SourceAllocation {
        inventory: EntityTrait::new(5, 1),
        slot: 2,
        items: array![InventoryItemTrait::new(1, 4)].span()
    };
    let b = SourceAllocation {
        inventory: EntityTrait::new(5, 2),
        slot: 2,
        items: array![InventoryItemTrait::new(1, 6)].span()
    };
    influence::common::source_allocations::validate(
        array![a, b].span(), array![InventoryItemTrait::new(1, 10)].span()
    );
    influence::common::source_allocations::validate(
        array![SourceAllocation { items: array![InventoryItemTrait::new(1, 10)].span(), ..a }]
            .span(),
        array![InventoryItemTrait::new(1, 10)].span()
    );
}

#[test]
#[available_gas(1000000)]
#[should_panic(expected: ('duplicate source inventory',))]
fn building_modules_duplicate_sources_rejected() {
    let a = SourceAllocation {
        inventory: EntityTrait::new(5, 1),
        slot: 2,
        items: array![InventoryItemTrait::new(1, 5)].span()
    };
    influence::common::source_allocations::validate(
        array![a, a].span(), array![InventoryItemTrait::new(1, 10)].span()
    );
}

#[test]
#[available_gas(1000000)]
#[should_panic(expected: ('source totals mismatch',))]
fn building_modules_short_allocation_rejected() {
    let a = SourceAllocation {
        inventory: EntityTrait::new(5, 1),
        slot: 2,
        items: array![InventoryItemTrait::new(1, 9)].span()
    };
    influence::common::source_allocations::validate(
        array![a].span(), array![InventoryItemTrait::new(1, 10)].span()
    );
}

#[test]
#[available_gas(100000000)]
#[should_panic(expected: ('installation pending',))]
fn building_modules_pending_installation_blocks_production() {
    let (crew, building, warehouse) = setup();
    lifecycle::start(building, 2, 306, supply(warehouse, 306), crew, mocks::context('PLAYER'));
    building_modules::assert_production_ready(building, 1, 3);
}

#[test]
#[available_gas(100000000)]
#[should_panic(expected: ('processor not ready',))]
fn building_modules_unsettled_production_blocks_installation() {
    let (crew, building, warehouse) = setup();
    let path = array![building.into(), 1].span();
    let mut job = components::get::<Processor>(path).unwrap();
    job.status = 1;
    job.finish_time = 1;
    components::set::<Processor>(path, job);
    lifecycle::start(building, 2, 306, supply(warehouse, 306), crew, mocks::context('PLAYER'));
}

#[test]
#[available_gas(30000000)]
#[should_panic(expected: ('remove modules first',))]
fn building_modules_demolition_checks_implicit_virtual_modules() {
    let (_, building, _) = setup();
    building_modules::assert_no_modules(building);
}

#[test]
#[available_gas(150000000)]
#[should_panic(expected: ('no module installation',))]
fn building_modules_install_finish_cannot_replay() {
    let (crew, building, warehouse) = setup();
    let install = lifecycle::start(
        building, 2, 306, supply(warehouse, 306), crew, mocks::context('PLAYER')
    );
    starknet::testing::set_block_timestamp(install.finish_time);
    lifecycle::finish(building, install.operation_id, crew, mocks::context('PLAYER'));
    lifecycle::finish(building, install.operation_id, crew, mocks::context('PLAYER'));
}

#[test]
#[available_gas(100000000)]
#[should_panic(expected: ('remaining storage too small',))]
fn building_modules_storage_removal_requires_contents_to_fit() {
    let (crew, _, warehouse) = setup();
    let path = array![warehouse.into(), 2].span();
    let mut data = components::get::<Inventory>(path).unwrap();
    data.mass = influence::components::InventoryTypeTrait::by_type(10).mass;
    components::set::<Inventory>(path, data);
    lifecycle::dismantle(warehouse, 1, warehouse, 2, crew, mocks::context('PLAYER'));
}

#[test]
#[available_gas(100000000)]
#[should_panic(expected: ('inventory obligations pending',))]
fn building_modules_storage_removal_rejects_incoming_commitments() {
    let (crew, _, warehouse) = setup();
    let path = array![warehouse.into(), 2].span();
    let mut state = logistics::read(path);
    state.incoming_operations = 1;
    components::set::<InventoryLogistics>(path, state);
    lifecycle::dismantle(warehouse, 1, warehouse, 2, crew, mocks::context('PLAYER'));
}

#[test]
#[available_gas(100000000)]
fn building_modules_storage_can_expand_while_handling_is_pending() {
    let (crew, _, warehouse) = setup();
    let sources = supply(warehouse, 101);
    let path = array![warehouse.into(), 2].span();
    let mut state = logistics::read(path);
    state.handling_ready_at = starknet::get_block_timestamp() + 1000;
    components::set::<InventoryLogistics>(path, state);
    let before = building_modules::inventory_config(path, 10).mass;
    let install = lifecycle::start(warehouse, 2, 101, sources, crew, mocks::context('PLAYER'));
    assert(building_modules::inventory_config(path, 10).mass == before, 'early capacity grant');
    starknet::testing::set_block_timestamp(install.finish_time);
    lifecycle::finish(warehouse, install.operation_id, crew, mocks::context('PLAYER'));
    assert(
        building_modules::inventory_config(path, 10).mass == before * 3 / 2,
        'capacity not installed'
    );
}

#[test]
#[available_gas(50000000)]
fn building_modules_civic_legacy_capacity_and_empty_layouts() {
    let (crew, _, _) = setup();
    let port = mocks::public_spaceport(crew, 10);
    let market = mocks::public_marketplace(crew, 11);
    let habitat = mocks::public_habitat(crew, 12);
    assert(building_modules::civic_capacity(port, 50) == 50, 'legacy port');
    assert(building_modules::civic_capacity(market, 20) == 20, 'legacy market');
    assert(building_modules::civic_capacity(habitat, 1000) == 1000, 'legacy habitat');
    let empty = BuildingModules { version: 1, nonce: 0 };
    components::set::<BuildingModules>(port.path(), empty);
    components::set::<BuildingModules>(market.path(), empty);
    components::set::<BuildingModules>(habitat.path(), empty);
    assert(building_modules::civic_capacity(port, 50) == 10, 'base port');
    assert(building_modules::civic_capacity(market, 20) == 5, 'base market');
    assert(building_modules::civic_capacity(habitat, 1000) == 250, 'base habitat');
    components::set::<BuildingModule>(array![habitat.into(), 1].span(), paid(908));
    assert(building_modules::crowding_threshold(habitat, 1000) == 750, 'communal threshold');
}

#[test]
#[available_gas(50000000)]
#[should_panic(expected: ('remaining dock too small',))]
fn building_modules_port_removal_requires_free_berths() {
    let (crew, _, _) = setup();
    let port = mocks::public_spaceport(crew, 10);
    building_modules::initialize(port);
    let mut dock = components::get::<influence::components::Dock>(port.path()).unwrap();
    dock.docked_ships = 41;
    components::set::<influence::components::Dock>(port.path(), dock);
    components::set::<
        BuildingModule
    >(array![port.into(), 1].span(), building_modules::empty_module());
    building_modules::assert_removal_fits(
        port, paid(701), 1, crew, starknet::get_block_timestamp()
    );
}

#[test]
#[available_gas(100000000)]
#[should_panic(expected: ('installation not finished',))]
fn building_modules_installation_cannot_finish_early() {
    let (crew, building, warehouse) = setup();
    let install = lifecycle::start(
        building, 2, 306, supply(warehouse, 306), crew, mocks::context('PLAYER')
    );
    lifecycle::finish(building, install.operation_id, crew, mocks::context('PLAYER'));
}

#[test]
#[available_gas(30000000)]
#[should_panic(expected: ('unknown module layout',))]
fn building_modules_unknown_layout_cannot_be_read() {
    let (_, building, _) = setup();
    components::set::<BuildingModules>(building.path(), BuildingModules { version: 2, nonce: 0 });
    building_modules::module_at(building, 1);
}

#[test]
#[available_gas(10000000)]
fn building_modules_maximum_source_validation() {
    let mut inputs = array![];
    let mut totals = array![];
    let mut product = 1;
    loop {
        if product > 12 {
            break;
        }
        inputs.append(InventoryItemTrait::new(product, 1));
        totals.append(InventoryItemTrait::new(product, 8));
        product += 1;
    };
    let mut sources = array![];
    let mut id = 1;
    loop {
        if id > 8 {
            break;
        }
        sources
            .append(
                SourceAllocation {
                    inventory: EntityTrait::new(5, id), slot: 2, items: inputs.span()
                }
            );
        id += 1;
    };
    influence::common::source_allocations::validate(sources.span(), totals.span());
}

#[test]
#[available_gas(300000000)]
fn building_modules_eight_source_supply_debits_all_and_uses_parallel_arrivals() {
    let (crew, building, _) = setup();
    let mut inputs = array![];
    let mut totals = array![];
    let mut product = 1;
    loop {
        if product > 12 {
            break;
        }
        components::set::<
            ProductType
        >(array![product.into()].span(), ProductType { mass: 1, volume: 1 });
        inputs.append(InventoryItemTrait::new(product, 1));
        totals.append(InventoryItemTrait::new(product, 8));
        product += 1;
    };
    let mut sources = array![];
    let mut id = 10;
    let now = starknet::get_block_timestamp();
    loop {
        if id >= 18 {
            break;
        }
        let source = mocks::public_warehouse(crew, id);
        let location = components::get::<Location>(building.path()).unwrap();
        components::set::<Location>(source.path(), location);
        let path = array![source.into(), 2].span();
        let mut data = components::get::<Inventory>(path).unwrap();
        inventory::add_unchecked(ref data, inputs.span());
        components::set::<Inventory>(path, data);
        let mut queue = logistics::read(path);
        queue.handling_ready_at = now + id * 100;
        components::set::<InventoryLogistics>(path, queue);
        sources.append(SourceAllocation { inventory: source, slot: 2, items: inputs.span() });
        id += 1;
    };
    let mut details = CrewDetailsTrait::new(crew);
    let timing = influence::common::source_allocations::consume(
        sources.span(), totals.span(), building, ref details, now
    );
    let mut maximum = 0;
    let mut total = 0;
    for source in sources
        .span() {
            let path = array![(*source.inventory).into(), 2].span();
            let data = components::get::<Inventory>(path).unwrap();
            data.assert_empty();
            let delay = logistics::read(path).handling_ready_at - now;
            maximum = cmp::max(maximum, delay);
            total += delay;
        };
    assert(timing.travel_delay == 0 && timing.ready_delay == maximum, 'arrivals not parallel');
    let approval = components::get::<LogisticsApproval>(array!['Active'].span()).unwrap();
    assert(approval.delay == total && total > maximum, 'approval lost aggregate delay');
}

#[test]
#[available_gas(150000000)]
fn building_modules_paid_inventory_survives_recipe_changes() {
    let (crew, building, warehouse) = setup();
    let sources = supply(warehouse, 306);
    let install = lifecycle::start(building, 2, 306, sources, crew, mocks::context('PLAYER'));
    let path = array![building.into(), building_modules::materials_slot(2).into()].span();
    let paid = components::get::<Inventory>(path).unwrap();
    assert(paid.status == 0 && paid.contents.amount_of(213) == 11, 'materials not locked');
    let mut recipe = components::get::<components::ProcessType>(array![10306].span()).unwrap();
    recipe.inputs = array![InventoryItemTrait::new(1, 999)].span();
    components::set::<components::ProcessType>(array![10306].span(), recipe);
    starknet::testing::set_block_timestamp(install.finish_time);
    lifecycle::finish(building, install.operation_id, crew, mocks::context('PLAYER'));
    assert(components::get::<Inventory>(path).unwrap().contents.amount_of(213) == 11, 'finish lost materials');
    let returned = lifecycle::recovered(building, 2, false, FixedTrait::ONE());
    assert(returned.amount_of(213) == 8 && returned.amount_of(1) == 0, 'recovery used new recipe');
    let cleared = components::get::<Inventory>(path).unwrap();
    assert(cleared.status == 0 && cleared.contents.is_empty() && cleared.mass == 0, 'recovery did not clear');
}

#[test]
#[available_gas(150000000)]
fn building_modules_cancel_uses_locked_materials_after_recipe_edit() {
    let (crew, building, warehouse) = setup();
    let sources = supply(warehouse, 306);
    let install = lifecycle::start(building, 2, 306, sources, crew, mocks::context('PLAYER'));
    let mut recipe = components::get::<components::ProcessType>(array![10306].span()).unwrap();
    recipe.inputs = array![InventoryItemTrait::new(1, 999)].span();
    components::set::<components::ProcessType>(array![10306].span(), recipe);
    let delivery = lifecycle::cancel(building, install.operation_id, warehouse, 2, crew, mocks::context('PLAYER'));
    let returned = components::get::<Delivery>(delivery.path()).unwrap();
    assert(returned.contents.amount_of(213) == 8 && returned.contents.amount_of(1) == 0, 'cancel used new recipe');
    assert(building_modules::materials(building, 2).is_empty(), 'cancel kept paid materials');
}

#[test]
#[available_gas(150000000)]
#[should_panic(expected: ('E6040: inventory unavailable',))]
fn building_modules_locked_materials_cannot_supply_another_installation() {
    let (crew, building, warehouse) = setup();
    let sources = supply(warehouse, 306);
    lifecycle::start(building, 2, 306, sources, crew, mocks::context('PLAYER'));
    components::set::<components::BuildingType>(array![3].span(), components::BuildingType { process_type: 302, site_slot: 1, site_type: 3 });
    let paid = array![SourceAllocation { inventory: building, slot: building_modules::materials_slot(2), items: catalog::recipe(306).inputs }].span();
    let mut details = CrewDetailsTrait::new(crew);
    influence::common::source_allocations::consume(paid, catalog::recipe(306).inputs, warehouse, ref details, 0);
}
