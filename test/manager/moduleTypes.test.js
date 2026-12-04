import assert from 'node:assert/strict';
import { test } from 'node:test';
import { BuildingModule } from '@influenceth/sdk';
import updateModuleTypes from '../../bin/lib/updateModuleTypes.js';

test('publishes missing module types and retains matching configuration on rerun', async () => {
  const rows = new Map();
  let writes = 0;
  const dispatcher = {
    async compileAndCall(method, { name, calldata }) {
      assert.equal(name, 'ReadComponent');
      const existing = rows.get(calldata[2]);
      if (!existing) throw new Error('module type not found');
      return existing;
    },
    async compileAndInvoke(method, { name, calldata }) {
      assert.equal(name, 'WriteComponent');
      assert.equal(calldata[0], 'ModuleType');
      assert.equal(calldata[3], 4n);
      assert.ok(calldata[7] > 10000n, 'module references its configurable process');
      rows.set(calldata[2], calldata.slice(3));
      writes += 1;
      return { transaction_hash: `0x${writes.toString(16)}` };
    }
  };
  const confirmed = [];
  const account = { async waitForTransaction(hash) { confirmed.push(hash); } };
  await updateModuleTypes(dispatcher, account);
  assert.equal(writes, Object.keys(BuildingModule.TYPES).length);
  assert.equal(confirmed.length, writes);
  await updateModuleTypes(dispatcher, account);
  assert.equal(writes, rows.size);
});

test('module configuration stops on RPC errors rather than treating them as missing types', async () => {
  const dispatcher = {
    async compileAndCall() { throw new Error('RPC unavailable'); },
    async compileAndInvoke() { assert.fail('must not write after a failed read'); }
  };
  await assert.rejects(updateModuleTypes(dispatcher, {}), /RPC unavailable/);
});
