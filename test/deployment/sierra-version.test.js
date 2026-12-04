import assert from 'node:assert/strict';
import test from 'node:test';
import { assertSupportedSierra } from '../../bin/lib/sierraVersion.js';
import { declareClass } from '../../bin/lib/declareClass.js';

test('accepts Sierra 1.10 artifact headers', () => {
  assert.doesNotThrow(() => assertSupportedSierra({ sierra_program: ['0x1', '0xa', '0x0'] }, 'Verifier'));
});

test('rejects old or missing headers with an actionable rebuild error', () => {
  for (const minor of [6, 7]) {
    assert.throws(() => assertSupportedSierra({ sierra_program: [1, minor, 0] }, 'Verifier'), /Rebuild with Scarb 2\.22\.0/);
  }
  assert.throws(() => assertSupportedSierra({}, 'Verifier'), /missing Sierra version header/);
});

test('rejects stale artifacts before any account or declaration call', async () => {
  let networkCalls = 0;
  await assert.rejects(declareClass({
    contracts: {
      sierra: () => ({ sierra_program: [1, 7, 0] }),
      declare: () => { networkCalls += 1; }
    },
    contractName: 'Groth16Verifier',
    classHash: '0x1',
    account: { getClass: () => { networkCalls += 1; } }
  }), /Sierra 1\.7\.0/);
  assert.equal(networkCalls, 0);
});
