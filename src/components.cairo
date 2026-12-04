use array::{ArrayTrait, SpanTrait};
use option::OptionTrait;
use serde::Serde;
use starknet::{emit_event_syscall, ClassHash, Felt252TryIntoClassHash, SyscallResultTrait, Store, StorageBaseAddress,
    storage_base_address_const};
use traits::{Into, TryInto};

use influence::types::array::{ArrayHashTrait, SpanHashTrait};
use influence::types::entity::{Entity, EntityIntoFelt252, EntityTrait};

mod agreements;
mod policies;

mod account;
mod asteroid_sale;
mod building;
mod building_modules;
mod building_module;
mod module_installation;
mod module_type;
mod building_type;
mod celestial;
mod claim;
mod prospecting_campaign;
mod prospecting_core;
mod prospecting_origin;
mod extractor_slots;
mod control;
mod crew;
mod crewmate;
mod delivery;
mod deposit;
mod dock;
mod dock_type;
mod dry_dock;
mod dry_dock_type;
mod exchange;
mod exchange_type;
mod extractor;
mod inventory;
mod inventory_logistics;
mod pending_food;
mod logistics_product;
mod logistics_approval;
mod inventory_type;
mod location;
mod modifier_type;
mod name;
mod orbit;
mod order;
mod private_sale;
mod process_type;
mod processor;
mod product_type;
mod ship;
mod ship_type;
mod ship_variant_type;
mod station;
mod station_type;
mod starter_pack;
mod unique;
mod mission;

use agreements::contract::{ContractAgreement, ContractAgreementTrait};
use agreements::prepaid::{PrepaidAgreement, PrepaidAgreementTrait};
use agreements::prepaid_auction::{
    PrepaidAgreementAuction, PrepaidAgreementAuctionTrait, PrepaidAgreementAuctionSettings,
    PrepaidAgreementAuctionSettingsTrait
};
use agreements::whitelist::{WhitelistAgreement, WhitelistAgreementTrait};

// Types and configs
use module_type::ModuleType;
use building_type::{BuildingType, BuildingTypeTrait};
use dock_type::{DockType, DockTypeTrait};
use dry_dock_type::{DryDockType, DryDockTypeTrait};
use exchange_type::{ExchangeType, ExchangeTypeTrait};
use inventory_type::{InventoryType, InventoryTypeTrait};
use modifier_type::{ModifierType, ModifierTypeTrait};
use process_type::{ProcessType, ProcessTypeTrait};
use product_type::{ProductType, ProductTypeTrait};
use ship_type::{ShipType, ShipTypeTrait};
use ship_variant_type::{ShipVariantType, ShipVariantTypeTrait};
use station_type::{StationType, StationTypeTrait};

use policies::contract::{ContractPolicy, ContractPolicyTrait};
use policies::prepaid::{PrepaidPolicy, PrepaidPolicyTrait};
use policies::prepaid_merkle::{PrepaidMerklePolicy, PrepaidMerklePolicyTrait};
use policies::public::{PublicPolicy, PublicPolicyTrait};

use account::{Account, AccountTrait};
use asteroid_sale::AsteroidSale;
use building::{Building, BuildingTrait};
use building_modules::BuildingModules;
use building_module::BuildingModule;
use module_installation::ModuleInstallation;
use celestial::{Celestial, CelestialTrait};
use claim::Claim;
use prospecting_campaign::ProspectingCampaign;
use prospecting_core::ProspectingCore;
use prospecting_origin::ProspectingOrigin;
use extractor_slots::ExtractorSlots;
use control::{Control, ControlTrait};
use crew::{Crew, CrewTrait};
use crewmate::{Crewmate, CrewmateTrait};
use delivery::Delivery;
use deposit::{Deposit, DepositTrait};
use dock::{Dock, DockTrait};
use dry_dock::{DryDock, DryDockTrait};
use exchange::{Exchange, ExchangeTrait};
use extractor::{Extractor, ExtractorTrait};
use inventory::{Inventory, InventoryTrait};
use inventory_logistics::InventoryLogistics;
use pending_food::PendingFood;
use logistics_product::LogisticsProduct;
use logistics_approval::LogisticsApproval;
use location::{Location, LocationTrait};
use name::{Name, NameTrait};
use orbit::{Orbit, OrbitTrait};
use order::Order;
use private_sale::{PrivateSale, PrivateSaleTrait};
use processor::{Processor, ProcessorTrait};
use ship::{Ship, ShipTrait};
use station::{Station, StationTrait};
use starter_pack::{
    products as starter_pack_products, BuildingAllowance, StarterPack, StarterPackBuildingFunding, StarterPackLotLease,
    StarterPackTrait
};
use unique::{Unique, UniqueTrait};
use mission::Mission;

const STORAGE_STRATEGY: u32 = 0; // rollup
const EVENT_NAME: felt252 = 0x297be67eb977068ccd2304c6440368d4a6114929aeb860c98b6a7e91f96e2ef; // ComponentUpdated

trait ComponentTrait<T> {
    fn name() -> felt252;
    fn is_set(data: T) -> bool;
    fn version() -> u64;
}

fn get<
    T,
    impl TComponent: ComponentTrait<T>,
    impl TStorage: Store<T>,
    impl TSerde: Serde<T>,
    impl TDrop: Copy<T>,
    impl TDrop: Drop<T>,
    impl TSerde: Serde<T>
>(
    path: Span<felt252>
) -> Option<T> {
    let base = resolve(ComponentTrait::<T>::name(), path);
    let data = Store::<T>::read(STORAGE_STRATEGY, base).unwrap_syscall();

    if ComponentTrait::<T>::is_set(data) {
        return Option::Some(data);
    } else {
        return Option::None(());
    }
}

fn set<
    T,
    impl TComponent: ComponentTrait<T>,
    impl TStorage: Store<T>,
    impl TDrop: Copy<T>,
    impl TDrop: Drop<T>,
    impl TSerde: Serde<T>
>(
    path: Span<felt252>, data: T
) {
    let component_name = ComponentTrait::<T>::name();
    let version = ComponentTrait::<T>::version();
    let base = resolve(component_name, path);
    Store::<T>::write(STORAGE_STRATEGY, base, data).unwrap_syscall();

    // Emit event
    let mut event_keys: Array<felt252> = array![EVENT_NAME, component_name];

    if version != 0 {
        event_keys.append(version.into());
    }

    let mut values = Default::default();
    serde::Serde::<Array<felt252>>::serialize(path.snapshot, ref values);
    serde::Serde::<T>::serialize(@data, ref values);
    emit_event_syscall(event_keys.span(), values.span()).unwrap_syscall();
}

fn resolve(name: felt252, path: Span<felt252>) -> StorageBaseAddress {
    let to_hash: Array<felt252> = array!['component', name, path.hash()];
    return starknet::storage_base_address_from_felt252(to_hash.hash());
}

// Order, Processor and Extractor leave bit 124 unused in their existing first
// storage word. Keep the accounting discriminator there without changing Serde
// fields, event layouts, field offsets or the number of persisted storage slots.
const INVENTORY_ACCOUNTING_BIT: u128 = 0x10000000000000000000000000000000;

fn inventory_accounting_bit(address_domain: u32, base: StorageBaseAddress, offset: u8) -> u128 {
    let word = Store::<felt252>::read_at_offset(address_domain, base, offset).unwrap_syscall();
    let (low, _) = influence::common::packed::split_felt252(word);
    ((low / INVENTORY_ACCOUNTING_BIT) % 2) * INVENTORY_ACCOUNTING_BIT
}

fn inventory_accounting_v2(name: felt252, path: Span<felt252>) -> bool {
    inventory_accounting_bit(STORAGE_STRATEGY, resolve(name, path), 0) != 0
}

fn mark_inventory_accounting_v2(name: felt252, path: Span<felt252>) {
    let base = resolve(name, path);
    if inventory_accounting_bit(STORAGE_STRATEGY, base, 0) == 0 {
        let word = Store::<felt252>::read(STORAGE_STRATEGY, base).unwrap_syscall();
        Store::<felt252>::write(STORAGE_STRATEGY, base, word + INVENTORY_ACCOUNTING_BIT.into()).unwrap_syscall();
        let event = InventoryAccountingMarked { component: name, path };
        let mut keys = array![selector!("InventoryAccountingMarked")];
        let mut data = array![];
        starknet::Event::append_keys_and_data(@event, ref keys, ref data);
        emit_event_syscall(keys.span(), data.span()).unwrap_syscall();
    }
}

#[derive(Copy, Drop, starknet::Event)]
struct InventoryAccountingMarked {
    component: felt252,
    path: Span<felt252>
}
