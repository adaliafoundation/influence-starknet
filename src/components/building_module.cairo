use influence::components::ComponentTrait;

#[derive(Copy, Drop, Serde, starknet::Store)]
struct BuildingModule {
    module_type: u64,
    recipe_version: u64,
    virtual: bool
}

impl BuildingModuleComponent of ComponentTrait<BuildingModule> {
    fn name() -> felt252 {
        'BuildingModule'
    }
    fn version() -> u64 {
        0
    }
    fn is_set(data: BuildingModule) -> bool {
        data.module_type != 0
    }
}
