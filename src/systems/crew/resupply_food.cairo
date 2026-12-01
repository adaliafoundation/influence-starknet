#[starknet::contract]
mod ResupplyFood {
    #[external(v0)]
    fn inventory_version(self: @ContractState) -> u64 { 2 }

    use array::{Array, ArrayTrait, SpanTrait};
    use cmp::min;
    use option::OptionTrait;
    use starknet::contract_address::ContractAddress;
    use traits::{Into, TryInto};

    use cubit::f64::FixedTrait;
    use cubit::f64::math::comp;

    use influence::common::{logistics, food_resupply, inventory, position, starter_pack, crew::{CrewDetailsTrait, time_since_fed}};
    use influence::{components, config};
    use influence::components::{Celestial, CelestialTrait, Crew, CrewTrait, Inventory, InventoryTrait, Location,
        LocationTrait, Ship, ShipTrait,
        modifier_type::types as modifier_types,
        product_type::types as product_types};
    use influence::config::{entities, errors, permissions};
    use influence::types::context::Context;
    use influence::types::entity::{Entity, EntityIntoFelt252, EntityTrait};
    use influence::types::inventory_item::{InventoryItem, InventoryItemTrait};

    #[storage]
    struct Storage {}

    #[derive(Copy, Drop, starknet::Event)]
    struct FoodSupplied {
        food: u64,
        last_fed: u64,
        caller_crew: Entity,
        caller: ContractAddress
    }

    #[derive(Copy, Drop, starknet::Event)]
    struct FoodSuppliedV1 {
        food: u64,
        last_fed: u64,
        origin: Entity,
        origin_slot: u64,
        caller_crew: Entity,
        caller: ContractAddress
    }

    #[event]
    #[derive(Copy, Drop, starknet::Event)]
    enum Event {
        FoodSupplied: FoodSupplied,
        FoodSuppliedV1: FoodSuppliedV1
    }

    // Supply food to the crew
    // @param origin The origin scoped entity holding the food product
    // @param food The amount of food to supply (in kg)
    // @param crew The crew to supply food to
    #[external(v0)]
    fn run(
        ref self: ContractState,
        origin: Entity,
        origin_slot: u64,
        food: u64,
        caller_crew: Entity,
        context: Context
    ) {
        // Check that crew is delegated, and ready (allowed during emergencies)
        let mut crew_details = CrewDetailsTrait::new(caller_crew);
        crew_details.assert_all_ready(context.caller, context.now);
        let mut crew_data = crew_details.component;

        let mut origin_lot = crew_details.lot_id();

        let mut handling_delay = 0;
        let last_fed = if origin.is_empty() {
            starter_pack::consume_food_reload_allowance(caller_crew);
            context.now
        } else {
            // Check permissions
            caller_crew.assert_can(origin, permissions::REMOVE_PRODUCTS);

            // Check crew location
            let (origin_ast, _origin_lot) = origin.to_position();
            origin_lot = _origin_lot;
            assert(crew_details.asteroid_id() == origin_ast, errors::DIFFERENT_ASTEROIDS);

            // Check if the crew location is same as origin, otherwise ensure there's not orbital transfer
            let location_data = components::get::<Location>(caller_crew.path()).expect(errors::LOCATION_NOT_FOUND);
            if location_data.location != origin {
                assert((crew_details.lot_id() != 0) && (origin_lot != 0), errors::IN_ORBIT);
            }

            // Get origin inventory and reduce food amount
            let mut origin_keys: Array<felt252> = Default::default();
            origin_keys.append(origin.into());
            origin_keys.append(origin_slot.into());
            let mut inv_data = components::get::<Inventory>(origin_keys.span()).expect(errors::INVENTORY_NOT_FOUND);
            let mut items: Array<InventoryItem> = Default::default();
            items.append(InventoryItemTrait::new(product_types::FOOD, food));
            handling_delay = logistics::outgoing(origin_keys.span(), inv_data, items.span(), caller_crew, context.now);
            inventory::remove(ref inv_data, items.span());
            components::set::<Inventory>(origin_keys.span(), inv_data);

            if logistics::enabled() {
                // Food capacity is evaluated at the actual benefit time below.
                crew_data.last_fed
            } else {
                let num_crewmates: u64 = crew_data.roster.len().into();
                let current_food = crew_details.current_food(context.now);
                let new_food = (current_food * num_crewmates + food) / num_crewmates;
                assert(new_food <= config::get('CREWMATE_FOOD_PER_YEAR').try_into().unwrap(), errors::FOOD_LIMIT_REACHED);
                context.now - min(time_since_fed(new_food, crew_details.consume_mod()), context.now)
            }
        };

        // Calculate the crew and hopper transfer times
        let asteroid = EntityTrait::new(entities::ASTEROID, crew_details.asteroid_id());
        let celestial_data = components::get::<Celestial>(asteroid.path()).expect(errors::CELESTIAL_NOT_FOUND);

        // No efficiency penalty for food resupply
        let eff = comp::max(crew_details.bonus(modifier_types::HOPPER_TRANSPORT_TIME, context.now), FixedTrait::ONE());
        let dist_eff = crew_details.bonus(modifier_types::FREE_TRANSPORT_DISTANCE, context.now);
        let crew_to_lot = position::hopper_travel_time(
            crew_details.lot_id(), origin_lot, celestial_data.radius, eff, dist_eff
        );

        // Update the crew & ship
        if logistics::enabled() && !origin.is_empty() {
            food_resupply::schedule(caller_crew, ref crew_data, food, context.now + crew_to_lot + handling_delay);
        } else { crew_data.last_fed = last_fed; }
        crew_data.add_busy(context.now, if logistics::enabled() { 2 * crew_to_lot + handling_delay } else { crew_to_lot });
        components::set::<Crew>(caller_crew.path(), crew_data);

        let (station_ship, mut station_ship_data) = crew_details.ship();
        if caller_crew != station_ship {
            station_ship_data.extend_ready(crew_data.ready_at);
            components::set::<Ship>(station_ship.path(), station_ship_data);
        }

        self.emit(FoodSuppliedV1 {
            food: food,
            last_fed: crew_data.last_fed,
            origin: origin,
            origin_slot: origin_slot,
            caller_crew: caller_crew,
            caller: context.caller
        });
    }
}

// Tests --------------------------------------------------------------------------------------------------------------

#[cfg(test)]
mod tests {
    use array::{ArrayTrait, SpanTrait};
    use option::OptionTrait;
    use traits::Into;

    use influence::{config, components};
    use influence::common::inventory;
    use influence::components::{BuildingAllowance, Control, ControlTrait, Crew, CrewTrait, Inventory, InventoryTrait,
        Location, LocationTrait, PrepaidAgreement, StarterPack, Station,
        modifier_type::types as modifier_types,
        product_type::types as product_types
    };
    use influence::config::entities;
    use influence::types::{Entity, EntityTrait, InventoryItem, InventoryItemTrait, InventoryContentsTrait};
    use influence::test::{helpers, mocks};

    use super::ResupplyFood;

    #[test]
    #[available_gas(25000000)]
    fn test_resupply_food() {
        helpers::init();
        mocks::constants();
        starknet::testing::set_block_timestamp(2000000); // far enough food is depleted

        let asteroid = influence::test::mocks::asteroid();
        let crew = influence::test::mocks::delegated_crew(1, 'PLAYER');
        let habitat = mocks::public_habitat(crew, 1);

        components::set::<Location>(crew.path(), LocationTrait::new(habitat));
        components::set::<Location>(habitat.path(), LocationTrait::new(EntityTrait::from_position(asteroid.id, 25)));

        // Add configs
        mocks::product_type(product_types::FOOD);
        mocks::modifier_type(modifier_types::HOPPER_TRANSPORT_TIME);
        mocks::modifier_type(modifier_types::FREE_TRANSPORT_DISTANCE);

        // Setup warehouse with food
        let warehouse = mocks::public_warehouse(crew, 2);
        components::set::<Location>(warehouse.path(), LocationTrait::new(EntityTrait::from_position(asteroid.id, 24)));
        let mut inv_data = components::get::<components::Inventory>(array![warehouse.into(), 2.into()].span()).unwrap();
        let mut products: Array<InventoryItem> = Default::default();
        products.append(InventoryItemTrait::new(product_types::FOOD, 1000));
        inventory::add_unchecked(ref inv_data, products.span());
        components::set::<Inventory>(array![warehouse.into(), 2.into()].span(), inv_data);

        let mut state = ResupplyFood::contract_state_for_testing();
        ResupplyFood::run(ref state, warehouse, 2, 1000, crew, mocks::context('PLAYER'));

        // Check crew
        let crew_data = components::get::<Crew>(crew.path()).unwrap();
        assert(crew_data.last_fed == 2000000, 'wrong last fed');

        // Check origin inventory
        inv_data = components::get::<Inventory>(array![warehouse.into(), 2.into()].span()).unwrap();
        assert(inv_data.contents.amount_of(product_types::FOOD) == 0, 'wrong food amount');
    }

    #[test]
    #[available_gas(20000000)]
    fn test_resupply_food_from_starter_pack() {
        helpers::init();
        mocks::constants();
        starknet::testing::set_block_timestamp(2000000);

        let asteroid = influence::test::mocks::asteroid();
        let crew = influence::test::mocks::delegated_crew(1, 'PLAYER');
        let habitat = mocks::public_habitat(crew, 1);

        components::set::<Location>(crew.path(), LocationTrait::new(habitat));
        components::set::<Location>(habitat.path(), LocationTrait::new(EntityTrait::from_position(asteroid.id, 25)));

        mocks::modifier_type(modifier_types::HOPPER_TRANSPORT_TIME);
        mocks::modifier_type(modifier_types::FREE_TRANSPORT_DISTANCE);

        let allowances: Array<BuildingAllowance> = Default::default();
        components::set::<StarterPack>(crew.path(), StarterPack {
            product_id: 1,
            restricted_until: 200,
            valid: true,
            invalidated_at: 0,
            building_allowances: allowances.span(),
            lot_allowance: 0,
            food_reload_allowance: 1,
            core_sample_allowance: 0
        });

        let mut state = ResupplyFood::contract_state_for_testing();
        ResupplyFood::run(
            ref state,
            EntityTrait::new(0, 0),
            0,
            1000,
            crew,
            mocks::context('PLAYER')
        );

        let crew_data = components::get::<Crew>(crew.path()).unwrap();
        assert(crew_data.last_fed == 2000000, 'wrong last fed');

        let starter_pack = components::get::<StarterPack>(crew.path()).unwrap();
        assert(starter_pack.food_reload_allowance == 0, 'wrong starter food');
    }

    #[test]
    #[available_gas(15000000)]
    #[should_panic(expected: ('E6025: insufficient amount', ))]
    fn test_resupply_food_from_starter_pack_requires_entitlement() {
        helpers::init();
        mocks::constants();
        starknet::testing::set_block_timestamp(2000000);

        let asteroid = influence::test::mocks::asteroid();
        let crew = influence::test::mocks::delegated_crew(1, 'PLAYER');
        let habitat = mocks::public_habitat(crew, 1);
        components::set::<Location>(crew.path(), LocationTrait::new(habitat));
        components::set::<Location>(habitat.path(), LocationTrait::new(EntityTrait::from_position(asteroid.id, 25)));
        mocks::modifier_type(modifier_types::HOPPER_TRANSPORT_TIME);
        mocks::modifier_type(modifier_types::FREE_TRANSPORT_DISTANCE);

        let mut state = ResupplyFood::contract_state_for_testing();
        ResupplyFood::run(ref state, EntityTrait::new(0, 0), 0, 1000, crew, mocks::context('PLAYER'));
    }

    #[test]
    #[available_gas(15000000)]
    #[should_panic(expected: ('starter pack invalid', ))]
    fn test_resupply_food_from_starter_pack_rejects_invalid_pack() {
        helpers::init();
        mocks::constants();
        starknet::testing::set_block_timestamp(2000000);

        let asteroid = influence::test::mocks::asteroid();
        let crew = influence::test::mocks::delegated_crew(1, 'PLAYER');
        let habitat = mocks::public_habitat(crew, 1);
        components::set::<Location>(crew.path(), LocationTrait::new(habitat));
        components::set::<Location>(habitat.path(), LocationTrait::new(EntityTrait::from_position(asteroid.id, 25)));
        mocks::modifier_type(modifier_types::HOPPER_TRANSPORT_TIME);
        mocks::modifier_type(modifier_types::FREE_TRANSPORT_DISTANCE);

        let allowances: Array<BuildingAllowance> = Default::default();
        components::set::<StarterPack>(crew.path(), StarterPack {
            product_id: 1,
            restricted_until: 200,
            valid: false,
            invalidated_at: 100,
            building_allowances: allowances.span(),
            lot_allowance: 0,
            food_reload_allowance: 1,
            core_sample_allowance: 0
        });

        let mut state = ResupplyFood::contract_state_for_testing();
        ResupplyFood::run(ref state, EntityTrait::new(0, 0), 0, 1000, crew, mocks::context('PLAYER'));
    }
}
