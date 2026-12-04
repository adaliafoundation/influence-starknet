use influence::components::{self, ModuleType, ProcessTypeTrait};
use influence::types::InventoryItem;

#[derive(Copy, Drop)]
struct Recipe {
    host: u64,
    kind: u64,
    max: u64,
    time: u64,
    inputs: Span<InventoryItem>,
}

fn module_type(id: u64) -> ModuleType {
    components::get::<ModuleType>(array![id.into()].span()).expect('module type not found')
}

fn recipe(id: u64) -> Recipe {
    let data = module_type(id);
    let process = ProcessTypeTrait::by_type(data.process_type);
    assert(
        process.processor_type == 0 && process.recipe_time == 0 && !process.batched,
        'invalid module process',
    );
    assert(process.outputs.is_empty(), 'module process has outputs');
    Recipe {
        host: data.host,
        kind: data.kind,
        max: data.max,
        time: process.setup_time,
        inputs: process.inputs,
    }
}

fn slots(t: u64) -> u64 {
    assert(t > 0 && t <= 10, 'unknown building type');
    if t == 7 {
        5
    } else if t == 8 || t == 9 {
        4
    } else {
        2
    }
}

fn restoration(t: u64) -> (u64, u64) {
    let kind = if t >= 2 && t <= 6 {
        2
    } else {
        1
    };
    let count = if t == 7 {
        4
    } else if t == 8 || t == 9 {
        3
    } else {
        1
    };
    (t * 100 + kind, count)
}
