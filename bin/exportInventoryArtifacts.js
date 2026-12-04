import fs from 'node:fs';
import path from 'node:path';
import { createHash } from 'node:crypto';
import { hash } from 'starknet';
import { assertSupportedSierra } from './lib/sierraVersion.js';

const root = process.cwd();
const source = fs.readFileSync(path.join(root, 'src/common/logistics.cairo'), 'utf8');
// Export the exact activation order; a separately maintained list could omit a path.
const declaration = source.match(/fn required_systems\(\)[\s\S]*?array!\[([\s\S]*?)\]\.span\(\)/);
if (!declaration) throw new Error('Cannot read the inventory activation system list');
const requiredSystems = [...declaration[1].matchAll(/'([^']+)'/g)].map(match => match[1]);
if (new Set(requiredSystems).size !== requiredSystems.length || !requiredSystems.length) {
  throw new Error('Inventory activation requires a nonempty unique system list');
}
const names = [...new Set(['ConfigureInventory', 'PreviewLogistics', ...requiredSystems])];
const directory = path.join(root, 'target/inventory');
fs.mkdirSync(directory, { recursive: true });
const contracts = {};
for (const name of names) {
  const artifact = `target/dev/contract_${name}.contract_class.json`;
  const bytes = fs.readFileSync(path.join(root, artifact));
  const contract = JSON.parse(bytes);
  assertSupportedSierra(contract, name);
  const abi = `target/inventory/${name}.json`;
  fs.writeFileSync(path.join(root, abi), `${JSON.stringify(contract.abi, null, 2)}\n`);
  contracts[name] = { artifact, abi, artifactSha256: createHash('sha256').update(bytes).digest('hex'),
    classHash: hash.computeContractClassHash(contract) };
}
const manifest = { version: 1, protocol: 2, rules: 'inventory-v2-quadratic240-v1',
  deployment: 'undeployed', coefficientSeconds: 864000, maxTotal: '1125899906842623',
  maxFinish: '68719476735', activation: 'ConfigureInventory', enabledConstant: 'INVENTORY_V2_ENABLED',
  deliveryCutoverConstant: 'INVENTORY_V2_DELIVERY_CUTOVER', requiredSystems, contracts };
fs.writeFileSync(path.join(directory, 'manifest.json'), `${JSON.stringify(manifest, null, 2)}\n`);
console.log(`Exported ${names.length} inventory classes and ${requiredSystems.length} atomic activation entries`);
