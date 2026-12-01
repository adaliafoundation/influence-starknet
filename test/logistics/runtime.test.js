import assert from 'node:assert/strict';
import { test } from 'node:test';
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { hash, shortString } from 'starknet';
import { startDevnet, call } from '../missions/devnet.js';

const sdkRoot = process.env.INVENTORY_SDK_ROOT;
const Logistics = sdkRoot
  ? (await import(pathToFileURL(path.resolve(sdkRoot, 'src/lib/logistics.js')))).default
  : (await import('@influenceth/sdk')).Logistics;
if (!Logistics) throw new Error('Install the inventory SDK or set INVENTORY_SDK_ROOT to its checkout');
const felt = shortString.encodeShortString;
const pack = (label, id) => BigInt(label) + (BigInt(id) << 16n);
const fixtures = 'temp/prospecting/runtime/target/dev';
const gas = receipt => ({ l2Gas: receipt.execution_resources?.l2_gas ?? receipt.execution_resources?.computation_resources?.steps,
  feeFri: receipt.actual_fee?.amount });

function invocationContextTime(trace, classHash) {
  const pending = [trace.execute_invocation];
  while (pending.length) {
    const invocation = pending.pop();
    if (BigInt(invocation.class_hash) === BigInt(classHash) &&
        BigInt(invocation.entry_point_selector) === BigInt(hash.getSelectorFromName('run'))) {
      return BigInt(invocation.calldata.at(-3)); // Context: caller, now, payment_to, payment_amount.
    }
    pending.push(...invocation.calls);
  }
  throw new Error('Submitted system invocation is missing from its trace');
}

test('inventory v2 real delivery, cancellation, legacy settlement and production accounting', { timeout: 900000 }, async t => {
  const { accounts: [admin, player], provider, invoke, declare, deploy, reverted, rpc } = await startDevnet(t, 5057);
  const dispatcher = await deploy('Dispatcher', [admin.address]);
  const system = (name, args = []) => call(dispatcher, 'run_system', [felt(name), args.length, ...args]);
  const names = ['WriteComponent','ReadComponent','Abundance','BeginLogistics','EndLogistics','PreviewLogistics',
    'ReadInventoryConfiguration','ReadLogisticsAccounting','PackageDelivery','AcceptDelivery','SendDelivery','ReceiveDelivery','CancelDelivery','BaselineExtractResourceStart','ExtractResourceFinish','ResupplyFood','ConfigureInventory'];
  for (const name of names) await invoke(admin, call(dispatcher, 'register_system', [felt(name), await declare(name)]));
  await invoke(admin, call(dispatcher, 'register_system', [felt('ProspectingRuntimeSeed'), await declare('ProspectingRuntimeSeed', fixtures)]));
  await invoke(admin, system('ProspectingRuntimeSeed', [player.address, admin.address]));
  const read = async (name, scope) => {
    const framed = await provider.callContract(system('ReadComponent',[felt(name),scope.length,...scope]));
    assert.equal(Number(framed[0]), framed.length-1);
    assert.equal(Number(framed[1]), framed.length-2);
    return framed.slice(2);
  };
  const write = (name, scope, data) => invoke(admin, system('WriteComponent',[felt(name),scope.length,...scope,data.length,...data]));
  console.log('Registered real contracts and seeded local world');
  const source = [pack(5,3),2];
  const target = [pack(5,5),2];
  for (const name of ['Building','Control','Location']) await write(name,[pack(5,5)],await read(name,[pack(5,3)]));
  await write('InventoryType',[777],[2000,2000,0,0]);
  await write('ProductType',[1],[1,1]);
  await write('Inventory',source,[777,1,1400,1400,0,0,1,1,1400,0]);
  await write('Inventory',target,[777,1,0,0,0,0,0,0]);
  const send = () => system('SendDelivery',[5,3,2,1,1,100,5,5,2,1,1]);
  const receive = id => system('ReceiveDelivery',[9,id,1,1]);
  const cancel = id => system('CancelDelivery',[9,id,1,1]);
  const approved = (calls, maxDelay = 1000000000n) => Logistics.getCalls({dispatcher,calls,maxDelay});
  const sourceMass = async () => BigInt((await read('Inventory',source))[2]);
  const targetMass = async () => BigInt((await read('Inventory',target))[2]);

  const baselineSend = await invoke(player,send()); // Pre-cutover delivery keeps its existing timing/accounting.
  const baselineReceipt = await invoke(player, receive(1));
  assert.equal(await sourceMass()+await targetMass(),1400n);
  // Another legacy delivery stays unresolved across activation.
  await invoke(player,system('PackageDelivery',[5,3,2,1,1,100,5,5,2,0,1,1]));
  await invoke(player, send());
  const rulesSource=fs.readFileSync('src/common/logistics.cairo','utf8');
  const ordered=[...rulesSource.match(/fn required_systems\(\)[\s\S]*?array!\[([\s\S]*?)\]\.span\(\)/)[1].matchAll(/'([^']+)'/g)].map(match=>match[1]);
  const updates=[];
  const classHashes=new Map();
  for (const name of ordered) {
    const classHash=await declare(name);
    classHashes.set(name,classHash);
    updates.push(felt(name),classHash);
  }
  await invoke(admin,call(dispatcher,'register_constant',[felt('PROSPECTING_ENABLED'),1]));
  const beginHash=(await provider.callContract(call(dispatcher,'system',[felt('BeginLogistics')])))[0];
  const bad=[...updates];bad[1]=classHashes.get('EndLogistics');bad[bad.length-1]='0';
  await reverted(admin,system('ConfigureInventory',[3,ordered.length,...bad]));
  assert.equal(BigInt((await provider.callContract(call(dispatcher,'system',[felt('BeginLogistics')])))[0]),BigInt(beginHash),'partial registry update survived revert');
  assert.equal(BigInt((await provider.callContract(call(dispatcher,'constant',[felt('INVENTORY_V2_ENABLED')])))[0]),0n);
  await invoke(admin,system('ConfigureInventory',[3,ordered.length,...updates]));
  console.log('PASS atomic activation and rollback with every required real class');
  const configValues=(await provider.callContract(system('ReadInventoryConfiguration'))).slice(1);
  assert.equal(Logistics.getDeliveryAccountingVersion({deliveryId:3,cutoverDeliveryId:configValues[1],enabled:true}),1);
  assert.equal(Logistics.getDeliveryAccountingVersion({deliveryId:4,cutoverDeliveryId:configValues[1],enabled:true}),2);
  await invoke(player,receive(3));
  await invoke(player,system('AcceptDelivery',[9,2,1,1]));
  await invoke(player,receive(2));
  assert.equal(await sourceMass()+await targetMass(),1400n);
  assert.equal(BigInt((await read('Inventory',target))[4]),0n,'legacy reservations released');
  console.log('PASS sent legacy delivery and old package accepted after cutoff');
  await write('InventoryType',[777],[1000,1000,0,0]);

  const savedSource=await read('Inventory',source);
  for (const vector of [{mass:900,volume:900,incoming:true},{mass:1150,volume:100,incoming:true},
    {mass:100,volume:1400,incoming:true},{mass:1500,volume:1500,incoming:false}]) {
    await write('Inventory',source,[777,1,vector.mass,vector.volume,0,0,1,1,vector.mass,0]);
    const response=(await provider.callContract(system('PreviewLogistics',[5,3,2,1,1,100,Number(vector.incoming),1,1]))).slice(1);
    const expected=Logistics.getQuote({inventory:vector,capacity:{mass:1000,volume:1000},contents:{mass:100,volume:100},
      direction:vector.incoming?'incoming':'outgoing',now:0});
    assert.equal(BigInt(response[0]),expected.work,'differential quote vector');
  }
  await write('Inventory',source,savedSource);
  const before = await sourceMass();
  await reverted(player,approved([send()],0));
  assert.equal(await sourceMass(),before,'failed quote changed inventory');
  const committed = await invoke(player,approved([send()]));
  const pending = await read('InventoryLogistics',target);
  assert.equal(BigInt(pending[0]),100n);
  const delivery = await read('Delivery',[pack(9,4)]);
  const trace = await rpc('starknet_traceTransaction', { transaction_hash: committed.transaction_hash });
  const committedAt = invocationContextTime(trace, classHashes.get('SendDelivery'));
  const quote = Logistics.getQuote({inventory:{mass:before,volume:before},capacity:{mass:1000,volume:1000},
    contents:{mass:100,volume:100},direction:'outgoing',now:committedAt});
  assert.equal(BigInt(delivery[7])-committedAt,quote.delay,'Cairo/SDK quote differs');
  await reverted(player,receive(4));
  await invoke(player,approved([cancel(4)]));
  const returning = await read('Delivery',[pack(9,4)]);
  assert.equal(BigInt(returning[0]),5n);
  assert(BigInt(returning[7])>=BigInt(delivery[7]));
  assert.equal(BigInt((await read('InventoryLogistics',target))[0]),0n,'destination incoming leaked');
  assert.equal(BigInt((await read('InventoryLogistics',source))[0]),100n);
  await rpc('devnet_setTime',{time:Number(returning[7])+1,generate_block:true});
  await invoke(player,receive(4));
  await reverted(player,receive(4));
  assert.equal(await sourceMass()+await targetMass(),1400n,'return conservation');
  assert.equal(BigInt((await read('InventoryLogistics',source))[0]),0n,'return incoming leaked');

  console.log('PASS signed quote, SDK parity and exactly-once return settlement');

  // Production retains automatic transport and settles its committed output once.
  await invoke(admin,call(dispatcher,'register_constant',[felt('PROSPECTING_ENABLED'),1]));
  const extract = slot => system('BaselineExtractResourceStart',[1,100,5,4,slot,5,3,2,1,1]);
  const accounting=async slot => Logistics.decodeAccounting(await provider.callContract(system('ReadLogisticsAccounting',[felt('Extractor'),2,pack(5,4),slot])));
  assert.equal(await accounting(1),1,'legacy idle slot must have no accounting bit');
  await invoke(player,approved([extract(1)]));
  assert.equal(await accounting(1),2,'new job must use the existing packed accounting bit');
  await invoke(player,approved([extract(2)]));
  const firstJob=await read('Extractor',[pack(5,4),1]);
  const secondJob=await read('Extractor',[pack(5,4),2]);
  assert.equal(BigInt((await read('InventoryLogistics',source))[0]),200n);
  const end=Math.max(Number(firstJob.at(-1)),Number(secondJob.at(-1)));
  await rpc('devnet_setTime',{time:end+1,generate_block:true});
  await invoke(player,system('ExtractResourceFinish',[5,4,1,1,1]));
  await invoke(player,system('ExtractResourceFinish',[5,4,2,1,1]));
  assert.equal(BigInt((await read('InventoryLogistics',source))[0]),0n);
  assert.equal(await sourceMass()+await targetMass(),1600n,'production output duplicated or lost');
  await reverted(player,system('ExtractResourceFinish',[5,4,1,1,1]));
  // Food becomes available at storage arrival, while the crew returns afterwards.
  await write('ProductType',[129],[1,1]);
  await write('Inventory',source,[777,1,1301,1301,0,0,2,1,1300,129,1,0]);
  await write('Location',[pack(5,3)],[4,250000+2*2**32]);
  await invoke(admin,call(dispatcher,'register_constant',[felt('INSTANT_TRANSPORT_DISTANCE'),0]));
  const oldCrew=await read('Crew',[pack(1,1)]);
  const oldLastFed=BigInt(oldCrew[2+Number(oldCrew[1])]);
  await invoke(player,approved([system('ResupplyFood',[5,3,2,1,1,1])]));
  const food=await read('PendingFood',[pack(1,1)]);
  const crewAfter=await read('Crew',[pack(1,1)]);
  const rosterEnd=2+Number(crewAfter[1]);
  const effective=BigInt(food[0]);
  assert.equal(BigInt(food[1]),oldLastFed);
  assert(BigInt(crewAfter[rosterEnd+1])>effective,'crew must remain busy for return travel');
  assert.equal(Logistics.getEffectiveLastFed({lastFed:crewAfter[rosterEnd],pendingFood:{effectiveAt:food[0],previousLastFed:food[1]},now:effective-1n}),oldLastFed);
  await rpc('devnet_setTime',{time:Number(crewAfter[rosterEnd+1])+1,generate_block:true});
  await write('Location',[pack(5,3)],await read('Location',[pack(5,5)]));
  console.log('PASS delayed food benefit and crew return timing');

  // A matched healthy cycle uses the same quantity/product and no congestion.
  await write('Inventory',source,[777,1,500,500,0,0,1,1,500,0]);
  const healthySend=await invoke(player,approved([send()],0));
  const healthyReceive=await invoke(player,receive(5));
  const result={legacyHealthyCommitment:gas(baselineSend),legacyHealthyDeliveryReceipt:gas(baselineReceipt),congestedDeliveryCommitment:gas(committed),
    healthyV2Commitment:gas(healthySend),healthyV2Receipt:gas(healthyReceive)};
  fs.mkdirSync('temp/inventory',{recursive:true});
  fs.writeFileSync('temp/inventory/runtime-gas.json',JSON.stringify(result,null,2)+'\n');
  console.log('PASS actual SDK quote, signed limit, legacy/new settlement, cancellation, automatic production and conservation');
});
