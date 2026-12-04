import fs from 'node:fs';
import path from 'node:path';
import { createHash } from 'node:crypto';
import { hash } from 'starknet';
import configuration from '../influence.config.js';
import { assertSupportedSierra } from './lib/sierraVersion.js';

const directory = 'target/building-modules';
fs.mkdirSync(directory, { recursive: true });
const moduleIds = JSON.parse(fs.readFileSync('bin/lib/buildingModuleIds.json', 'utf8'));
// Habitat bonuses and storage handling are shared by many systems. Export the
// complete gameplay release instead of suggesting that four new classes suffice.
const names = Object.entries(configuration.devnet)
  .filter(([, entry]) => entry.isSystem || entry.isClass)
  .map(([name]) => name);
const contracts = {};
for (const name of names) {
  const artifact = `target/dev/contract_${name}.contract_class.json`;
  const bytes = fs.readFileSync(artifact);
  const contract = JSON.parse(bytes);
  assertSupportedSierra(contract, name);
  const abi = path.join(directory, `${name}.json`);
  fs.writeFileSync(abi, `${JSON.stringify(contract.abi, null, 2)}\n`);
  contracts[name] = {
    artifact, abi, artifactSha256: createHash('sha256').update(bytes).digest('hex'),
    classHash: hash.computeContractClassHash(contract)
  };
}
const manifest = {
  version: 2, deployment: 'undeployed', activationReady: false,
  enabledConstant: 'BUILDING_MODULES_ENABLED', requiresInventoryVersion: 2,
  configuration: { moduleType: 'ModuleType', recipeType: 'ProcessType', materialsInventoryType: 20, materialsSlotOffset: 16 },
  layoutVersion: 1, maxSourcesCandidate: 8, maxInputsPerSource: 12,
  moduleIds, contracts
};
fs.writeFileSync(path.join(directory, 'manifest.json'), `${JSON.stringify(manifest, null, 2)}\n`);
fs.copyFileSync('docs/building-modules.md', path.join(directory, 'README.md'));
console.log(`Exported ${names.length} gameplay classes for building-module integration (activation disabled)`);
