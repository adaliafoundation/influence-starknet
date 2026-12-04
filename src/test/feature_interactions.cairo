use cubit::f64::{FixedTrait};
use influence::{components, config};
use influence::common::{building_modules, extraction, inventory, logistics, mining_rate};
use influence::common::crew::CrewDetailsTrait;
use influence::components::{BuildingModules, BuildingModule, Claim, Deposit, Inventory, InventoryTrait,
    InventoryType, ProductType, LogisticsApproval, Celestial, CelestialTrait};
use influence::components::modifier_type::types as modifiers;
use influence::types::{EntityTrait, InventoryItemTrait};
use influence::test::{mocks, prospecting};

// Exercise the actual extraction start/finish systems with reduced storage,
// module ratios and both new and grandfathered mining identities.
fn mining_case(mode: u64, efficiency_modules: u64) {
    let f = prospecting::setup();
    config::set('INVENTORY_V2_ENABLED', 1);
    config::set('BUILDING_MODULES_ENABLED', 1);
    influence::test::module_config::seed();
    if mode == 0 || mode == 1 { config::set('PROSPECTING_ENABLED', 0); }
    let deposit = prospecting::legacy_claim(f, 1);
    if mode == 1 || mode == 2 {
        components::set::<Claim>(deposit.path(), Claim { rules_version: 1, rate_bps: 15000, reference_abundance_ppm: 600000, campaign_id: 17 });
    }
    components::set::<BuildingModules>(f.extractor.path(), BuildingModules { version: 1, nonce: 0 });
    let mut slot = 1;
    loop {
        if slot > efficiency_modules { break; }
        components::set::<BuildingModule>(array![f.extractor.into(), slot.into()].span(), BuildingModule {
            module_type: 202, virtual: false
        });
        slot += 1;
    };
    components::set::<ProductType>(array![1].span(), ProductType { mass: 1, volume: 1 });
    components::set::<InventoryType>(array![10].span(), InventoryType { mass: 100, volume: 100, modifiable: false, products: array![].span() });
    let path = array![f.warehouse.into(), 2].span();
    let mut stock = InventoryTrait::new(10);
    inventory::add_unchecked(ref stock, array![InventoryItemTrait::new(1, 100)].span());
    components::set::<Inventory>(path, stock);
    let info = starknet::get_tx_info().unbox();
    components::set::<LogisticsApproval>(array!['Active'].span(), LogisticsApproval {
        transaction_hash: info.transaction_hash, account: info.account_contract_address,
        max_delay: 1000000000, delay: 0, active: true
    });
    let now = starknet::get_block_timestamp();
    let mut details = CrewDetailsTrait::new(f.crew);
    let celestial = components::get::<Celestial>(f.asteroid.path()).unwrap();
    let combined = details.bonus(modifiers::EXTRACTION_TIME, now) * celestial.bonus_by_resource(1);
    let effective = building_modules::production_bonus(f.extractor, combined);
    let result = extraction::start(deposit, 1, mode == 4, 100, f.extractor, 1, f.warehouse, 2, f.crew, mocks::context('PLAYER'));
    assert(logistics::read(path).incoming_mass == 100, 'output not committed');
    assert(logistics::read(path).incoming_operations == 1, 'wrong commitment count');
    let handling = logistics::dimension_work(100, 200, 100, logistics::COEFFICIENT);
    if mode != 0 {
        let duration = mining_rate::extraction_time(100, result.reference_abundance_ppm, result.rate_bps, effective, 24);
        assert(result.finish_time == now + duration + handling, 'wrong mining/handling timing');
    } else {
        assert(result.rate_bps == 0 && result.reference_abundance_ppm == 0, 'legacy depletion path replaced');
        assert(result.finish_time > now + handling, 'legacy mining skipped');
    }
    if mode == 1 || mode == 2 {
        let metadata = components::get::<Claim>(deposit.path()).unwrap();
        assert(metadata.rate_bps == 15000 && metadata.reference_abundance_ppm == 600000 && metadata.campaign_id == 17, 'claim provenance changed');
        assert(result.rate_bps == 15000, 'claim fallback used');
    } else if mode == 3 { assert(result.rate_bps == 12000, 'grandfathered claim repriced'); }
    else if mode == 4 { assert(result.rate_bps == 2500, 'baseline mining repriced'); }
    let remaining = components::get::<Deposit>(deposit.path()).unwrap().remaining_yield;
    assert(remaining == if mode == 4 { 2000000 } else { 1999900 }, 'wrong claim debit');
    starknet::testing::set_block_timestamp(result.finish_time);
    let mut finish = influence::systems::production::extract_resource_finish::ExtractResourceFinish::contract_state_for_testing();
    influence::systems::production::extract_resource_finish::ExtractResourceFinish::run(ref finish, f.extractor, 1, f.crew, mocks::context('PLAYER'));
    assert(components::get::<Inventory>(path).unwrap().mass == 200, 'overfilled mining not received');
    assert(logistics::read(path).incoming_operations == 0 && logistics::read(path).incoming_mass == 0, 'mining commitment leaked');
}

#[test]
#[available_gas(150000000)]
fn interactions_claim_mining_uses_modules_with_prospecting_flag_off() { mining_case(1, 0); }
#[test]
#[available_gas(150000000)]
fn interactions_claim_mining_restored_rate_and_overfilled_storage() { mining_case(2, 1); }
#[test]
#[available_gas(150000000)]
fn interactions_claim_mining_second_efficiency_and_overfilled_storage() { mining_case(2, 2); }
#[test]
#[available_gas(150000000)]
fn interactions_legacy_claim_uses_new_rate_with_modules() { mining_case(3, 0); }
#[test]
#[available_gas(150000000)]
fn interactions_baseline_mining_with_modules_and_handling() { mining_case(4, 0); }
#[test]
#[available_gas(150000000)]
fn interactions_old_depletion_mining_with_modules_and_handling() { mining_case(0, 0); }

#[test]
#[available_gas(100000000)]
#[should_panic(expected: ('module finish exceeds limit',))]
fn interactions_module_installation_respects_inventory_time_bound() {
    let (crew, building, warehouse) = influence::test::building_modules::setup();
    let sources = influence::test::building_modules::supply(warehouse, 306);
    let path = array![warehouse.into(), 2].span();
    let mut state = logistics::read(path);
    state.handling_ready_at = logistics::MAX_FINISH;
    components::set::<influence::components::InventoryLogistics>(path, state);
    let mut approval = components::get::<LogisticsApproval>(array!['Active'].span()).unwrap();
    approval.max_delay = logistics::MAX_FINISH;
    components::set::<LogisticsApproval>(array!['Active'].span(), approval);
    building_modules::lifecycle::start(building, 2, 306, sources, crew, mocks::context('PLAYER'));
}
