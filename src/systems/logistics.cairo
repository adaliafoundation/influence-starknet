#[starknet::contract]
mod BeginLogistics {
    #[external(v0)]
    fn inventory_version(self: @ContractState) -> u64 { 2 }

    use influence::{components, common::logistics};
    use influence::components::LogisticsApproval;
    use influence::types::{Context, ContextTrait};
    #[storage]
    struct Storage {}
    #[external(v0)]
    fn run(ref self: ContractState, max_delay: u64, context: Context) {
        assert(logistics::enabled(), 'inventory v2 not enabled');
        let info = starknet::get_tx_info().unbox();
        assert(context.caller == info.account_contract_address, 'approval must be direct');
        let path = array!['Active'].span();
        if let Option::Some(previous) = components::get::<LogisticsApproval>(path) {
            assert(previous.transaction_hash != info.transaction_hash, 'logistics approval active');
        }
        components::set::<LogisticsApproval>(path, LogisticsApproval {
            transaction_hash: info.transaction_hash, account: context.caller,
            max_delay, delay: 0, active: true
        });
    }
}

#[starknet::contract]
mod EndLogistics {
    #[external(v0)]
    fn inventory_version(self: @ContractState) -> u64 { 2 }

    use influence::components;
    use influence::components::LogisticsApproval;
    use influence::types::Context;
    #[storage]
    struct Storage {}
    #[external(v0)]
    fn run(ref self: ContractState, context: Context) {
        let path = array!['Active'].span();
        let mut approval = components::get::<LogisticsApproval>(path).expect('logistics approval missing');
        let info = starknet::get_tx_info().unbox();
        assert(approval.transaction_hash == info.transaction_hash && approval.account == context.caller,
            'wrong logistics approval');
        approval.active = false;
        components::set::<LogisticsApproval>(path, approval);
    }
}

#[derive(Copy, Drop, Serde)]
struct InventorySystemUpdate { name: felt252, class_hash: starknet::ClassHash }

#[starknet::contract]
mod ConfigureInventory {
    use array::ArrayTrait;
    use starknet::{ClassHash, SyscallResultTrait};
    use influence::{config, systems};
    use influence::common::logistics;
    use influence::types::{Context, ContextTrait};
    use influence::contracts::dispatcher::Dispatcher::{Event as DispatcherEvent, SystemRegistered};
    use super::InventorySystemUpdate;
    #[storage]
    struct Storage {}
    #[external(v0)]
    fn run(ref self: ContractState, expected_delivery_id: u64, updates: Span<InventorySystemUpdate>, context: Context) {
        assert(context.is_admin(), 'inventory admin only');
        assert(!logistics::enabled(), 'inventory already activated');
        assert(influence::common::mining_rate::enabled(), 'activate prospecting first');
        assert(influence::entities::current_id('Delivery') == expected_delivery_id, 'delivery cutoff changed');
        let required = logistics::required_systems();
        assert(updates.len() == required.len(), 'incomplete inventory update');
        let mut index = 0;
        for update in updates {
            assert(*update.name == *required.at(index), 'wrong inventory system');
            assert(*update.class_hash != 0.try_into().unwrap(), 'inventory class missing');
            systems::set(*update.name, *update.class_hash);
            let event = DispatcherEvent::SystemRegistered(SystemRegistered { name: *update.name, class_hash: *update.class_hash });
            let mut keys = array![];
            let mut data = array![];
            starknet::Event::append_keys_and_data(@event, ref keys, ref data);
            starknet::syscalls::emit_event_syscall(keys.span(), data.span()).unwrap_syscall();
            index += 1;
        };
        config::set_with_event('INVENTORY_V2_DELIVERY_CUTOVER', expected_delivery_id.into());
        config::set_with_event('INVENTORY_V2_ENABLED', 1);
    }
}

#[starknet::contract]
mod PreviewLogistics {
    #[external(v0)]
    fn inventory_version(self: @ContractState) -> u64 { 2 }

    use influence::components;
    use influence::components::{Inventory, InventoryTrait};
    use influence::components::inventory_type::InventoryTypeTrait;
    use influence::common::{inventory, logistics};
    use influence::types::{Context, Entity, EntityTrait, InventoryItem};
    #[storage]
    struct Storage {}
    #[external(v0)]
    fn run(self: @ContractState, entity: Entity, slot: u64, products: Span<InventoryItem>, incoming: bool,
        caller_crew: Entity, context: Context) -> (u64, u64, u64) {
        let path = array![entity.into(), slot.into()].span();
        let inv = components::get::<Inventory>(path).expect('inventory missing');
        let state = logistics::read(path);
        let before_mass = inv.mass + state.incoming_mass + state.escrow_mass;
        let before_volume = inv.volume + state.incoming_volume + state.escrow_volume;
        let (mass, volume) = inventory::totals(products);
        let (after_mass, after_volume) = if incoming { (before_mass + mass, before_volume + volume) }
            else { (before_mass - mass, before_volume - volume) };
        let (mass_cap, volume_cap) = logistics::capacities(influence::common::building_modules::inventory_config(path, inv.inventory_type),
            logistics::context(caller_crew, context.now));
        let work = logistics::handling_work(before_mass, before_volume, after_mass, after_volume,
            mass_cap, volume_cap, logistics::COEFFICIENT);
        let (ready, delay) = logistics::schedule(context.now, state.handling_ready_at, work);
        (work, delay - work, ready)
    }
}

#[starknet::contract]
mod ReadInventoryConfiguration {
    use influence::{config, entities};
    use influence::common::logistics;
    use influence::types::Context;
    #[storage]
    struct Storage {}
    #[external(v0)]
    fn inventory_version(self: @ContractState) -> u64 { 2 }
    #[external(v0)]
    fn run(self: @ContractState, context: Context) -> (bool, u64, u64, u64) {
        (logistics::enabled(), config::get('INVENTORY_V2_DELIVERY_CUTOVER').try_into().unwrap(),
            logistics::COEFFICIENT, entities::current_id('Delivery'))
    }
}

#[starknet::contract]
mod ReadLogisticsAccounting {
    use influence::components;
    use influence::types::Context;
    #[storage]
    struct Storage {}
    #[external(v0)]
    fn inventory_version(self: @ContractState) -> u64 { 2 }
    #[external(v0)]
    fn run(self: @ContractState, component: felt252, path: Span<felt252>, context: Context) -> bool {
        assert(component == 'Order' || component == 'Processor' || component == 'Extractor', 'unsupported accounting scope');
        components::inventory_accounting_v2(component, path)
    }
}
