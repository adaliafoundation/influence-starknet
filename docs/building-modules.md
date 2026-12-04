# Building modules: contract integration

Implemented on `prospecting`, with activation disabled by default. This is a contract implementation and integration bundle, not a deployment approval. Module types are configurable `ModuleType` components referencing `ProcessType` recipes. The SDK supplies the calibrated defaults; no historical recipe catalog is maintained.

## State and lifecycle

- `BuildingModules[building]`: layout version and monotonically increasing installation nonce. A persisted empty layout is distinct from an uninitialized legacy building.
- `BuildingModule[building, expansionSlot]`: numeric module type and virtual/paid provenance.
- `ModuleInstallation[building]`: operation ID, expansion slot, module type, finish time, last inbound arrival, and origin asteroid/lot. Only one installation may be pending per building.

Operational and under-construction buildings without a layout receive implicit restoration modules. First mutation materializes those grants. New construction writes an empty layout before changing the building status. Ownership changes do not reset the layout; dismantling all modules never regrants them. Virtual modules occupy normal slots and recover nothing. Starter-funded construction does not create paid module credit.

`ModuleInstallStart(building, slot, module_type, sources, caller_crew)` consumes the exact recipe atomically. `ModuleInstallFinish(building, operation_id, caller_crew)` installs after the recorded finish time. The current controller may finish or cancel an installation after a transfer. Installation reads the current configured recipe and stores the exact paid materials in a locked `Inventory` at `[building, 16 + expansionSlot]`. These reserved slots (17–21) are separate from construction and operational storage. Inventory type 20 (`MODULE_MATERIALS`) is nonmodifiable. The inventory remains unavailable during installation and after completion; it cannot supply production or receive ordinary transfers. Cancellation and dismantling read those stored contents, apply recovery loss and clear the inventory. Recipe edits do not change paid recovery. Free restoration modules have no paid material inventory.

`ModuleInstallCancel(building, operation_id, destination, destination_slot, caller_crew)` clears the pending installation immediately and creates a normal sent Delivery for recovered goods. Its departure is the later of cancellation and the last inbound arrival. Cancellation never refunds crew time. `ModuleDismantle(building, slot, destination, destination_slot, caller_crew)` removes an installed module immediately, with normal crew travel and recovery handling. Virtual removal accepts a zero destination because no delivery is created.

Both paid cancellation and dismantling recover each ingredient using the existing deconstruction arithmetic: Q32 loss fraction `0.25 / actingCrewDeconstructionBonus`, then ceil the loss per ingredient. The recovery destination is a single inventory. Inventory V2 permits overfill while preserving product restrictions and packing bounds.

Paid recovery emits the standard `DeliverySent` event as well as its module lifecycle event, so existing delivery indexing and settlement flows discover it. Virtual removal emits no delivery event. Recovery settles through existing `ReceiveDelivery`. It uses recorded contents, destination and finish time, without consulting the originating building. Origin transfer or demolition cannot strand the return. Incoming commitments prevent destination removal until settlement.

## Capabilities and restrictions

Each building retains its built-in equipment. Expansion slots are one-based; additional equipment uses `expansionSlot + 1`, preserving holes rather than renumbering equipment. Production buildings and storage have two slots; spaceports five; marketplaces and habitats four.

The common resolver implements the finalized baseline rates, building-wide efficiency, independent extra lines, changeover, storage compartments, civic capacities, traffic control and communal facilities. It is used by production, ship integration, both mining paths, inventory handling/preview, docking, stationing and market configuration. Existing recorded job times remain unchanged.

Production installation/removal requires all jobs to be settled, including jobs whose finish time has passed. Pending installation blocks new production. Storage and civic additions remain available during use; their effects begin only on completion.

Storage removal requires no outstanding incoming/escrow/order/handling obligations and enough remaining mass and volume capacity, using the acting crew's bonuses. The last cross-storage compartment must be empty. Warehouse and tank modules use separate inventory slots and retain their original product masks. Civic removal checks population, dock occupancy/handling, or allowed-product count; owners must resolve these constraints first.

Whole-building demolition requires all modules removed and no pending installation, then retains existing building recovery rules. New construction uses the current configured `ProcessType` inputs and times; it no longer overrides them with compiled recipes. Planned sites must have surplus goods withdrawn before construction starts; shared construction-site product ceilings are not reduced underneath existing deliveries.

## Shared source-array ABI

`ProcessProductsStart` and `AssembleShipStart` replace scalar `origin`/`origin_slot` with `sources`. There is one entry point per action; single-source calls use an array of length one.

```
SourceAllocation {
  inventory: Entity,
  slot: u64,
  items: Span<InventoryItem>
}
```

Validation rejects duplicate inventory/slot keys, duplicate products within an allocation, unexpected goods, zero allocations and mismatched totals. It checks every source's permissions, location and inventory state. All debits and output commitments are atomic. Destination reads occur after input debits, including when a destination is also a source.

Input readiness is the maximum of crew arrival and each source's handling-plus-travel arrival. The transaction's logistics approval still budgets the sum of handling delays. Existing process-duration cap coverage is retained. Versioned `MaterialProcessingStartedV2` and `ShipAssemblyStartedV2` events contain all sources. Starter mission parsing uses the same new ABI.

The implemented bounds are eight source inventories and twelve products per source (225 felts for the complete worst-case source array). Cairo and signed Dispatcher transactions exercise both bounds together, including overfilled sources. Target-network resource limits remain a release gate; local devnet execution is not a production fee estimate.

## Reading and exporting

`ReadBuildingModules` returns the enabled flag, effective slots (including implicit virtual grants and each slot’s stored material contents), and optional pending installation. The SDK attaches those materials to installed and pending records for recovery quotes. Array index zero corresponds to expansion slot one. When disabled, the slots are a preview rather than active capabilities. Generic component readers expose persisted state; `TypeComponent` includes all three new component types.

Numeric IDs are listed in `bin/lib/buildingModuleIds.json`. They follow `buildingType * 100 + kind`, with capacity=1, efficiency=2, line=3, assembly line=4, dry dock=5, changeover=6, traffic control=7 and communal facilities=8.

```
npm run test-building-modules
scarb cairo-test
scarb build
npm run export-building-modules
```

The exporter writes ABIs, class hashes, artifact checksums and module IDs to `target/building-modules/manifest.json`. It includes all configured gameplay systems and mission classes because shared capacity and crew-bonus code affects more than the new entry points.

## Cross-feature validation (2026-11-27)

| Interaction | Verified behavior | Coverage |
| --- | --- | --- |
| Prospecting × extractor modules | Claim metadata and grandfathered/baseline rates survive module scaling; all mining paths settle overfilled output correctly | `src/test/feature_interactions.cairo` |
| Prospecting × extra equipment | Equipment holes remain invalid; every active expansion lane blocks sampling until settled; rejected sampling spends no drill | Combined runtime suite |
| Cutover × running extraction | Lazy virtual grants restore the legacy layout without repricing an existing job or leaking its legacy reservation | Combined runtime suite |
| Multi-source × Inventory V2 | Later-source permission and approval failures revert all earlier debits/queues; source/output aliases preserve debits; readiness uses maximum arrival while approval sums handling | Cairo and combined runtime suites |
| Capacity × output commitments | Storage can expand during use; pending capacity has no effect; finishing installation does not alter recorded jobs; removal checks obligations and remaining capacity | Cairo and combined runtime suites |
| Cancellation × delivery | Return departs after all inbound arrivals; single recovery destination may overfill; origin transfer/status changes do not block settlement; replay is rejected | Cairo and combined runtime suites |
| Modules × ship assembly | Stable expansion dock numbering, two-source assembly, output settlement and ship docking work together | Production interaction test |
| Long handling queues × installation | Finish timestamps cannot exceed the delivery/inventory packing limit | Interaction boundary test |
| SDK × deployment bundles | Source-array calls match compiled ABIs; tuple/Span decoding preserves virtual and pending state; shared hashes agree across all three feature bundles | SDK binding tests |
| Indexer × lifecycle | Exact u64 operation identities, installed/pending components, completion/cancellation resolution, V2 source arrays and ordinary recovery deliveries | Server integration tests |

Validation results:

- Full Cairo suite: **809 passed, zero failed**. This includes eight focused interaction tests and 24 module lifecycle/catalog tests. The final recovery-event addition was subsequently rebuilt and verified by the combined runtime suite.
- Server: **1,195 passed**, including module state/lifecycle, multi-source event decoding and existing prospecting/inventory indexing regressions.
- SDK: **423 passed**, build passed. Focused lint passes; the repository-wide SDK lint still reports unrelated existing violations.
- Signed local-devnet combined suite passed, including maximum eight-source/twelve-product transactions. The existing Inventory V2 runtime suite also passed.
- Real Groth16 verifier bridge checks passed for 1, 5 and 10 samples. The full prospecting campaign runtime test is **not green**: local devnet 0.7.2 returns `missing block hash` from the on-chain randomness read. Waiting an additional block did not fix it. No production randomness workaround was introduced. Claim/mining interactions are covered by Cairo tests; full commit/sample/finalize runtime validation remains required on a compatible environment.

Measured local transaction L2 gas (fixture setup excluded):

| Transaction | L2 gas |
| --- | ---: |
| Production, eight sources × twelve products | 58,174,400 |
| Same maximum with overfilled sources | 66,288,640 |
| Two-source production | 18,355,520 |
| Multi-source module installation | 14,877,120 |
| Prospecting sample | 14,718,720 |

The runtime writes current receipts to `temp/building-modules/runtime-gas.json`. These numbers describe this local runtime and fixture, not network prices or a universal upper bound.

Reproduce against a current SDK checkout:

```sh
scarb cairo-test
scarb build
npm run export-building-modules
MODULE_SDK_ROOT=/path/to/sdk npm run test-building-modules-runtime
INVENTORY_SDK_ROOT=/path/to/sdk npm run test-inventory-runtime
```

The runtime uses current gameplay artifacts from `target/dev`; only its administrative fixture seed comes from the prospecting fixture build. Build those fixtures first if absent.

## Remaining release integration

1. SDK transaction bindings and server component/event integration are implemented. Client module management, multi-source selection/quotes and module-aware capabilities still need integration. A single-source UI action must submit a one-element `sources` array.
2. Publish the coordinated SDK and use its shared class manifest for registration. All 132 gameplay/mission classes are exported with activation disabled. The module flag does not switch old deployed implementations; active starter mission campaigns also need their existing mission upgrade mechanism so parsers accept source arrays.
3. Re-run the complete prospecting campaign on a runtime supporting its block-hash randomness path; verify target-network execution limits for maximum source counts and deployment account batching.
4. Rehearse coordinated cutover with the client/indexer, existing jobs, planned sites, constructing buildings and paid/virtual modules. After paid modules exist, disabling the flag is not a safe general rollback: it changes capacities and equipment availability. Use a corrective upgrade instead.
5. Enable `BUILDING_MODULES_ENABLED=1` only after coordinated registration and integration checks, with Inventory V2 already active. No deployment or activation was performed.


## Configurable recipes and paid inventories (2026-12-03)

The module artifact bundle is version 2. `BuildingModule` and `ModuleInstallation` no longer contain `recipe_version`; the updated reader ABI includes material contents. This coordinated replacement is intended before building-module activation, while no paid module installations exist. Do not apply it to an active deployment without an explicit state migration.

`updateConfigs --type modules` publishes all 22 `ModuleType` definitions (host, kind, copy limit, process type). `updateConfigs --type processes` publishes their installation recipes and the ten reduced building construction recipes. Module recipe process IDs are 10000 plus the numeric module ID; they have processor type zero and no outputs, so they cannot be run as ordinary manufacturing jobs. `updateConfigs --type inventories` publishes the locked material inventory type. Construction-site inventory masks retain their existing product ceilings so previously supplied goods and deliveries remain valid.

Changes required across repositories:

1. **influence-starknet:** rebuild and re-export the coordinated artifacts, deploy changed implementations, then publish module, process and inventory configuration while gameplay remains paused. Do not repeat deployment of unchanged NFT/token contracts. SWAY stays excluded from bulk updates.
2. **SDK:** import the new compiled bindings, publish `2.9.0-rc.7` with the configurable defaults and inventory-backed recovery helpers.
3. **influence-server:** install the new SDK, deploy the module schema/decoder updates. Existing generic inventory indexing handles locked material inventories; no new collection is needed.
4. **influence-client:** install the new SDK, deploy reader/recovery-preview and training-ledger updates. Recovery destination filtering uses the stored recovered products rather than today's recipe.

After publishing the SDK, install it in all three consumers:

```sh
npm install @influenceth/sdk@2.9.0-rc.7
```

Run the following configuration updates from influence-starknet after registering the new systems:

```sh
for config_type in modules processes inventories; do
  npm run manager -- updateConfigs --network sepolia --account "$DEPLOY_ACCOUNT" --type "$config_type" || break
done
npm run manager -- combineAbis --network sepolia
```

Review every configuration log before proceeding. Deploy matching server/client code before activation. Existing campaign-pointer upgrades, `ConfigureProspecting`, the atomic `ConfigureInventory` cutover, and finally `BUILDING_MODULES_ENABLED` are still separate steps. No deployment or activation was performed as part of this source change.
