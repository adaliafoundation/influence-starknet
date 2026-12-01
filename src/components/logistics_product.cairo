use influence::components::ComponentTrait;

#[derive(Copy, Drop, Serde, starknet::Store)]
struct LogisticsProduct { incoming: u64, escrow: u64 }
impl LogisticsProductComponent of ComponentTrait<LogisticsProduct> {
    fn name() -> felt252 { 'LogisticsProduct' }
    fn version() -> u64 { 0 }
    fn is_set(data: LogisticsProduct) -> bool { data.incoming != 0 || data.escrow != 0 }
}
