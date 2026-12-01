use influence::components::ComponentTrait;

#[derive(Copy, Drop, Serde, starknet::Store)]
struct PendingFood {
    effective_at: u64,
    previous_last_fed: u64
}
impl PendingFoodComponent of ComponentTrait<PendingFood> {
    fn name() -> felt252 { 'PendingFood' }
    fn version() -> u64 { 0 }
    fn is_set(data: PendingFood) -> bool { data.effective_at != 0 }
}
