use influence::components::ComponentTrait;

// Scheduling summaries only; goods remain owned by Inventory, Delivery, Order or a job.
#[derive(Copy, Drop, Serde, starknet::Store)]
struct InventoryLogistics {
    incoming_mass: u64,
    incoming_volume: u64,
    escrow_mass: u64,
    escrow_volume: u64,
    handling_ready_at: u64,
    incoming_operations: u64,
    open_buy_orders: u64
}

impl InventoryLogisticsComponent of ComponentTrait<InventoryLogistics> {
    fn name() -> felt252 { 'InventoryLogistics' }
    fn version() -> u64 { 0 }
    fn is_set(data: InventoryLogistics) -> bool {
        data.handling_ready_at != 0 || data.incoming_operations != 0 || data.open_buy_orders != 0 ||
        data.escrow_mass != 0 || data.escrow_volume != 0
    }
}
