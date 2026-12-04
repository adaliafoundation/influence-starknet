import assert from 'node:assert/strict';
import { test } from 'node:test';
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { shortString, hash } from 'starknet';
import { startDevnet, call } from '../missions/devnet.js';

if (!process.env.MODULE_SDK_ROOT) throw new Error('Set MODULE_SDK_ROOT to the integrated SDK checkout');
const sdk = name => import(pathToFileURL(path.resolve(process.env.MODULE_SDK_ROOT, `src/lib/${name}.js`)));
const [{ default: System }, { default: BuildingModule }, { default: Logistics }, { default: SourceAllocation }] =
  await Promise.all(['system', 'buildingModule', 'logistics', 'sourceAllocation'].map(sdk));
const felt = shortString.encodeShortString;
const pack = (label, id) => BigInt(label) + (BigInt(id) << 16n);
const entity = (label, id) => ({ label, id });
const crew = entity(1, 1);
const Q = 2n ** 32n;
const fixtures = 'temp/prospecting/runtime/target/dev';
const gas = receipt => ({ l2Gas: receipt.execution_resources?.l2_gas, feeFri: receipt.actual_fee?.amount });

// Real Dispatcher calls exercise transaction rollback, not just helper panics.
test('prospecting, modules, multi-source production and inventory accounting interact atomically', { timeout: 1200000 }, async t => {
  const { accounts: [admin, player], provider, invoke, declare, deploy, reverted, rpc } = await startDevnet(t, 5058);
  const dispatcher = await deploy('Dispatcher', [admin.address]);
  const system = (name, args = []) => call(dispatcher, 'run_system', [felt(name), args.length, ...args]);
  const sdkCall = (name, input) => System.getRunSystemCall(name, input, dispatcher);
  const approved = (calls, maxDelay = 1000000000n) => Logistics.getCalls({ dispatcher, calls, maxDelay });
  const names = ['WriteComponent', 'ReadComponent', 'Abundance', 'BeginLogistics', 'EndLogistics', 'PreviewLogistics',
    'ReadBuildingModules', 'ModuleInstallStart', 'ModuleInstallFinish', 'ModuleInstallCancel', 'ModuleDismantle',
    'BaselineExtractResourceStart', 'ExtractResourceStart', 'ExtractResourceFinish', 'ProcessProductsStart', 'ProcessProductsFinish',
    'ReceiveDelivery', 'ProspectingSample'];
  for (const name of names) await invoke(admin, call(dispatcher, 'register_system', [felt(name), await declare(name)]));
  await invoke(admin, call(dispatcher, 'register_system', [felt('ProspectingRuntimeSeed'), await declare('ProspectingRuntimeSeed', fixtures)]));
  await invoke(admin, system('ProspectingRuntimeSeed', [player.address, admin.address]));
  const read = async (name, scope) => (await provider.callContract(system('ReadComponent', [felt(name), scope.length, ...scope]))).slice(2).map(BigInt);
  const write = (name, scope, data) => invoke(admin, system('WriteComponent', [felt(name), scope.length, ...scope, data.length, ...data]));
  const constant = (name, value) => invoke(admin, call(dispatcher, 'register_constant', [felt(name), value]));
  const moduleState = async (id, type) => BuildingModule.decodeState(await provider.callContract(
    BuildingModule.getReadCall({ dispatcher, building: entity(5, id) })), type);
  const at = async time => {
    const current = Number((await provider.getBlock('latest')).timestamp);
    return rpc('devnet_setTime', { time: Math.max(Number(time), current) + 1, generate_block: true });
  };
  const crewReady = async () => {
    const data = await read('Crew', [pack(1, 1)]);
    await at(data[3 + Number(data[1])]);
  };
  const stock = async (id, contents, inventoryType = 10) => {
    const entries = Object.entries(contents).map(([product, amount]) => [Number(product), amount]);
    const amount = entries.reduce((sum, [, value]) => sum + BigInt(value), 0n);
    await write('Inventory', [pack(5, id), 2], [inventoryType, 1, amount, amount, 0, 0, entries.length, ...entries.flat(), 0]);
  };
  const allocation = (id, contents) => ({ inventory: entity(5, id), slot: 2,
    items: Object.entries(contents).map(([product, amount]) => ({ product: Number(product), amount })) });
  const remove = (id, slot, destination = 7) => sdkCall('ModuleDismantle', {
    building: entity(5, id), slot, destination: entity(5, destination), destination_slot: 2, caller_crew: crew
  });
  const configurations = [system('WriteComponent', [felt('InventoryType'), 1, 20, 4, 1125899906842623n, 1125899906842623n, 0, 0])];
  for (const [type, recipe] of Object.entries(BuildingModule.TYPES)) {
    configurations.push(system('WriteComponent', [felt('ModuleType'), 1, BuildingModule.getTypeId(type), 4,
      recipe.hostType, BuildingModule.KINDS[recipe.kind], recipe.max, recipe.processType]));
    const inputs = Object.entries(recipe.inputs).flatMap(([product, amount]) => [Number(product), amount]);
    const data = [recipe.installationTime, 0, 0, 0, inputs.length / 2, ...inputs, 0];
    configurations.push(system('WriteComponent', [felt('ProcessType'), 1, recipe.processType, data.length, ...data]));
  }
  await invoke(admin, configurations);
  for (const id of [5, 8, 12, 13]) await write('ModifierType', [id], [1, 0, 0, 0, 0, 0, 0]);
  for (const id of [1, 2, 3, 175]) await write('ProductType', [id], [1, 1]);
  await write('InventoryType', [10], [1000, 1000, 0, 0]);
  await write('InventoryType', [777], [1000000000, 1000000000, 0, 0]);
  for (const id of [5, 6, 7]) {
    for (const name of ['Building', 'Location', 'Control']) await write(name, [pack(5, id)], await read(name, [pack(5, 3)]));
  }
  await write('Building', [pack(5, 6)], [3, 3, 0, 0]);
  await write('Processor', [pack(5, 6), 1], [1, 0, 0, 0, 0, 0, Q, 0, 0, 0, 0, 0]);
  await write('ProcessType', [600], [24, 24000, 0, 1, 2, 1, 10, 2, 10, 1, 3, 10]);
  await stock(3, { 1: 100 });
  await stock(5, { 2: 100 });
  await stock(7, {}, 777);
  await constant('PROSPECTING_ENABLED', 1);
  const extract = slot => system('BaselineExtractResourceStart', [1, 100, 5, 4, slot, 5, 3, 2, 1, 1]);
  await invoke(player, extract(1));
  const legacyJob = await read('Extractor', [pack(5, 4), 1]);
  await constant('INVENTORY_V2_ENABLED', 1);
  await constant('INVENTORY_V2_DELIVERY_CUTOVER', 0);
  await constant('BUILDING_MODULES_ENABLED', 1);
  assert.equal((await moduleState(4, 2)).layout.modules[0].virtual, true);
  await reverted(player, approved([remove(4, 1)]));
  assert.deepEqual(await read('Extractor', [pack(5, 4), 1]), legacyJob, 'cutover changed running extraction');
  await at(legacyJob.at(-1));
  await invoke(player, system('ExtractResourceFinish', [5, 4, 1, 1, 1]));
  assert.equal((await read('Inventory', [pack(5, 3), 2]))[4], 0n, 'legacy reservation leaked');
  console.log('PASS pre-cutover extraction settlement, virtual restoration and running-job lock');

  await invoke(player, approved([remove(3, 1)]));
  await write('BuildingModules', [pack(5, 5)], [1, 0]);
  await stock(3, { 1: 800 });
  await stock(5, { 2: 800 });
  const process = (sources = [allocation(3, { 1: 10 }), allocation(5, { 2: 10 })], slot = 1) => sdkCall('ProcessProductsStart', {
    processor: entity(5, 6), processor_slot: slot, process: 600, target_output: 3, recipes: 1,
    sources, destination: entity(5, 3), destination_slot: 2, caller_crew: crew
  });
  const snapshots = async () => Promise.all([
    read('Inventory', [pack(5, 3), 2]), read('InventoryLogistics', [pack(5, 3), 2]),
    read('Inventory', [pack(5, 5), 2]), read('InventoryLogistics', [pack(5, 5), 2]), read('Processor', [pack(5, 6), 1])
  ]);
  await crewReady();
  await write('Control', [pack(5, 5)], [1, 2]);
  const before = await snapshots();
  await reverted(player, approved([process()]));
  assert.deepEqual(await snapshots(), before, 'later source permission failure left a debit or queue');
  await write('Control', [pack(5, 5)], [1, 1]);
  const beforeBudget = await snapshots();
  await reverted(player, approved([process()], 0));
  assert.deepEqual(await snapshots(), beforeBudget, 'handling budget failure left partial state');
  const processReceipt = await invoke(player, approved([process()]));
  const job = await read('Processor', [pack(5, 6), 1]);
  const held = await read('Inventory', [pack(5, 3), 2]);
  assert.equal(held[2], 790n, 'source/output alias overwrote the input debit');
  assert.equal((await read('InventoryLogistics', [pack(5, 3), 2]))[0], 10n);
  const event = processReceipt.events.find(e => BigInt(e.keys[0]) === BigInt(hash.getSelectorFromName('MaterialProcessingStartedV2')));
  assert.ok(event, 'new source-array event missing');
  await reverted(player, approved([remove(3, 1)]));
  console.log('PASS SDK source-array transaction, late-source rollback, budget rollback and source/output alias');

  // Add capacity while the warehouse has a process output commitment.
  const capacity = BuildingModule.getType('WAREHOUSE_CAPACITY').inputs;
  for (const id of Object.keys(capacity)) await write('ProductType', [id], [1, 1]);
  await stock(7, capacity, 777);
  await crewReady();
  await invoke(player, approved([sdkCall('ModuleInstallStart', {
    building: entity(5, 3), slot: 1, module_type: BuildingModule.getTypeId('WAREHOUSE_CAPACITY'),
    sources: [allocation(7, capacity)], caller_crew: crew
  })]));
  const installing = await moduleState(3, 1);
  assert.equal(installing.layout.modules.length, 0, 'pending capacity activated early');
  await at(installing.pending.finishTime);
  await invoke(player, sdkCall('ModuleInstallFinish', { building: entity(5, 3), operation_id: installing.pending.operationId, caller_crew: crew }));
  assert.deepEqual(await read('Processor', [pack(5, 6), 1]), job, 'capacity change repriced committed job');
  const blocked = await moduleState(3, 1);
  await reverted(player, approved([remove(3, 1)]));
  assert.deepEqual(await moduleState(3, 1), blocked, 'failed capacity removal changed layout');
  await at(job.at(-1));
  await invoke(player, system('ProcessProductsFinish', [5, 6, 1, 1, 1]));
  await reverted(player, system('ProcessProductsFinish', [5, 6, 1, 1, 1]));
  assert.equal((await read('InventoryLogistics', [pack(5, 3), 2]))[5], 0n);
  assert.equal((await read('Inventory', [pack(5, 3), 2]))[2], 800n);
  console.log('PASS capacity addition during incoming production, immutable job time, constrained removal and exactly-once output');

  // Supply a module from two inventories and cancel while its inputs are arriving.
  const changeover = BuildingModule.getType('REFINERY_CHANGEOVER').inputs;
  const entries = Object.entries(changeover);
  const left = Object.fromEntries(entries.slice(0, 4));
  const right = Object.fromEntries(entries.slice(4));
  for (const id of Object.keys(changeover)) await write('ProductType', [id], [1, 1]);
  await stock(5, left, 777);
  await stock(7, right, 777);
  await crewReady();
  const now = BigInt((await provider.getBlock('latest')).timestamp);
  await write('InventoryLogistics', [pack(5, 5), 2], [0, 0, 0, 0, now + 5000n, 0, 0]);
  const installReceipt = await invoke(player, approved([sdkCall('ModuleInstallStart', {
    building: entity(5, 6), slot: 2, module_type: BuildingModule.getTypeId('REFINERY_CHANGEOVER'),
    sources: [allocation(5, left), allocation(7, right)], caller_crew: crew
  })]));
  const pending = (await moduleState(6, 3)).pending;
  await reverted(player, approved([process()]));
  await write('InventoryType', [777], [32000, 32000, 0, 0]);
  await stock(7, { 1: 30000 }, 777);
  const cancelledReceipt = await invoke(player, approved([sdkCall('ModuleInstallCancel', { building: entity(5, 6), operation_id: pending.operationId,
    destination: entity(5, 7), destination_slot: 2, caller_crew: crew })]));
  assert.ok(cancelledReceipt.events.some(e => BigInt(e.keys[0]) === BigInt(hash.getSelectorFromName('DeliverySent'))), 'recovery absent from delivery indexer');
  assert.equal((await moduleState(6, 3)).pending, null);
  const delivery = await read('Delivery', [pack(9, 1)]);
  assert(delivery[7] >= pending.arrivalTime, 'cancellation departed before all arrivals');
  await reverted(player, approved([sdkCall('ModuleInstallCancel', { building: entity(5, 6), operation_id: pending.operationId,
    destination: entity(5, 7), destination_slot: 2, caller_crew: crew })]));
  await write('Building', [pack(5, 6)], [3, 1, 0, 0]);
  await write('Control', [pack(5, 6)], [1, 2]);
  await at(delivery[7]);
  await invoke(player, system('ReceiveDelivery', [9, 1, 1, 1]));
  await reverted(player, system('ReceiveDelivery', [9, 1, 1, 1]));
  assert.equal((await read('InventoryLogistics', [pack(5, 7), 2]))[5], 0n);
  assert((await read('Inventory', [pack(5, 7), 2]))[2] > 32000n, 'recovery overfill was rejected or lost');
  console.log('PASS multi-source module cancellation, production lock and independent return after origin changes');

  // A module-derived third extractor slot must block prospecting even with a hole at slot two.
  await write('BuildingModules', [pack(5, 4)], [1, 0]);
  await write('BuildingModule', [pack(5, 4), 2], [203, 1, 0]);
  await write('Extractor', [pack(5, 4), 3], await read('Extractor', [pack(5, 4), 1]));
  await stock(3, { 1: 100 });
  await crewReady();
  await invoke(player, approved([extract(3)]));
  const mining = await read('Extractor', [pack(5, 4), 3]);
  await reverted(player, approved([extract(2)]));
  const lot = 250000n + 2n ** 32n;
  await write('ProspectingCampaign', [1], [1, 1, player.address, 4, lot, 1, 123, 0, 10000, 0, 0, 0, 1, 0, 0, 0]);
  await write('ProspectingOrigin', [pack(4, lot)], [1]);
  await stock(7, { 175: 2 }, 777);
  const sample = () => system('ProspectingSample', [1, 4, lot, 0, 123, 0, 5, 7, 2, 1, 1]);
  const sampleBefore = await read('Inventory', [pack(5, 7), 2]);
  await at(mining.at(-1));
  await reverted(player, approved([sample()]));
  assert.deepEqual(await read('Inventory', [pack(5, 7), 2]), sampleBefore, 'blocked sampling consumed drill');
  await invoke(player, system('ExtractResourceFinish', [5, 4, 3, 1, 1]));
  await crewReady();
  const sampleReceipt = await invoke(player, approved([sample()]));
  assert.equal((await read('Inventory', [pack(5, 7), 2]))[2], 1n);
  console.log('PASS stable extractor slot membership and prospecting exclusion until extraction is settled');

  // Benchmark the supported upper bound through the signed SDK call and real runtime.
  await crewReady();
  await write('Building', [pack(5, 6)], [3, 3, 0, 0]);
  await write('Control', [pack(5, 6)], [1, 1]);
  const products = Array.from({ length: 12 }, (_, i) => i + 1);
  for (const product of products) await write('ProductType', [product], [1, 1]);
  await write('ProcessType', [601], [24, 24000, 0, 1, 12, ...products.flatMap(id => [id, 8]), 1, 3, 1]);
  const sources = [];
  for (let id = 10; id < 18; id++) {
    for (const name of ['Building', 'Location', 'Control']) await write(name, [pack(5, id)], await read(name, [pack(5, 3)]));
    await write('BuildingModules', [pack(5, id)], [1, 0]);
    const contents = Object.fromEntries(products.map(product => [product, 1]));
    await stock(id, contents);
    sources.push(allocation(id, contents));
  }
  assert.equal(1 + sources.flatMap(SourceAllocation.format).length, 225, 'source bound changed');
  const maximumReceipt = await invoke(player, approved([sdkCall('ProcessProductsStart', {
    processor: entity(5, 6), processor_slot: 1, process: 601, target_output: 3, recipes: 1,
    sources, destination: entity(5, 3), destination_slot: 2, caller_crew: crew
  })]));
  for (let id = 10; id < 18; id++) assert.equal((await read('Inventory', [pack(5, id), 2]))[2], 0n);
  const maximumJob = await read('Processor', [pack(5, 6), 1]);
  await at(maximumJob.at(-1));
  await invoke(player, system('ProcessProductsFinish', [5, 6, 1, 1, 1]));
  // The same maximum allocation with all eight sources over capacity exercises
  // the quadratic accounting path and the combined approval budget.
  await crewReady();
  await write('InventoryType', [888], [10, 10, 0, 0]);
  for (let id = 10; id < 18; id++) await stock(id, Object.fromEntries(products.map(product => [product, 1])), 888);
  const congestedMaximumReceipt = await invoke(player, approved([sdkCall('ProcessProductsStart', {
    processor: entity(5, 6), processor_slot: 1, process: 601, target_output: 3, recipes: 1,
    sources, destination: entity(5, 3), destination_slot: 2, caller_crew: crew
  })]));
  const congestedJob = await read('Processor', [pack(5, 6), 1]);
  await at(congestedJob.at(-1));
  await invoke(player, system('ProcessProductsFinish', [5, 6, 1, 1, 1]));
  console.log('PASS healthy and overfilled eight-source/twelve-product transactions and settlement');

  fs.mkdirSync('temp/building-modules', { recursive: true });
  fs.writeFileSync('temp/building-modules/runtime-gas.json', JSON.stringify({
    maximumSourceProcess: gas(maximumReceipt), congestedMaximumSourceProcess: gas(congestedMaximumReceipt), multiSourceProcess: gas(processReceipt), multiSourceModuleInstall: gas(installReceipt), prospectingSample: gas(sampleReceipt)
  }, null, 2) + '\n');
  assert.equal(SourceAllocation.MAX_SOURCES, 8);
});
