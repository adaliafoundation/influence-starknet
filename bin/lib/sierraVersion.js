export const SUPPORTED_SIERRA_VERSION = '1.10.0';

export function assertSupportedSierra(contract, name) {
  const header = contract?.sierra_program?.slice(0, 3);
  if (!header || header.length !== 3) throw new Error(`${name}: missing Sierra version header`);
  const version = header.map(value => BigInt(value).toString()).join('.');
  if (version !== SUPPORTED_SIERRA_VERSION) {
    throw new Error(`${name}: Sierra ${version} cannot be declared by this release. Rebuild with Scarb 2.22.0 for Sierra ${SUPPORTED_SIERRA_VERSION}, then regenerate the artifact manifests.`);
  }
}
