use influence::types::{Entity, EntityTrait, Context};
use influence::components::Delivery;
use influence::systems::deliveries::SendDelivery::DeliverySent;

// Recovery uses the ordinary delivery event as well as the module event so
// existing delivery indexing, notifications and settlement UI see the return.
fn recovery_event(recovery: Entity, crew: Entity, context: Context) -> Option<DeliverySent> {
    if recovery.id == 0 { return Option::None; }
    let data = influence::components::get::<Delivery>(recovery.path()).expect('recovery missing');
    Option::Some(DeliverySent {
        origin: data.origin, origin_slot: data.origin_slot, products: data.contents,
        dest: data.dest, dest_slot: data.dest_slot, delivery: recovery,
        finish_time: data.finish_time, caller_crew: crew, caller: context.caller
    })
}

#[starknet::contract]
mod ModuleInstallStart {
    use influence::common::building_modules::lifecycle;
    use influence::common::source_allocations::SourceAllocation;
    use influence::components::ModuleInstallation;
    use influence::types::{Entity, EntityTrait, Context};
    #[storage]
    struct Storage {}
    #[derive(Copy, Drop, starknet::Event)]
    struct ModuleInstallationStarted {
        building: Entity,
        installation: ModuleInstallation,
        sources: Span<SourceAllocation>,
        caller_crew: Entity,
        caller: starknet::ContractAddress
    }
    #[event]
    #[derive(Copy, Drop, starknet::Event)]
    enum Event {
        ModuleInstallationStarted: ModuleInstallationStarted
    }
    #[external(v0)]
    fn inventory_version(self: @ContractState) -> u64 {
        2
    }
    #[external(v0)]
    fn run(
        ref self: ContractState,
        building: Entity,
        slot: u64,
        module_type: u64,
        sources: Span<SourceAllocation>,
        caller_crew: Entity,
        context: Context
    ) {
        let installation = lifecycle::start(
            building, slot, module_type, sources, caller_crew, context
        );
        self
            .emit(
                ModuleInstallationStarted {
                    building, installation, sources, caller_crew, caller: context.caller
                }
            );
    }
}

#[starknet::contract]
mod ModuleInstallFinish {
    use influence::common::building_modules::lifecycle;
    use influence::components::ModuleInstallation;
    use influence::types::{Entity, EntityTrait, Context};
    #[storage]
    struct Storage {}
    #[derive(Copy, Drop, starknet::Event)]
    struct BuildingModuleInstalled {
        building: Entity,
        installation: ModuleInstallation,
        caller_crew: Entity,
        caller: starknet::ContractAddress
    }
    #[event]
    #[derive(Copy, Drop, starknet::Event)]
    enum Event {
        BuildingModuleInstalled: BuildingModuleInstalled
    }
    #[external(v0)]
    fn inventory_version(self: @ContractState) -> u64 {
        2
    }
    #[external(v0)]
    fn run(
        ref self: ContractState,
        building: Entity,
        operation_id: u64,
        caller_crew: Entity,
        context: Context
    ) {
        let installation = lifecycle::finish(building, operation_id, caller_crew, context);
        self
            .emit(
                BuildingModuleInstalled {
                    building, installation, caller_crew, caller: context.caller
                }
            );
    }
}

#[starknet::contract]
mod ModuleInstallCancel {
    use influence::common::building_modules::lifecycle;
    use influence::types::{Entity, EntityTrait, Context};
    #[storage]
    struct Storage {}
    #[derive(Copy, Drop, starknet::Event)]
    struct ModuleInstallationCancelled {
        building: Entity,
        operation_id: u64,
        recovery: Entity,
        caller_crew: Entity,
        caller: starknet::ContractAddress
    }
    #[event]
    #[derive(Copy, Drop, starknet::Event)]
    enum Event {
        ModuleInstallationCancelled: ModuleInstallationCancelled,
        DeliverySent: influence::systems::deliveries::SendDelivery::DeliverySent
    }
    #[external(v0)]
    fn inventory_version(self: @ContractState) -> u64 {
        2
    }
    #[external(v0)]
    fn run(
        ref self: ContractState,
        building: Entity,
        operation_id: u64,
        destination: Entity,
        destination_slot: u64,
        caller_crew: Entity,
        context: Context
    ) {
        let recovery = lifecycle::cancel(
            building, operation_id, destination, destination_slot, caller_crew, context
        );
        if let Option::Some(event) = super::recovery_event(recovery, caller_crew, context) { self.emit(event); }
        self
            .emit(
                ModuleInstallationCancelled {
                    building, operation_id, recovery, caller_crew, caller: context.caller
                }
            );
    }
}

#[starknet::contract]
mod ModuleDismantle {
    use influence::common::building_modules::lifecycle;
    use influence::types::{Entity, EntityTrait, Context};
    #[storage]
    struct Storage {}
    #[derive(Copy, Drop, starknet::Event)]
    struct BuildingModuleDismantled {
        building: Entity,
        slot: u64,
        recovery: Entity,
        caller_crew: Entity,
        caller: starknet::ContractAddress
    }
    #[event]
    #[derive(Copy, Drop, starknet::Event)]
    enum Event {
        BuildingModuleDismantled: BuildingModuleDismantled,
        DeliverySent: influence::systems::deliveries::SendDelivery::DeliverySent
    }
    #[external(v0)]
    fn inventory_version(self: @ContractState) -> u64 {
        2
    }
    #[external(v0)]
    fn run(
        ref self: ContractState,
        building: Entity,
        slot: u64,
        destination: Entity,
        destination_slot: u64,
        caller_crew: Entity,
        context: Context
    ) {
        let recovery = lifecycle::dismantle(
            building, slot, destination, destination_slot, caller_crew, context
        );
        if let Option::Some(event) = super::recovery_event(recovery, caller_crew, context) { self.emit(event); }
        self
            .emit(
                BuildingModuleDismantled {
                    building, slot, recovery, caller_crew, caller: context.caller
                }
            );
    }
}

#[derive(Copy, Drop, Serde)]
struct ModuleSlot {
    module_type: u64,
    virtual: bool,
    materials: Span<influence::types::InventoryItem>
}

#[starknet::contract]
mod ReadBuildingModules {
    use influence::{components, common::building_modules};
    use influence::components::{BuildingModule, ModuleInstallation};
    use influence::types::{Entity, EntityTrait, Context};
    #[storage]
    struct Storage {}
    #[external(v0)]
    fn run(
        self: @ContractState, building: Entity, context: Context
    ) -> (bool, Span<super::ModuleSlot>, Option<ModuleInstallation>) {
        let enabled = building_modules::enabled();
        let mut modules = array![];
        let mut slot = 1;
        loop {
            if slot > building_modules::catalog::slots(building_modules::building_type(building)) {
                break;
            }
            let module = building_modules::module_at(building, slot);
            modules.append(super::ModuleSlot {
                module_type: module.module_type, virtual: module.virtual,
                materials: building_modules::materials(building, slot)
            });
            slot += 1;
        };
        (enabled, modules.span(), components::get::<ModuleInstallation>(building.path()))
    }
}
