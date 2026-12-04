import fs from 'node:fs';
import path from 'node:path';
import { createHash } from 'node:crypto';
import { hash } from 'starknet';
import { assertSupportedSierra } from './lib/sierraVersion.js';

const output = path.resolve('target/prospecting');
fs.mkdirSync(output, { recursive: true });
const systems = ['ConfigureProspecting', 'ProspectingStart', 'ProspectingSample', 'ProspectingFinalize',
  'ProspectingAbandon', 'ReadProspectingCampaign', 'ReadProspectingSample', 'ReadProspectingRandomness',
  'ReadProspectingOrigin', 'PreviewProspectingSample', 'BaselineExtractResourceStart', 'ExtractResourceStart',
  'ExtractResourceFinish', 'SampleDepositStart', 'SampleDepositImprove', 'SampleDepositFinish',
  'Abundance', 'ConstructionFinish', 'ConstructionDeconstruct', 'TypeComponent', 'ReadComponent',
  'WriteComponent', 'MissionObserver', 'StarterMissionCampaign'];
const contracts = {};
const describeArtifact = (name, file) => {
  const artifact = JSON.parse(fs.readFileSync(file, 'utf8'));
  assertSupportedSierra(artifact, name);
  const abi = `${name}.abi.json`;
  fs.writeFileSync(path.join(output, abi), JSON.stringify(artifact.abi, null, 2) + '\n');
  return { abi, artifact: file, classHash: hash.computeContractClassHash(artifact),
    artifactSha256: createHash('sha256').update(fs.readFileSync(file)).digest('hex') };
};
const exportABI = (name, file) => { contracts[name] = describeArtifact(name, file); };
for (const name of systems) exportABI(name, `target/dev/contract_${name}.contract_class.json`);
exportABI('ProspectingVerifier', 'proofs/fieldwork/target/dev/prospecting_verifier_ProspectingVerifier.contract_class.json');
const verifier = describeArtifact('Groth16Verifier', 'proofs/fieldwork/groth16/target/dev/groth16_Groth16VerifierBN254.contract_class.json');
const ecip = describeArtifact('UniversalECIP', 'proofs/fieldwork/ecip/target/dev/universal_ecip_UniversalECIP.contract_class.json');
const verifierSource = fs.readFileSync('proofs/fieldwork/groth16/src/groth16_verifier.cairo', 'utf8');
const linkedEcip = verifierSource.match(/const ECIP_OPS_CLASS_HASH: felt252\s*=\s*(0x[0-9a-fA-F]+);/);
if (!linkedEcip || BigInt(linkedEcip[1]) !== BigInt(ecip.classHash)) {
  throw new Error('Verifier ECIP class hash is stale; rerun build-prospecting-proof before exporting');
}
fs.writeFileSync(path.join(output, 'manifest.json'), JSON.stringify({
  version: 2, deployment: 'undeployed', rules: 'fieldwork-r7-volume150-v1',
  gameCompiler: '2.22.0', verifierCompiler: '2.22.0',
  activation: 'ConfigureProspecting', activationConstant: 'PROSPECTING_ENABLED',
  verifierRegistry: 'ProspectingVerifier', trustedSetup: 'deferred; no production keys selected',
  sampleLimit: 10, replacementSeconds: 86400, quantityMultiplierBps: 15000,
  samplingQualityBps: 10000, baselineThresholdPpm: 50000, baselineRateBps: 2500,
  legacyRateBps: 12000, missionMinimumQuantityKg: 1000000, contracts,
  proof: {
    ...JSON.parse(fs.readFileSync('proofs/fieldwork/target/proof/manifest.json', 'utf8')),
    verifier,
    ecip
  }
}, null, 2) + '\n');
fs.copyFileSync('docs/prospecting-contracts.md', path.join(output, 'README.md'));
console.log(`Wrote gameplay ABI and class-hash manifest to ${output}`);
