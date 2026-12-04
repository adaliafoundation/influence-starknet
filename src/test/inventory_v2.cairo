use array::ArrayTrait;
use cubit::f64::FixedTrait;
use influence::{components, config};
use influence::common::{inventory, logistics};
use influence::components::{Inventory, InventoryTrait, LogisticsApproval, PendingFood, ProductType};
use influence::components::inventory_type::InventoryType;
use influence::components::modifier_type::types as modifiers;
use influence::contracts::sway::{ISwayDispatcher, ISwayDispatcherTrait};
use influence::types::{EntityTrait, InventoryContentsTrait, InventoryItemTrait};

fn setup() -> (influence::types::Entity, Inventory, logistics::HandlingContext) {
    config::set('INVENTORY_V2_ENABLED', 1);
    components::set::<ProductType>(array![1].span(), ProductType { mass: 1, volume: 1 });
    components::set::<InventoryType>(array![999].span(), InventoryType {
        mass: 1000, volume: 1000, modifiable: false, products: array![].span()
    });
    let entity = EntityTrait::new(5, 1);
    let mut inv = InventoryTrait::new(999);
    inventory::add_unchecked(ref inv, array![InventoryItemTrait::new(1, 900)].span());
    components::set::<Inventory>(array![entity.into(), 1].span(), inv);
    let info = starknet::get_tx_info().unbox();
    components::set::<LogisticsApproval>(array!['Active'].span(), LogisticsApproval {
        transaction_hash: info.transaction_hash, account: info.account_contract_address,
        max_delay: 600000, delay: 0, active: true
    });
    (entity, inv, logistics::HandlingContext { now: 1000, mass_eff: FixedTrait::ONE(), volume_eff: FixedTrait::ONE() })
}

#[test]
#[available_gas(20000000)]
fn inventory_v2_committed_output_and_exactly_once_settlement() {
    let (entity, mut inv, context) = setup();
    let items = array![InventoryItemTrait::new(1, 100)].span();
    assert(logistics::incoming(entity, 1, inv, items, context) == 0, 'first fills nominal');
    assert(logistics::incoming(entity, 1, inv, items, context) == 288, 'second sees committed output');
    let path = array![entity.into(), 1].span();
    let state = logistics::read(path);
    assert(state.incoming_mass == 200 && state.incoming_operations == 2, 'incoming summary');
    logistics::settle(entity, 1, items);
    inventory::add_unchecked(ref inv, items);
    components::set::<Inventory>(path, inv);
    let state = logistics::read(path);
    assert(inv.mass + state.incoming_mass == 1100, 'receipt preserves projection');
    logistics::settle(entity, 1, items);
    inventory::add_unchecked(ref inv, items);
    assert(inv.mass == 1100 && inv.contents.amount_of(1) == 1100, 'soft capacity and conservation');
    assert(logistics::read(path).incoming_operations == 0, 'release operations');
}

#[test]
#[available_gas(15000000)]
fn inventory_v2_escrow_preserves_physical_footprint() {
    let (entity, mut inv, context) = setup();
    let path = array![entity.into(), 1].span();
    let goods = array![InventoryItemTrait::new(1, 500)].span();
    inventory::remove(ref inv, goods);
    logistics::add_escrow(path, goods);
    components::set::<Inventory>(path, inv);
    assert(inv.mass + logistics::read(path).escrow_mass == 900, 'escrow owns but still occupies');
    let delay = logistics::incoming(entity, 1, inv,
        array![InventoryItemTrait::new(1, 600)].span(), context);
    assert(delay == 36000, 'escrow cannot hide congestion');
    logistics::release_escrow(path, goods);
    assert(logistics::read(path).escrow_mass == 0, 'escrow released once sent');
}

#[test]
fn inventory_v2_food_activates_only_at_storage_arrival() {
    config::set('INVENTORY_V2_ENABLED', 1);
    let crew = EntityTrait::new(1, 2);
    components::set::<PendingFood>(crew.path(), PendingFood { effective_at: 1000, previous_last_fed: 100 });
    assert(influence::common::food_resupply::effective_last_fed(crew, 900, 999) == 100, 'early benefit blocked');
    assert(influence::common::food_resupply::effective_last_fed(crew, 900, 1000) == 900, 'arrival benefit');
    influence::common::food_resupply::assert_arrived(crew, 1000);
}

#[test]
#[available_gas(12000000)]
#[should_panic(expected: ('logistics quote changed',))]
fn inventory_v2_signed_quote_rejects_queue_growth() {
    let (entity, inv, context) = setup();
    let info = starknet::get_tx_info().unbox();
    components::set::<LogisticsApproval>(array!['Active'].span(), LogisticsApproval {
        transaction_hash: info.transaction_hash, account: info.account_contract_address,
        max_delay: 0, delay: 0, active: true
    });
    logistics::incoming(entity, 1, inv,
        array![InventoryItemTrait::new(1, 200)].span(), context);
}

#[test]
#[available_gas(6000000)]
fn inventory_v2_spare_bit_preserves_order_fields_and_partial_fills() {
    let path = array![1,2,3].span();
    let order = influence::components::order::Order { status: 1, amount: 100, valid_time: 123456, maker_fee: 99 };
    components::set::<influence::components::order::Order>(path, order);
    assert(!components::inventory_accounting_v2('Order', path), 'old order must stay legacy');
    components::mark_inventory_accounting_v2('Order', path);
    let mut updated = components::get::<influence::components::order::Order>(path).unwrap();
    assert(updated.status == 1 && updated.amount == 100 && updated.valid_time == 123456 && updated.maker_fee == 99, 'field layout changed');
    updated.amount = 50;
    components::set::<influence::components::order::Order>(path, updated);
    assert(components::inventory_accounting_v2('Order', path), 'partial fill lost version');
    updated.status = 2;
    components::set::<influence::components::order::Order>(path, updated);
    assert(components::inventory_accounting_v2('Order', path), 'terminal write lost version');
}

#[test]
#[available_gas(8000000)]
fn inventory_v2_spare_bit_distinguishes_jobs_on_reused_slots() {
    let path = array![123,1].span();
    let mut extractor = influence::components::ExtractorTrait::new(1);
    extractor.status = 1;
    extractor.output_product = 1;
    extractor.yield = 100;
    extractor.finish_time = 1000;
    components::set::<influence::components::Extractor>(path, extractor);
    assert(!components::inventory_accounting_v2('Extractor', path), 'legacy running job');
    components::mark_inventory_accounting_v2('Extractor', path);
    let read = components::get::<influence::components::Extractor>(path).unwrap();
    assert(read.yield == 100 && read.finish_time == 1000 && read.status == 1, 'extractor layout changed');
    extractor.status = 0;
    components::set::<influence::components::Extractor>(path, extractor);
    extractor.status = 1;
    extractor.finish_time = 2000;
    components::set::<influence::components::Extractor>(path, extractor);
    assert(components::inventory_accounting_v2('Extractor', path), 'reused slot lost version');
}

#[test]
#[available_gas(8000000)]
fn inventory_v2_processor_bit_preserves_destination_and_second_word() {
    let path = array![123, 2].span();
    let mut processor = influence::components::ProcessorTrait::new(1);
    processor.destination = EntityTrait::new(5, 42);
    processor.destination_slot = 255;
    processor.secondary_eff = FixedTrait::new(123456, false);
    processor.finish_time = 1000;
    components::set::<influence::components::Processor>(path, processor);
    assert(!components::inventory_accounting_v2('Processor', path), 'legacy processor');
    components::mark_inventory_accounting_v2('Processor', path);
    let updated = components::get::<influence::components::Processor>(path).unwrap();
    assert(updated.destination == processor.destination && updated.destination_slot == 255,
        'destination overlaps accounting');
    assert(updated.secondary_eff.mag == 123456 && updated.finish_time == 1000,
        'processor fields changed');
    components::set::<influence::components::Processor>(path, updated);
    assert(components::inventory_accounting_v2('Processor', path), 'processor write lost bit');
}

#[test]
fn inventory_v2_delivery_cutoff_is_inclusive_and_requires_activation() {
    config::set('INVENTORY_V2_DELIVERY_CUTOVER', 42);
    assert(!logistics::new_delivery(EntityTrait::new(9, 43)), 'inactive accounting');
    config::set('INVENTORY_V2_ENABLED', 1);
    assert(!logistics::new_delivery(EntityTrait::new(9, 41)), 'old delivery');
    assert(!logistics::new_delivery(EntityTrait::new(9, 42)), 'cutoff delivery is legacy');
    assert(logistics::new_delivery(EntityTrait::new(9, 43)), 'next delivery is new');
}

#[test]
#[available_gas(12000000)]
#[should_panic(expected: ('incoming product exceeded',))]
fn inventory_v2_new_commitment_preserves_legacy_product_reservation() {
    let (entity, mut inv, context) = setup();
    components::set::<InventoryType>(array![999].span(), InventoryType {
        mass: 1000, volume: 1000, modifiable: false,
        products: array![InventoryItemTrait::new(1, 1000)].span()
    });
    inv.reservations = array![InventoryItemTrait::new(1, 50)].span();
    logistics::incoming(entity, 1, inv, array![InventoryItemTrait::new(1, 100)].span(), context);
}

fn exchange_before_food_arrives(pending_crew: u64) {
    starknet::testing::set_block_timestamp(999);
    config::set('INVENTORY_V2_ENABLED', 1);
    let first = influence::test::mocks::delegated_crew(1, 'PLAYER');
    let second = influence::test::mocks::delegated_crew(2, 'PLAYER');
    let pending = EntityTrait::new(1, pending_crew);
    components::set::<PendingFood>(pending.path(), PendingFood { effective_at: 1000, previous_last_fed: 0 });
    let mut state = influence::systems::crew::exchange_crew::ExchangeCrew::contract_state_for_testing();
    influence::systems::crew::exchange_crew::ExchangeCrew::run(
        ref state, first, array![1].span(), second, array![2].span(),
        influence::test::mocks::context('PLAYER')
    );
}

#[test]
#[available_gas(10000000)]
#[should_panic(expected: ('food resupply in progress',))]
fn inventory_v2_exchange_cannot_distribute_first_crew_pending_food() {
    exchange_before_food_arrives(1);
}

#[test]
#[available_gas(10000000)]
#[should_panic(expected: ('food resupply in progress',))]
fn inventory_v2_exchange_cannot_distribute_second_crew_pending_food() {
    exchange_before_food_arrives(2);
}

#[test]
#[available_gas(25000000)]
fn inventory_v2_legacy_extraction_does_not_settle_new_output() {
    let (entity, mut inv, context) = setup();
    starknet::testing::set_block_timestamp(context.now);
    let crew = influence::test::mocks::delegated_crew(1, 'PLAYER');
    components::set::<influence::components::Building>(entity.path(), influence::components::Building {
        status: 3, building_type: 1, planned_at: 0, finish_time: 0
    });
    let path = array![entity.into(), 1].span();
    let items = array![InventoryItemTrait::new(1, 100)].span();
    inventory::reserve_unchecked(ref inv, items);
    components::set::<Inventory>(path, inv);
    logistics::incoming(entity, 1, inv, items, context);
    let mut job = influence::components::ExtractorTrait::new(1);
    job.status = 1;
    job.output_product = 1;
    job.yield = 100;
    job.destination = entity;
    job.destination_slot = 1;
    job.finish_time = context.now;
    components::set::<influence::components::Extractor>(path, job);

    let mut state = influence::systems::production::extract_resource_finish::ExtractResourceFinish::contract_state_for_testing();
    influence::systems::production::extract_resource_finish::ExtractResourceFinish::run(
        ref state, entity, 1, crew, influence::test::mocks::context('PLAYER')
    );
    let inventory = components::get::<Inventory>(path).unwrap();
    assert(inventory.mass == 1000 && inventory.reserved_mass == 0, 'legacy reservation not drained');
    assert(logistics::read(path).incoming_mass == 100, 'legacy job debited forecast');

    components::set::<influence::components::Extractor>(path, job);
    components::mark_inventory_accounting_v2('Extractor', path);
    influence::systems::production::extract_resource_finish::ExtractResourceFinish::run(
        ref state, entity, 1, crew, influence::test::mocks::context('PLAYER')
    );
    assert(components::get::<Inventory>(path).unwrap().mass == 1100, 'new output not credited');
    assert(logistics::read(path).incoming_mass == 0, 'new output not settled');
}

fn cancel_delivery_with_status(status: u64) {
    let (origin, _, context) = setup();
    starknet::testing::set_block_timestamp(context.now);
    let crew = influence::test::mocks::delegated_crew(1, 'PLAYER');
    let asteroid = influence::test::mocks::asteroid();
    let lot = EntityTrait::from_position(asteroid.id, 1);
    components::set::<influence::components::Location>(origin.path(), influence::components::LocationTrait::new(lot));
    components::set::<influence::components::Location>(crew.path(), influence::components::LocationTrait::new(lot));
    let delivery = EntityTrait::new(9, 1);
    components::set::<influence::components::Delivery>(delivery.path(), influence::components::Delivery {
        status, origin, origin_slot: 1, dest: EntityTrait::new(5, 2), dest_slot: 1,
        finish_time: context.now, contents: array![InventoryItemTrait::new(1, 100)].span()
    });
    let mut state = influence::systems::deliveries::cancel::CancelDelivery::contract_state_for_testing();
    influence::systems::deliveries::cancel::CancelDelivery::run(
        ref state, delivery, crew, influence::test::mocks::context('PLAYER')
    );
}

#[test]
#[available_gas(15000000)]
#[should_panic(expected: ('E6001: incorrect status',))]
fn inventory_v2_cannot_cancel_a_returning_delivery_again() {
    cancel_delivery_with_status(5);
}

#[test]
#[available_gas(15000000)]
#[should_panic(expected: ('E6001: incorrect status',))]
fn inventory_v2_cannot_cancel_a_received_delivery() {
    cancel_delivery_with_status(2);
}

#[test]
#[available_gas(15000000)]
#[should_panic(expected: ('E1007: delivery not found',))]
fn inventory_v2_cannot_cancel_an_already_cancelled_delivery() {
    cancel_delivery_with_status(0);
}


fn fill_sell_at_destination(in_orbit: bool) {
    starknet::testing::set_contract_address(starknet::contract_address_const::<'DISPATCHER'>());
    influence::test::helpers::init();
    influence::test::mocks::constants();
    influence::contracts::set('Sway', starknet::contract_address_const::<'SWAY'>());
    for modifier in array![modifiers::MARKETPLACE_FEE_ENFORCEMENT, modifiers::MARKETPLACE_FEE_REDUCTION,
        modifiers::HOPPER_TRANSPORT_TIME, modifiers::FREE_TRANSPORT_DISTANCE,
        modifiers::INVENTORY_MASS_CAPACITY, modifiers::INVENTORY_VOLUME_CAPACITY].span() {
        influence::test::mocks::modifier_type(*modifier);
    };
    let (_, _, context) = setup();
    starknet::testing::set_block_timestamp(context.now);
    let asteroid = influence::test::mocks::asteroid();
    let crew = influence::test::mocks::delegated_crew(1, 'PLAYER');
    let lot = EntityTrait::from_position(asteroid.id, 1);
    components::set::<influence::components::Location>(crew.path(), influence::components::LocationTrait::new(lot));
    let market = influence::test::mocks::public_marketplace(crew, 2);
    components::set::<influence::components::Location>(market.path(), influence::components::LocationTrait::new(lot));
    let mut exchange = components::get::<influence::components::Exchange>(market.path()).unwrap();
    exchange.orders = 1;
    exchange.taker_fee = 0;
    components::set::<influence::components::Exchange>(market.path(), exchange);
    let ship = influence::test::mocks::controlled_light_transport(crew, 4);
    let other_asteroid = EntityTrait::new(3, asteroid.id + 1);
    components::set::<influence::components::Celestial>(other_asteroid.path(),
        components::get::<influence::components::Celestial>(asteroid.path()).unwrap());
    let destination = if in_orbit { asteroid } else { EntityTrait::from_position(other_asteroid.id, 1) };
    components::set::<influence::components::Location>(ship.path(), influence::components::LocationTrait::new(destination));
    let storage = EntityTrait::new(5, 1);
    let path = influence::systems::orders::helpers::order_path(crew, market, 2, 1, 1, storage, 1);
    components::set::<influence::components::order::Order>(path, influence::components::order::Order {
        status: 1, amount: 100, valid_time: 0, maker_fee: 0
    });
    if in_orbit {
        let token = ISwayDispatcher { contract_address: influence::test::helpers::deploy_sway() };
        starknet::testing::set_contract_address(starknet::contract_address_const::<'ADMIN'>());
        token.mint(starknet::contract_address_const::<'PLAYER'>(), 100);
        starknet::testing::set_contract_address(starknet::contract_address_const::<'PLAYER'>());
        let memo = poseidon::poseidon_hash_span(path);
        token.transfer_with_confirmation(starknet::contract_address_const::<'PLAYER'>(), 100, memo,
            starknet::contract_address_const::<'DISPATCHER'>());
        token.transfer_with_confirmation(starknet::contract_address_const::<'PLAYER'>(), 0, memo,
            starknet::contract_address_const::<'DISPATCHER'>());
        starknet::testing::set_contract_address(starknet::contract_address_const::<'DISPATCHER'>());
    }
    let mut state = influence::systems::orders::fill_sell::FillSellOrder::contract_state_for_testing();
    influence::systems::orders::fill_sell::FillSellOrder::run(
        ref state, crew, market, 1, 100, 1, storage, 1, ship, 2, crew, influence::test::mocks::context('PLAYER')
    );
    let incoming = logistics::read(array![ship.into(), 2].span());
    assert(incoming.incoming_operations == 1 && incoming.incoming_mass == 100, 'orbital delivery not booked');
}

#[test]
#[available_gas(150000000)]
fn inventory_v2_market_buy_can_book_cargo_into_same_asteroid_orbit() {
    fill_sell_at_destination(true);
}

#[test]
#[available_gas(70000000)]
#[should_panic(expected: ('E4001: different asteroids',))]
fn inventory_v2_market_buy_cannot_deliver_between_asteroids() {
    fill_sell_at_destination(false);
}

fn remove_approval() {
    let info = starknet::get_tx_info().unbox();
    components::set::<LogisticsApproval>(array!['Active'].span(), LogisticsApproval {
        transaction_hash: info.transaction_hash, account: info.account_contract_address,
        max_delay: 0, delay: 0, active: false
    });
}

#[test]
#[available_gas(12000000)]
fn inventory_v2_zero_work_does_not_require_an_approval() {
    let (entity, inv, context) = setup();
    remove_approval();
    assert(logistics::incoming(entity, 1, inv, array![InventoryItemTrait::new(1, 100)].span(), context) == 0,
        'healthy booking approval');
}

#[test]
#[available_gas(12000000)]
#[should_panic(expected: ('logistics approval required',))]
fn inventory_v2_congestion_growth_rejects_a_missing_approval() {
    let (entity, inv, context) = setup();
    remove_approval();
    logistics::incoming(entity, 1, inv, array![InventoryItemTrait::new(1, 200)].span(), context);
}

#[test]
#[available_gas(12000000)]
#[should_panic(expected: ('stale logistics approval',))]
fn inventory_v2_approval_cannot_leak_into_another_transaction() {
    let (entity, inv, context) = setup();
    let info = starknet::get_tx_info().unbox();
    components::set::<LogisticsApproval>(array!['Active'].span(), LogisticsApproval {
        transaction_hash: info.transaction_hash + 1, account: info.account_contract_address,
        max_delay: 100000, delay: 0, active: true
    });
    logistics::incoming(entity, 1, inv, array![InventoryItemTrait::new(1, 200)].span(), context);
}

fn book_two_operations(max_delay: u64) {
    let (entity, inv, context) = setup();
    let info = starknet::get_tx_info().unbox();
    components::set::<LogisticsApproval>(array!['Active'].span(), LogisticsApproval {
        transaction_hash: info.transaction_hash, account: info.account_contract_address,
        max_delay, delay: 0, active: true
    });
    let first = logistics::incoming(entity, 1, inv, array![InventoryItemTrait::new(1, 200)].span(), context);
    let second = logistics::incoming(entity, 1, inv, array![InventoryItemTrait::new(1, 100)].span(), context);
    assert(first == 288 && second == 2304, 'wrong sequential delays');
    assert(components::get::<LogisticsApproval>(array!['Active'].span()).unwrap().delay == 2592,
        'approval missed cumulative wait');
}

#[test]
#[available_gas(18000000)]
fn inventory_v2_multicall_approval_includes_every_operation_and_its_wait() {
    book_two_operations(2592);
}

#[test]
#[available_gas(18000000)]
#[should_panic(expected: ('logistics quote changed',))]
fn inventory_v2_multicall_cannot_reuse_the_first_operations_approval() {
    book_two_operations(2591);
}

#[test]
#[available_gas(12000000)]
#[should_panic(expected: ('duplicate inventory item',))]
fn inventory_v2_rejects_duplicate_products_before_booking() {
    let (entity, inv, context) = setup();
    logistics::incoming(entity, 1, inv,
        array![InventoryItemTrait::new(1, 50), InventoryItemTrait::new(1, 50)].span(), context);
}


#[test]
#[available_gas(10000000)]
#[should_panic(expected: ('E6040: inventory unavailable',))]
fn inventory_v2_new_incoming_cannot_bypass_a_locked_inventory() {
    let (entity, mut inv, context) = setup();
    inv.disable();
    logistics::incoming(entity, 1, inv, array![InventoryItemTrait::new(1, 100)].span(), context);
}

fn create_buy_at_storage(locked: bool, restricted: bool, duplicate: bool) -> (influence::types::Entity, u64) {
    influence::test::helpers::init();
    influence::test::mocks::constants();
    let (_, mut inv, context) = setup();
    starknet::testing::set_block_timestamp(context.now);
    influence::contracts::set('Escrow', starknet::contract_address_const::<'ESCROW'>());
    influence::contracts::set('Sway', starknet::contract_address_const::<'SWAY'>());
    influence::test::mocks::modifier_type(modifiers::MARKETPLACE_FEE_ENFORCEMENT);
    influence::test::mocks::modifier_type(modifiers::MARKETPLACE_FEE_REDUCTION);
    influence::test::mocks::modifier_type(modifiers::HOPPER_TRANSPORT_TIME);
    influence::test::mocks::modifier_type(modifiers::FREE_TRANSPORT_DISTANCE);
    influence::test::mocks::modifier_type(modifiers::INVENTORY_MASS_CAPACITY);
    influence::test::mocks::modifier_type(modifiers::INVENTORY_VOLUME_CAPACITY);
    let asteroid = influence::test::mocks::asteroid();
    let crew = influence::test::mocks::delegated_crew(1, 'PLAYER');
    let station = influence::test::mocks::public_habitat(crew, 1);
    components::set::<influence::components::Location>(station.path(),
        influence::components::LocationTrait::new(EntityTrait::from_position(asteroid.id, 1)));
    components::set::<influence::components::Location>(crew.path(), influence::components::LocationTrait::new(station));
    let market = influence::test::mocks::public_marketplace(crew, 2);
    components::set::<influence::components::Location>(market.path(),
        influence::components::LocationTrait::new(EntityTrait::from_position(asteroid.id, 500)));
    let mut exchange = components::get::<influence::components::Exchange>(market.path()).unwrap();
    exchange.maker_fee = 0;
    components::set::<influence::components::Exchange>(market.path(), exchange);
    let storage = influence::test::mocks::public_warehouse(crew, 3);
    components::set::<influence::components::Location>(storage.path(),
        influence::components::LocationTrait::new(EntityTrait::from_position(asteroid.id, 1000)));
    inventory::add_unchecked(ref inv, array![InventoryItemTrait::new(1, 600)].span());
    if restricted {
        components::set::<InventoryType>(array![999].span(), InventoryType {
            mass: 1000, volume: 1000, modifiable: false,
            products: array![InventoryItemTrait::new(2, 4294967295)].span()
        });
        inv = InventoryTrait::new(999);
    }
    if locked { inv.disable(); }
    let path = array![storage.into(), 2].span();
    components::set::<Inventory>(path, inv);
    let mut state = influence::systems::orders::create_buy::CreateBuyOrder::contract_state_for_testing();
    influence::systems::orders::create_buy::CreateBuyOrder::run(
        ref state, market, 1, 100, 1, storage, 2, crew, starknet::contract_address_const::<'PLAYER'>(),
        1, starknet::contract_address_const::<'SWAY'>(), 100, influence::test::mocks::context('ESCROW')
    );
    if duplicate {
        let ready = components::get::<influence::components::Crew>(crew.path()).unwrap().ready_at;
        starknet::testing::set_block_timestamp(ready);
        influence::systems::orders::create_buy::CreateBuyOrder::run(
            ref state, market, 1, 100, 1, storage, 2, crew, starknet::contract_address_const::<'PLAYER'>(),
            1, starknet::contract_address_const::<'SWAY'>(), 100, influence::test::mocks::context('ESCROW')
        );
    }
    let updated = components::get::<Inventory>(path).unwrap();
    assert(updated.mass == 1500 && updated.reserved_mass == 0, 'buy order reserved storage');
    assert(logistics::read(path).incoming_operations == 0, 'buy order forecast goods');
    assert(logistics::read(path).open_buy_orders == 1, 'missing buy restriction');
    (storage, context.now)
}

#[test]
#[available_gas(70000000)]
fn inventory_v2_buy_order_can_open_above_capacity_without_reserving_goods() {
    create_buy_at_storage(false, false, false);
}

#[test]
#[available_gas(70000000)]
#[should_panic(expected: ('E6040: inventory unavailable',))]
fn inventory_v2_buy_order_cannot_open_against_a_locked_inventory() {
    create_buy_at_storage(true, false, false);
}


#[test]
#[available_gas(70000000)]
#[should_panic(expected: ('E6024: product not allowed',))]
fn inventory_v2_buy_order_cannot_request_an_incompatible_storage_product() {
    create_buy_at_storage(false, true, false);
}


#[test]
#[available_gas(100000000)]
#[should_panic(expected: ('cancel existing buy order',))]
fn inventory_v2_buy_order_cannot_overwrite_live_escrow_with_the_same_key() {
    create_buy_at_storage(false, false, true);
}

#[test]
#[available_gas(120000000)]
fn inventory_v2_sell_topups_count_one_order_and_cancellation_clears_it() {
    influence::test::helpers::init();
    influence::test::mocks::constants();
    let (_, inv, context) = setup();
    starknet::testing::set_block_timestamp(context.now);
    for modifier in array![modifiers::MARKETPLACE_FEE_ENFORCEMENT, modifiers::MARKETPLACE_FEE_REDUCTION,
        modifiers::HOPPER_TRANSPORT_TIME, modifiers::FREE_TRANSPORT_DISTANCE,
        modifiers::INVENTORY_MASS_CAPACITY, modifiers::INVENTORY_VOLUME_CAPACITY].span() {
        influence::test::mocks::modifier_type(*modifier);
    };
    let asteroid = influence::test::mocks::asteroid();
    let crew = influence::test::mocks::delegated_crew(1, 'PLAYER');
    let station = influence::test::mocks::public_habitat(crew, 1);
    let market = influence::test::mocks::public_marketplace(crew, 2);
    let storage = influence::test::mocks::public_warehouse(crew, 3);
    let lot = EntityTrait::from_position(asteroid.id, 1);
    for building in array![station, market, storage] {
        components::set::<influence::components::Location>(building.path(), influence::components::LocationTrait::new(lot));
    };
    components::set::<influence::components::Location>(crew.path(), influence::components::LocationTrait::new(station));
    let path = array![storage.into(), 2].span();
    components::set::<Inventory>(path, inv);
    let mut create_state = influence::systems::orders::create_sell::CreateSellOrder::contract_state_for_testing();
    influence::systems::orders::create_sell::CreateSellOrder::run(
        ref create_state, market, 1, 100, 1, storage, 2, crew, influence::test::mocks::context('PLAYER')
    );
    let ready = components::get::<influence::components::Crew>(crew.path()).unwrap().ready_at;
    starknet::testing::set_block_timestamp(ready);
    influence::systems::orders::create_sell::CreateSellOrder::run(
        ref create_state, market, 1, 100, 1, storage, 2, crew, influence::test::mocks::context('PLAYER')
    );
    assert(components::get::<influence::components::Exchange>(market.path()).unwrap().orders == 1,
        'topup counted twice');
    let order_path = influence::systems::orders::helpers::order_path(crew, market, 2, 1, 1, storage, 2);
    assert(components::get::<influence::components::order::Order>(order_path).unwrap().amount == 200, 'topup lost goods');
    assert(logistics::read(path).escrow_mass == 200, 'topup lost escrow');
    let mut cancel_state = influence::systems::orders::cancel_sell::CancelSellOrder::contract_state_for_testing();
    influence::systems::orders::cancel_sell::CancelSellOrder::run(
        ref cancel_state, crew, market, 1, 1, storage, 2, crew, influence::test::mocks::context('PLAYER')
    );
    assert(components::get::<influence::components::Exchange>(market.path()).unwrap().orders == 0,
        'cancel left phantom orders');
    assert(logistics::read(path).escrow_mass == 0 && logistics::read(path).incoming_mass == 200,
        'cancel lost goods ownership');
}

#[test]
#[available_gas(70000000)]
fn inventory_v2_public_add_can_extend_another_controllers_handling_queue() {
    influence::test::helpers::init();
    influence::test::mocks::constants();
    let (_, target_inv, context) = setup();
    starknet::testing::set_block_timestamp(context.now);
    let asteroid = influence::test::mocks::asteroid();
    let sender = influence::test::mocks::delegated_crew(1, 'PLAYER');
    let receiver = influence::test::mocks::delegated_crew(2, 'RECIPIENT');
    influence::test::mocks::station_type(influence::components::station_type::types::STANDARD_QUARTERS);
    for modifier in array![modifiers::HOPPER_TRANSPORT_TIME, modifiers::FREE_TRANSPORT_DISTANCE,
        modifiers::INVENTORY_MASS_CAPACITY, modifiers::INVENTORY_VOLUME_CAPACITY].span() {
        influence::test::mocks::modifier_type(*modifier);
    };
    let source = influence::test::mocks::public_warehouse(sender, 3);
    let target = influence::test::mocks::public_warehouse(receiver, 4);
    let lot = EntityTrait::from_position(asteroid.id, 1);
    for entity in array![sender, source, target] {
        components::set::<influence::components::Location>(entity.path(), influence::components::LocationTrait::new(lot));
    };
    components::set::<influence::components::PublicPolicy>(
        influence::systems::policies::helpers::policy_path(target, influence::config::permissions::ADD_PRODUCTS),
        influence::components::PublicPolicy { public: true }
    );
    components::set::<InventoryType>(array![998].span(), InventoryType {
        mass: 100000, volume: 100000, modifiable: false, products: array![].span()
    });
    let mut source_inv = InventoryTrait::new(998);
    let goods = array![InventoryItemTrait::new(1, 1600)].span();
    inventory::add_unchecked(ref source_inv, goods);
    components::set::<Inventory>(array![source.into(), 2].span(), source_inv);
    components::set::<Inventory>(array![target.into(), 2].span(), target_inv);
    let info = starknet::get_tx_info().unbox();
    components::set::<LogisticsApproval>(array!['Active'].span(), LogisticsApproval {
        transaction_hash: info.transaction_hash, account: info.account_contract_address,
        max_delay: 2000000, delay: 0, active: true
    });
    let mut state = influence::systems::deliveries::send::SendDelivery::contract_state_for_testing();
    influence::systems::deliveries::send::SendDelivery::run(
        ref state, source, 2, goods, target, 2, sender, influence::test::mocks::context('PLAYER')
    );
    let queued = logistics::read(array![target.into(), 2].span());
    assert(queued.incoming_mass == 1600, 'public cargo not committed');
    assert(queued.handling_ready_at - context.now == 972000, 'other controller queue changed');
}


#[test]
#[available_gas(80000000)]
#[should_panic(expected: ('inventory buy orders pending',))]
fn inventory_v2_buy_order_blocks_disabling_empty_storage() {
    let (storage, _) = create_buy_at_storage(false, false, false);
    let crew = EntityTrait::new(1, 1);
    let ready = components::get::<influence::components::Crew>(crew.path()).unwrap().ready_at;
    starknet::testing::set_block_timestamp(ready);
    components::set::<Inventory>(array![storage.into(), 2].span(), InventoryTrait::new(999));
    let mut state = influence::systems::construction::construction_deconstruct::ConstructionDeconstruct::contract_state_for_testing();
    influence::systems::construction::construction_deconstruct::ConstructionDeconstruct::run(
        ref state, storage, crew, influence::test::mocks::context('PLAYER')
    );
}

#[test]
#[available_gas(80000000)]
#[should_panic(expected: ('inventory buy orders pending',))]
fn inventory_v2_buy_order_blocks_flight_even_without_reserved_capacity() {
    let (storage, now) = create_buy_at_storage(false, false, false);
    logistics::assert_flight_ready(array![storage.into(), 2].span(), InventoryTrait::new(999),
        EntityTrait::new(1, 1), now);
}

#[test]
#[available_gas(15000000)]
fn inventory_v2_buy_restrictions_are_counted_per_slot_and_exclude_legacy_orders() {
    let (entity, inv, context) = setup();
    let path = array![entity.into(), 1].span();
    let other_slot = array![entity.into(), 2].span();
    let first = array![11].span();
    let second = array![12].span();
    logistics::mark_order(first);
    logistics::mark_order(second);
    logistics::open_buy_order(path);
    logistics::open_buy_order(path);
    logistics::open_buy_order(other_slot);
    assert(logistics::read(path).open_buy_orders == 2, 'two orders not counted');
    assert(logistics::read(other_slot).open_buy_orders == 1, 'slot not independent');
    let state = logistics::read(path);
    assert(state.incoming_mass == 0 && state.incoming_volume == 0 && state.incoming_operations == 0 &&
        state.handling_ready_at == 0, 'bid forecast goods or handling');
    logistics::close_buy_order(path, array![13].span());
    assert(logistics::read(path).open_buy_orders == 2, 'legacy consumed new counter');
    logistics::close_buy_order(path, first);
    assert(logistics::read(path).open_buy_orders == 1, 'one close released all orders');
    logistics::close_buy_order(path, second);
    logistics::assert_unencumbered(path, context.now);
    assert(logistics::read(path).open_buy_orders == 0, 'last order not released');
    assert(logistics::read(other_slot).open_buy_orders == 1, 'close affected other slot');
    assert(inv.reserved_mass == 0 && inv.reserved_volume == 0, 'bid reserved storage');
}
