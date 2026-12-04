use influence::components::ComponentTrait;

#[derive(Copy, Drop, Serde, starknet::Store)]
struct BuildingModules {
    version: u64,
    nonce: u64
}

impl BuildingModulesComponent of ComponentTrait<BuildingModules> {
    fn name() -> felt252 {
        'BuildingModules'
    }
    fn version() -> u64 {
        0
    }
    fn is_set(data: BuildingModules) -> bool {
        data.version != 0
    }
}
