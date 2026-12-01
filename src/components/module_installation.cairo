use influence::components::ComponentTrait;

#[derive(Copy, Drop, Serde, starknet::Store)]
struct ModuleInstallation {
    operation_id: u64,
    slot: u64,
    module_type: u64,
    recipe_version: u64,
    finish_time: u64,
    arrival_time: u64,
    asteroid: u64,
    lot: u64
}

impl ModuleInstallationComponent of ComponentTrait<ModuleInstallation> {
    fn name() -> felt252 {
        'ModuleInstallation'
    }
    fn version() -> u64 {
        0
    }
    fn is_set(data: ModuleInstallation) -> bool {
        data.operation_id != 0
    }
}
