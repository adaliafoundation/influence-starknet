use influence::components::ComponentTrait;
use starknet::ContractAddress;

#[derive(Copy, Drop, Serde, starknet::Store)]
struct LogisticsApproval {
    transaction_hash: felt252,
    account: ContractAddress,
    max_delay: u64,
    delay: u64,
    active: bool
}
impl LogisticsApprovalComponent of ComponentTrait<LogisticsApproval> {
    fn name() -> felt252 { 'LogisticsApproval' }
    fn version() -> u64 { 0 }
    fn is_set(data: LogisticsApproval) -> bool { data.active }
}
