# Cairo 2.22 / Sierra 1.10

Game contracts, the ECIP class, Groth16 verifier and transcript adapter now use Scarb 2.22.0. CI pins that compiler. Sepolia rejected the former Sierra 1.6/1.7 artifacts during declaration; changing RPC or transaction version does not recompile a class.

## Dependency

`vendor/cubit` pins Cairo package 1.5.0. It allows Cairo >=2.22.0 and <3.0.0, with CI pinned to 2.22.0. Its source compatibility changes live in the standalone Cubit repository, not a local vendor patch. The release preserves fixed-point representations and arithmetic behavior; its separate JavaScript package is unchanged. The Cubit revision is `f38e9089bec4ebeba3ba19c35f6aaa578d979b66`, prepared on `scarb-2-22` in the standalone checkout. Publish that revision to its origin before another checkout initializes this submodule.

## Build and validate

Put Scarb 2.22.0's `bin` directory on `PATH`. Both `scarb --version` and the proof builder must resolve it. `SCARB_BIN` optionally selects the same executable for the proof builder; `SCARB_2_16_BIN` is retired.

```sh
npm run build
npm run test-contracts
npm run build-prospecting-proof
node --test test/deployment/*.test.js test/manager/*.test.js
npm run export-prospecting
npm run export-inventory
npm run export-building-modules
npm run export-missions
```

`scarb test` selects the `unit` profile. The default compiler inlining keeps the combined test runner within its jump-offset range. Deployed artifacts remain under `target/dev` and use bounded inlining to keep the module lifecycle contracts below Starknet's bytecode limit. Do not deploy the `unit` test artifacts.

The exporters and declaration helper reject stale Sierra version headers before RPC submission. Allowed-libfunc validation remains enabled and treats disallowed functions as errors.

## Proof assets and coordinated release

Use the normal proof build, not `setup-prospecting-proof`. No circuit or proving-key rotation is required for this compiler migration. Preserve and compare the existing circuit, proving-key and verification-key hashes.

The proof builder compiles ECIP first and refreshes the generated verifier's embedded ECIP class hash before compiling the verifier. That library-call target must change along with ECIP's class hash; merely redeclaring the three old artifacts is insufficient. The exporter checks this binding.

Re-export all feature manifests from the same final build, then refresh the SDK's prospecting, inventory, building-module and mission bindings before publishing the next release candidate. Class hashes and deterministic proof-contract addresses change with the compiled artifacts; discard old deployment plans and generate a fresh proof plan. The matching client/server SDK must use those new manifests.

This migration does not declare, deploy, register or activate anything on Sepolia. Existing activation order and accounting cutover requirements still apply.

## Migration validation

- Cubit: 235 Cairo tests and 8 JavaScript tests passed.
- Game: all 809 Cairo tests passed. All 144 classes in the current build index use Sierra 1.10.0; the largest deployed bytecode is 78,214 felts (below 81,920).
- Deployment tooling: 51 tests passed, including rejection of stale classes before submission. A new offline proof deployment plan was generated.
- Isolated devnet 0.12.0: combined module/prospecting/multi-source interaction tests, inventory cutover/delivery/cancellation/accounting tests, and prospecting gameplay tests passed. Real proofs verified at 1, 5 and 10 samples with the rebuilt ECIP/verifier/adapter.
- Existing proving and verification key checksums are unchanged; the circuit regression test passed.
- SDK: all three feature manifests regenerated together; 423 tests passed. ESM/CommonJS builds, ten proof-statement smoke checks and mission binding checks passed. ABI schemas were unchanged by recompilation.
