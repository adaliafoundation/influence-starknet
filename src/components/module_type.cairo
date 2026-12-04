use influence::components::ComponentTrait;

#[derive(Copy, Drop, Serde, starknet::Store)]
struct ModuleType {
    host: u64,
    kind: u64,
    max: u64,
    process_type: u64,
}

impl ModuleTypeComponent of ComponentTrait<ModuleType> {
    fn name() -> felt252 {
        'ModuleType'
    }
    fn version() -> u64 {
        0
    }
    fn is_set(data: ModuleType) -> bool {
        data.process_type != 0
    }
}
