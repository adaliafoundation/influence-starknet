use array::{ArrayTrait, SpanTrait};
use cmp::{max, min};
use core::num::traits::WideMul;
use cubit::f64::{Fixed, ONE};
use influence::{components, config};
use influence::common::crew::CrewDetailsTrait;
use influence::components::modifier_type::types;
use influence::components::{Inventory, InventoryTrait, InventoryLogistics};
use influence::components::inventory_type::{InventoryType, InventoryTypeTrait};
use influence::types::{Entity, EntityTrait, InventoryItem, InventoryContentsTrait};

const COEFFICIENT: u64 = 864000; // 240 player-facing hours.
const MAX_TOTAL: u64 = 1125899906842623; // Existing Inventory packing limit.
const MAX_FINISH: u64 = 68719476735; // Existing Delivery finish_time packing limit.

#[derive(Copy, Drop)]
struct HandlingContext {
    now: u64,
    mass_eff: Fixed,
    volume_eff: Fixed
}

fn enabled() -> bool { config::get('INVENTORY_V2_ENABLED') == 1 }

// Integrate the quadratic marginal cost, rounding once per dimension, in seconds.
// The 50-bit quantity and u64 capacity bounds keep all intermediates below u256.
fn dimension_work(before: u64, after: u64, capacity: u64, coefficient: u64) -> u64 {
    assert(capacity != 0, 'zero logistics capacity');
    assert(before <= MAX_TOTAL && after <= MAX_TOTAL, 'logistics total exceeded');
    if before == after || max(before, after) <= capacity { return 0; }
    let low: u256 = (min(before, after) - min(min(before, after), capacity)).into();
    let high: u256 = (max(before, after) - min(max(before, after), capacity)).into();
    let cap: u256 = capacity.into();
    let numerator = (high * high * high - low * low * low) * coefficient.into();
    let denominator = 3 * cap * cap * cap;
    let seconds = numerator / denominator + if numerator % denominator != 0 { 1 } else { 0 };
    assert(seconds <= MAX_FINISH.into(), 'handling duration exceeded');
    seconds.try_into().unwrap()
}

fn handling_work(
    before_mass: u64, before_volume: u64, after_mass: u64, after_volume: u64,
    mass_capacity: u64, volume_capacity: u64, coefficient: u64
) -> u64 {
    max(
        dimension_work(before_mass, after_mass, mass_capacity, coefficient),
        dimension_work(before_volume, after_volume, volume_capacity, coefficient)
    )
}

fn schedule(now: u64, ready_at: u64, work: u64) -> (u64, u64) {
    let finish = max(now, ready_at) + work;
    assert(finish <= MAX_FINISH, 'logistics finish exceeded');
    (finish, finish - now)
}

fn read(path: Span<felt252>) -> InventoryLogistics {
    components::get::<InventoryLogistics>(path).unwrap_or(InventoryLogistics {
        incoming_mass: 0, incoming_volume: 0, escrow_mass: 0, escrow_volume: 0,
        handling_ready_at: 0, incoming_operations: 0, open_buy_orders: 0
    })
}

fn capacities(config: InventoryType, context: HandlingContext) -> (u64, u64) {
    if config.modifiable {
        (
            (WideMul::wide_mul(config.mass, context.mass_eff.mag) / ONE.into()).try_into().unwrap(),
            (WideMul::wide_mul(config.volume, context.volume_eff.mag) / ONE.into()).try_into().unwrap()
        )
    } else { (config.mass, config.volume) }
}

fn book(
    path: Span<felt252>, inventory: Inventory, incoming: bool,
    mass: u64, volume: u64, context: HandlingContext
) -> u64 {
    if !enabled() { return 0; }
    let mut state = read(path);
    let before_mass = inventory.mass + state.incoming_mass + state.escrow_mass;
    let before_volume = inventory.volume + state.incoming_volume + state.escrow_volume;
    let (after_mass, after_volume) = if incoming {
        (before_mass + mass, before_volume + volume)
    } else { (before_mass - mass, before_volume - volume) };
    let (mass_capacity, volume_capacity) = capacities(
        influence::common::building_modules::inventory_config(path, inventory.inventory_type), context
    );
    let work = handling_work(
        before_mass, before_volume, after_mass, after_volume,
        mass_capacity, volume_capacity, COEFFICIENT
    );
    let (finish, delay) = schedule(context.now, state.handling_ready_at, work);
    if delay == 0 { return 0; }
    record_delay(delay);
    state.handling_ready_at = finish;
    components::set::<InventoryLogistics>(path, state);
    delay
}

fn incoming(
    destination: Entity, slot: u64, inventory: Inventory,
    items: Span<InventoryItem>, context: HandlingContext
) -> u64 {
    if !enabled() { return 0; }
    inventory.assert_ready();
    influence::common::inventory::validate_items(items);
    let path = array![destination.into(), slot.into()].span();
    let (mass, volume) = influence::common::inventory::totals(items);
    account_incoming_products(path, inventory, items, true);
    let delay = book(path, inventory, true, mass, volume, context);
    let mut state = read(path);
    state.incoming_mass += mass;
    state.incoming_volume += volume;
    state.incoming_operations += 1;
    components::set::<InventoryLogistics>(path, state);
    delay
}

fn settle(destination: Entity, slot: u64, items: Span<InventoryItem>) {
    let path = array![destination.into(), slot.into()].span();
    let (mass, volume) = influence::common::inventory::totals(items);
    let inventory = components::get::<Inventory>(path).expect('settlement inventory missing');
    account_incoming_products(path, inventory, items, false);
    let mut state = read(path);
    state.incoming_mass -= mass;
    state.incoming_volume -= volume;
    state.incoming_operations -= 1;
    components::set::<InventoryLogistics>(path, state);
}

#[cfg(test)]
mod tests {
    #[test]
    fn logistics_calibration_and_symmetry() {
        assert(super::dimension_work(900, 1000, 1000, 864000) == 0, 'healthy work');
        assert(super::dimension_work(1150, 1250, 1000, 864000) == 3528, '125 percent');
        assert(super::dimension_work(1400, 1500, 1000, 864000) == 17568, '150 percent');
        assert(super::dimension_work(1500, 1400, 1000, 864000) == 17568, 'symmetric work');
        assert(super::dimension_work(2000, 1000, 1000, 864000) == 288000, 'recover 200 percent');
    }
    #[test]
    fn logistics_virtual_queue_does_not_reserve_future_arrival() {
        let (ready, delay) = super::schedule(1000, 0, 600);
        assert(ready == 1600 && delay == 600, 'first booking');
        let (next, next_delay) = super::schedule(1000, ready, 300);
        assert(next == 1900 && next_delay == 900, 'shared queue');
        assert(1000 + 86400 + delay == 88000, 'long job finish');
        let (later, zero_work_delay) = super::schedule(1100, next, 0);
        assert(later == next && zero_work_delay == 800, 'keep previous workload');
    }
    #[test]
    fn logistics_uses_bottleneck_dimension() {
        assert(super::handling_work(100, 1400, 200, 1500, 1000, 1000, 864000) == 17568, 'volume bottleneck');
        assert(super::handling_work(1400, 100, 1500, 200, 1000, 1000, 864000) == 17568, 'mass bottleneck');
    }
    #[test]
    fn logistics_partition_rounding_cannot_discount_work() {
        let batch = super::dimension_work(1000, 1500, 1000, 864000);
        let mut total = 0;
        let mut x = 1000;
        loop {
            if x >= 1500 { break; }
            total += super::dimension_work(x, x + 1, 1000, 864000);
            x += 1;
        };
        assert(total >= batch && total < batch + 500, 'split work rounding');
    }
}

fn context(crew: Entity, now: u64) -> HandlingContext {
    let mut details = CrewDetailsTrait::new(crew);
    HandlingContext {
        now,
        mass_eff: details.bonus(types::INVENTORY_MASS_CAPACITY, now),
        volume_eff: details.bonus(types::INVENTORY_VOLUME_CAPACITY, now)
    }
}

fn outgoing(path: Span<felt252>, inventory: Inventory, items: Span<InventoryItem>, crew: Entity, now: u64) -> u64 {
    if !enabled() { return 0; }
    let (mass, volume) = influence::common::inventory::totals(items);
    book(path, inventory, false, mass, volume, context(crew, now))
}

fn add_escrow(path: Span<felt252>, items: Span<InventoryItem>) {
    if !enabled() { return; }
    let (mass, volume) = influence::common::inventory::totals(items);
    account_escrow_products(path, items, true);
    let mut state = read(path);
    state.escrow_mass += mass;
    state.escrow_volume += volume;
    assert(state.escrow_mass <= MAX_TOTAL && state.escrow_volume <= MAX_TOTAL, 'escrow total exceeded');
    components::set::<InventoryLogistics>(path, state);
}

fn release_escrow(path: Span<felt252>, items: Span<InventoryItem>) {
    let (mass, volume) = influence::common::inventory::totals(items);
    account_escrow_products(path, items, false);
    let mut state = read(path);
    state.escrow_mass -= mass;
    state.escrow_volume -= volume;
    components::set::<InventoryLogistics>(path, state);
}

fn new_delivery(delivery: Entity) -> bool {
    enabled() && delivery.id > config::get('INVENTORY_V2_DELIVERY_CUTOVER').try_into().unwrap()
}

fn assert_flight_ready(path: Span<felt252>, inventory: Inventory, crew: Entity, now: u64) {
    if !enabled() { return; }
    let state = read(path);
    assert(state.open_buy_orders == 0, 'inventory buy orders pending');
    let (mass_capacity, volume_capacity) = capacities(InventoryTypeTrait::by_type(inventory.inventory_type), context(crew, now));
    assert(inventory.mass <= mass_capacity && inventory.volume <= volume_capacity, 'ship inventory overfilled');
    assert(inventory.reserved_mass == 0 && inventory.reserved_volume == 0, influence::config::errors::DELIVERY_IN_PROGRESS);
    assert(state.incoming_operations == 0 && state.escrow_mass == 0 && state.escrow_volume == 0, 'ship obligations pending');
    assert(state.handling_ready_at <= now, 'ship handling pending');
}

fn is_order_v2(path: Span<felt252>) -> bool {
    components::inventory_accounting_v2('Order', path)
}
fn mark_order(path: Span<felt252>) {
    if enabled() {
        components::mark_inventory_accounting_v2('Order', path);
    }
}

fn open_buy_order(path: Span<felt252>) {
    if !enabled() { return; }
    let mut state = read(path);
    state.open_buy_orders += 1;
    components::set::<InventoryLogistics>(path, state);
}

fn close_buy_order(path: Span<felt252>, order: Span<felt252>) {
    if !is_order_v2(order) { return; }
    let mut state = read(path);
    assert(state.open_buy_orders > 0, 'invalid buy order count');
    state.open_buy_orders -= 1;
    components::set::<InventoryLogistics>(path, state);
}

fn record_delay(delay: u64) {
    let path = array!['Active'].span();
    let mut approval = components::get::<influence::components::LogisticsApproval>(path).expect('logistics approval required');
    let info = starknet::get_tx_info().unbox();
    assert(approval.transaction_hash == info.transaction_hash && approval.account == info.account_contract_address,
        'stale logistics approval');
    approval.delay += delay;
    assert(approval.delay <= approval.max_delay, 'logistics quote changed');
    components::set::<influence::components::LogisticsApproval>(path, approval);
}

fn product_path(path: Span<felt252>, product: u64) -> Span<felt252> {
    let mut result = array![];
    for value in path { result.append(*value); };
    result.append(product.into());
    result.span()
}
fn product_state(path: Span<felt252>) -> influence::components::LogisticsProduct {
    components::get::<influence::components::LogisticsProduct>(path)
        .unwrap_or(influence::components::LogisticsProduct { incoming: 0, escrow: 0 })
}
fn account_incoming_products(path: Span<felt252>, inventory: Inventory, items: Span<InventoryItem>, add: bool) {
    let config = InventoryTypeTrait::by_type(inventory.inventory_type);
    for item in items {
        if *item.amount == 0 { continue; }
        let key = product_path(path, *item.product);
        let mut product = product_state(key);
        if add {
            let limit = if config.products.len() == 0 { 4294967295 } else { config.products.amount_of(*item.product) };
            assert(*item.amount > 0 && limit != 0, 'product not allowed');
            assert(inventory.contents.amount_of(*item.product) + inventory.reservations.amount_of(*item.product)
                + product.incoming + product.escrow + *item.amount <= limit,
                'incoming product exceeded');
            product.incoming += *item.amount;
        } else { product.incoming -= *item.amount; }
        components::set::<influence::components::LogisticsProduct>(key, product);
    };
}
fn account_escrow_products(path: Span<felt252>, items: Span<InventoryItem>, add: bool) {
    for item in items {
        if *item.amount == 0 { continue; }
        let key = product_path(path, *item.product);
        let mut product = product_state(key);
        if add { product.escrow += *item.amount; } else { product.escrow -= *item.amount; }
        components::set::<influence::components::LogisticsProduct>(key, product);
    };
}

fn required_systems() -> Span<felt252> {
    array![
        'BeginLogistics', 'EndLogistics', 'ReadInventoryConfiguration', 'ReadLogisticsAccounting', 'PreviewLogistics', 'SendDelivery', 'PackageDelivery', 'AcceptDelivery',
        'ReceiveDelivery', 'CancelDelivery', 'DumpDelivery', 'CreateBuyOrder', 'CreateSellOrder',
        'FillBuyOrder', 'FillSellOrder', 'CancelSellOrder', 'ProcessProductsStart', 'ProcessProductsFinish',
        'ExtractResourceStart', 'BaselineExtractResourceStart', 'ExtractResourceFinish', 'AssembleShipStart',
        'ConstructionStart', 'ConstructionAbandon', 'ConstructionFinish', 'ConstructionDeconstruct', 'ResupplyFood', 'ResupplyFoodFromExchange',
        'ProspectingSample', 'SampleDepositStart', 'SampleDepositImprove', 'SampleDepositFinish',
        'TransitBetweenStart', 'UndockShip', 'DockShip', 'ActivateEmergency', 'DeactivateEmergency',
        'CollectEmergencyPropellant', 'AssembleShipFinish', 'EjectCrew', 'StationCrew', 'ExchangeCrew', 'ClaimArrivalReward', 'SeedOrders', 'WriteComponent', 'ReadComponent', 'TypeComponent'
    ].span()
}

fn assert_unencumbered(path: Span<felt252>, now: u64) {
    if !enabled() { return; }
    let state = read(path);
    assert(state.open_buy_orders == 0, 'inventory buy orders pending');
    assert(state.incoming_operations == 0 && state.escrow_mass == 0 && state.escrow_volume == 0,
        'inventory obligations pending');
    assert(state.handling_ready_at <= now, 'inventory handling pending');
}
