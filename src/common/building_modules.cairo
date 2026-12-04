mod catalog;
mod lifecycle;

use cubit::f64::{Fixed, FixedTrait, ONE};
use influence::{components, config};
use influence::components::{
    Building, BuildingTrait, BuildingModules, BuildingModule, ModuleInstallation, Processor,
    ProcessorTrait, Extractor, ExtractorTrait, DryDock, DryDockTrait, Inventory, InventoryTrait,
    InventoryType, InventoryTypeTrait, Dock, Exchange, Station
};
use influence::types::{Entity, EntityTrait};
use influence::common::logistics;

fn enabled() -> bool {
    let active = config::get('BUILDING_MODULES_ENABLED') == 1;
    if active {
        assert(logistics::enabled(), 'modules require inventory v2');
    }
    active
}

fn building_type(building: Entity) -> u64 {
    components::get::<Building>(building.path()).expect('building not found').building_type
}

fn empty_module() -> BuildingModule {
    BuildingModule { module_type: 0, virtual: false }
}

fn module_at(building: Entity, slot: u64) -> BuildingModule {
    if let Option::Some(layout) = components::get::<BuildingModules>(building.path()) {
        assert(layout.version == 1, 'unknown module layout');
        return components::get::<BuildingModule>(array![building.into(), slot.into()].span())
            .unwrap_or(empty_module());
    }
    let data = components::get::<Building>(building.path()).expect('building not found');
    let (module_type, count) = catalog::restoration(data.building_type);
    if (data.status == 2 || data.status == 3) && slot > 0 && slot <= count {
        BuildingModule { module_type, virtual: true }
    } else {
        empty_module()
    }
}

fn initialize(building: Entity) -> BuildingModules {
    assert(enabled(), 'building modules disabled');
    if let Option::Some(layout) = components::get::<BuildingModules>(building.path()) {
        assert(layout.version == 1, 'unknown module layout');
        return layout;
    }
    let data = components::get::<Building>(building.path()).expect('building not found');
    data.assert_operational();
    let mut slot = 1;
    loop {
        if slot > catalog::slots(data.building_type) {
            break;
        }
        let module = module_at(building, slot);
        if module.module_type != 0 {
            components::set::<BuildingModule>(array![building.into(), slot.into()].span(), module);
        }
        slot += 1;
    };
    let layout = BuildingModules { version: 1, nonce: 0 };
    components::set::<BuildingModules>(building.path(), layout);
    layout
}

// Called only by a successful new-rule construction start, before status changes.
fn start_new_building(building: Entity) {
    if !enabled() {
        return;
    }
    assert_no_modules(building);
    let previous = components::get::<BuildingModules>(building.path())
        .unwrap_or(BuildingModules { version: 1, nonce: 0 });
    components::set::<BuildingModules>(building.path(), previous);
}

fn count(building: Entity, module_type: u64) -> u64 {
    let limit = catalog::slots(building_type(building));
    let mut slot = 1;
    let mut found = 0;
    loop {
        if slot > limit {
            break;
        }
        if module_at(building, slot).module_type == module_type {
            found += 1;
        }
        slot += 1;
    };
    found
}

fn assert_no_modules(building: Entity) {
    if !enabled() {
        return;
    }
    assert(
        components::get::<ModuleInstallation>(building.path()).is_none(), 'installation pending'
    );
    let mut slot = 1;
    loop {
        if slot > catalog::slots(building_type(building)) {
            break;
        }
        assert(module_at(building, slot).module_type == 0, 'remove modules first');
        slot += 1;
    };
}

fn assert_can_install(building: Entity, slot: u64, module_type: u64) {
    let host = building_type(building);
    assert(slot > 0 && slot <= catalog::slots(host), 'invalid module slot');
    assert(module_at(building, slot).module_type == 0, 'module slot occupied');
    let recipe = catalog::module_type(module_type);
    let storage = (host == 1 || host == 10) && (recipe.host == 1 || recipe.host == 10);
    assert(host == recipe.host || storage, 'incompatible module');
    assert(count(building, module_type) < recipe.max, 'module limit exceeded');
}

fn production_building(building: Entity) -> bool {
    let t = building_type(building);
    t >= 2 && t <= 6
}

fn assert_settled(building: Entity, now: u64) {
    let mut slot = 1;
    loop {
        if slot > catalog::slots(building_type(building)) + 1 {
            break;
        }
        let path = array![building.into(), slot.into()].span();
        if let Option::Some(p) = components::get::<Processor>(path) {
            p.assert_ready();
        }
        if let Option::Some(e) = components::get::<Extractor>(path) {
            e.assert_ready();
        }
        if let Option::Some(d) = components::get::<DryDock>(path) {
            d.assert_ready(now);
        }
        slot += 1;
    };
}

// kind is catalog LINE (3), ASSEMBLY_LINE (4), or DRY_DOCK (5).
fn active_slot(building: Entity, slot: u64, kind: u64) -> bool {
    if slot == 1 {
        return true;
    }
    if slot < 2 || slot > catalog::slots(building_type(building)) + 1 {
        return false;
    }
    let module = module_at(building, slot - 1);
    module.module_type != 0
        && catalog::module_type(module.module_type).kind == kind
}

fn assert_production_ready(building: Entity, slot: u64, kind: u64) {
    if !enabled() {
        return;
    }
    assert(
        components::get::<ModuleInstallation>(building.path()).is_none(), 'installation pending'
    );
    assert(active_slot(building, slot, kind), 'inactive equipment slot');
}

fn production_bonus(building: Entity, bonus: Fixed) -> Fixed {
    if !enabled() {
        return bonus;
    }
    let host = building_type(building);
    assert(host >= 2 && host <= 6, 'not a production building');
    let n = count(building, host * 100 + 2);
    let (numerator, denominator) = if n == 1 {
        (1_u128, 1_u128)
    } else if host <= 4 {
        if n == 0 {
            (2_u128, 3_u128)
        } else {
            (7_u128, 6_u128)
        }
    } else {
        if n == 0 {
            (1_u128, 2_u128)
        } else {
            (5_u128, 4_u128)
        }
    };
    FixedTrait::new((bonus.mag.into() * numerator / denominator).try_into().unwrap(), bonus.sign)
}

fn setup_divisor(building: Entity) -> u64 {
    if enabled() && count(building, building_type(building) * 100 + 6) > 0 {
        2
    } else {
        1
    }
}

fn inventory_slot(host: u64, donor: u64) -> u64 {
    if host == donor {
        2
    } else {
        3
    }
}

fn inventory_config(path: Span<felt252>, inventory_type: u64) -> InventoryType {
    let mut original = InventoryTypeTrait::by_type(inventory_type);
    if !enabled() || path.len() != 2 {
        return original;
    }
    let entity: Entity = (*path.at(0)).try_into().unwrap();
    if entity.label != config::entities::BUILDING {
        return original;
    }
    let host = building_type(entity);
    if host != 1 && host != 10 {
        return original;
    }
    let donor = if inventory_type == 10 {
        1
    } else if inventory_type == 19 {
        10
    } else {
        return original;
    };
    if *path.at(1) != inventory_slot(host, donor).into() {
        return original;
    }
    let increments = count(entity, donor * 100 + 1) + if donor == host {
        1
    } else {
        0
    };
    original.mass = original.mass / 2 * increments;
    original.volume = original.volume / 2 * increments;
    original
}

fn civic_capacity(building: Entity, original: u64) -> u64 {
    if !enabled() || building.label != config::entities::BUILDING {
        return original;
    }
    let host = building_type(building);
    if host < 7 || host > 9 {
        return original;
    }
    let base = if host == 7 {
        10
    } else if host == 8 {
        5
    } else {
        250
    };
    base * (1 + count(building, host * 100 + 1))
}

fn congestion_divisor(building: Entity) -> u64 {
    if enabled() && count(building, 707) > 0 {
        2
    } else {
        1
    }
}

fn crowding_threshold(building: Entity, cap: u64) -> u64 {
    if enabled() && building.label == config::entities::BUILDING && count(building, 908) > 0 {
        cap * 3 / 4
    } else {
        cap / 2
    }
}

fn activate_equipment(building: Entity, module: BuildingModule, slot: u64) {
    let recipe = catalog::module_type(module.module_type);
    let path = array![building.into(), (slot + 1).into()].span();
    if recipe.kind == 3 && recipe.host == 2 {
        components::set::<Extractor>(path, ExtractorTrait::new(1));
    } else if recipe.kind == 3 || recipe.kind == 4 {
        let processor_type = if recipe.host == 3 {
            1
        } else if recipe.host == 4 {
            3
        } else if recipe.host == 5 {
            2
        } else {
            4
        };
        components::set::<Processor>(path, ProcessorTrait::new(processor_type));
    } else if recipe.kind == 5 {
        components::set::<DryDock>(path, DryDockTrait::new(1));
    } else if recipe.host == 1 || recipe.host == 10 {
        let host = building_type(building);
        let path = array![building.into(), inventory_slot(host, recipe.host).into()].span();
        let current = components::get::<Inventory>(path);
        if current.is_none() || current.unwrap().status == 0 {
            let inventory_type = if recipe.host == 1 {
                10
            } else {
                19
            };
            components::set::<Inventory>(path, InventoryTrait::new(inventory_type));
        }
    }
}

// The module has been removed in this transaction; failures revert the layout change.
fn assert_removal_fits(
    building: Entity, module: BuildingModule, slot: u64, crew: Entity, now: u64
) {
    let recipe = catalog::module_type(module.module_type);
    if production_building(building) {
        assert_settled(building, now);
        let path = array![building.into(), (slot + 1).into()].span();
        if recipe.kind == 3 && recipe.host == 2 {
            let mut e = ExtractorTrait::new(1);
            e.extractor_type = 0;
            components::set::<Extractor>(path, e);
        } else if recipe.kind == 3 || recipe.kind == 4 {
            let mut p = ProcessorTrait::new(1);
            p.processor_type = 0;
            components::set::<Processor>(path, p);
        } else if recipe.kind == 5 {
            let mut d = DryDockTrait::new(1);
            d.dry_dock_type = 0;
            components::set::<DryDock>(path, d);
        }
    } else if recipe.host == 1 || recipe.host == 10 {
        let path = array![
            building.into(), inventory_slot(building_type(building), recipe.host).into()
        ]
            .span();
        let mut inventory = components::get::<Inventory>(path).expect('inventory missing');
        logistics::assert_unencumbered(path, now);
        assert(
            inventory.reserved_mass == 0 && inventory.reserved_volume == 0,
            'legacy inventory obligations'
        );
        let (mass, volume) = logistics::capacities(
            inventory_config(path, inventory.inventory_type), logistics::context(crew, now)
        );
        assert(inventory.mass <= mass && inventory.volume <= volume, 'remaining storage too small');
        if mass == 0 || volume == 0 {
            inventory.assert_empty();
            inventory.disable();
            components::set::<Inventory>(path, inventory);
        }
    } else if recipe.host == 7 {
        let dock = components::get::<Dock>(building.path()).expect('dock missing');
        assert(dock.docked_ships <= civic_capacity(building, 50), 'remaining dock too small');
        assert(dock.ready_at <= now, 'dock handling pending');
    } else if recipe.host == 8 {
        let exchange = components::get::<Exchange>(building.path()).expect('exchange missing');
        assert(
            exchange.allowed_products.len().into() <= civic_capacity(building, 20),
            'remaining exchange too small'
        );
    } else if recipe.host == 9 {
        let station = components::get::<Station>(building.path()).expect('station missing');
        assert(station.population <= civic_capacity(building, 1000), 'remaining habitat too small');
    }
}

// Reserved building inventory slots, separate from operational storage and construction sites.
const MATERIALS_SLOT_OFFSET: u64 = 16;

fn materials_slot(slot: u64) -> u64 {
    assert(slot > 0 && slot <= 5, 'invalid module slot');
    MATERIALS_SLOT_OFFSET + slot
}

fn materials(building: Entity, slot: u64) -> Span<influence::types::InventoryItem> {
    let path = array![building.into(), materials_slot(slot).into()].span();
    if let Option::Some(data) = components::get::<Inventory>(path) { data.contents } else { array![].span() }
}
