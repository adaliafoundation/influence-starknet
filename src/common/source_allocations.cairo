use influence::components;
use influence::components::{
    Building, BuildingTrait, BuildingTypeTrait, Ship, ShipTrait, Location, Inventory,
    InventoryTrait, Celestial
};
use influence::common::{inventory, logistics, position, crew::{CrewDetails, CrewDetailsTrait}};
use influence::config::{entities, permissions};
use influence::types::{Entity, EntityTrait, InventoryItem, InventoryContentsTrait};

const MAX_SOURCES: u32 = 8;
const MAX_INPUTS: u32 = 12;

#[derive(Copy, Drop, Serde, starknet::Event)]
struct SourceAllocation {
    inventory: Entity,
    slot: u64,
    items: Span<InventoryItem>
}

#[derive(Copy, Drop)]
struct SupplyTiming {
    ready_delay: u64,
    travel_delay: u64
}

fn validate(sources: Span<SourceAllocation>, required: Span<InventoryItem>) {
    assert(sources.len() > 0 && sources.len() <= MAX_SOURCES, 'invalid source count');
    assert(required.len() > 0 && required.len() <= MAX_INPUTS, 'invalid input count');
    inventory::validate_items(required);
    let mut i = 0;
    loop {
        if i >= sources.len() {
            break;
        }
        let source = *sources.at(i);
        assert(source.slot > 0 && source.slot < 256, 'invalid source slot');
        assert(
            source.items.len() > 0 && source.items.len() <= required.len(), 'invalid source items'
        );
        inventory::validate_items(source.items);
        let mut j = 0;
        loop {
            if j >= i {
                break;
            }
            let previous = *sources.at(j);
            assert(
                source.inventory != previous.inventory || source.slot != previous.slot,
                'duplicate source inventory'
            );
            j += 1;
        };
        for item in source
            .items {
                assert(
                    *item.amount > 0 && required.amount_of(*item.product) > 0,
                    'unexpected source item'
                );
            };
        i += 1;
    };
    let mut requirement_index = 0;
    loop {
        if requirement_index >= required.len() {
            break;
        }
        let item = *required.at(requirement_index);
        let mut total = 0_u64;
        let mut source_index = 0;
        loop {
            if source_index >= sources.len() {
                break;
            }
            let source = *sources.at(source_index);
            total += source.items.amount_of(item.product);
            source_index += 1;
        };
        assert(total == item.amount, 'source totals mismatch');
        requirement_index += 1;
    };
}

fn assert_accessible(entity: Entity, slot: u64, receiving: bool) {
    assert(slot > 0 && slot < 256, 'invalid inventory slot');
    if entity.label == entities::BUILDING {
        let building = components::get::<Building>(entity.path()).expect('building not found');
        let site = BuildingTypeTrait::by_type(building.building_type).site_slot;
        assert(
            building.status == 3 || (receiving && building.status == 1 && slot == site),
            'inventory inaccessible'
        );
    } else {
        assert(entity.label == entities::SHIP, 'invalid inventory entity');
        components::get::<Ship>(entity.path()).expect('ship not found').assert_stationary();
        let location = components::get::<Location>(entity.path()).expect('location not found');
        if let Option::Some(building) = components::get::<Building>(location.location.path()) {
            building.assert_operational();
        }
    }
}

fn consume(
    sources: Span<SourceAllocation>,
    required: Span<InventoryItem>,
    target: Entity,
    ref crew: CrewDetails,
    now: u64
) -> SupplyTiming {
    validate(sources, required);
    let (asteroid, lot) = target.to_position();
    assert(lot != 0 && crew.lot_id() != 0, 'source or target in orbit');
    assert(crew.asteroid_id() == asteroid, 'different asteroids');
    let celestial = components::get::<
        Celestial
    >(EntityTrait::new(entities::ASTEROID, asteroid).path())
        .expect('asteroid not found');
    let hopper = crew
        .bonus(influence::components::modifier_type::types::HOPPER_TRANSPORT_TIME, now);
    let distance = crew
        .bonus(influence::components::modifier_type::types::FREE_TRANSPORT_DISTANCE, now);
    let mut timing = SupplyTiming { ready_delay: 0, travel_delay: 0 };
    for source in sources {
        assert_accessible(*source.inventory, *source.slot, false);
        crew.entity.assert_can(*source.inventory, permissions::REMOVE_PRODUCTS);
        let (source_ast, source_lot) = (*source.inventory).to_position();
        assert(source_ast == asteroid && source_lot != 0, 'invalid source location');
        let path = array![(*source.inventory).into(), (*source.slot).into()].span();
        let mut data = components::get::<Inventory>(path).expect('inventory not found');
        data.assert_ready();
        let handling = logistics::outgoing(path, data, *source.items, crew.entity, now);
        inventory::remove(ref data, *source.items);
        components::set::<Inventory>(path, data);
        let travel = position::hopper_travel_time(
            source_lot, lot, celestial.radius, hopper, distance
        );
        timing.travel_delay = cmp::max(timing.travel_delay, travel);
        timing.ready_delay = cmp::max(timing.ready_delay, travel + handling);
    };
    timing
}
