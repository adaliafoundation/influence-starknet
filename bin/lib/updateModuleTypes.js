import isEqual from 'lodash.isequal';
import { BuildingModule } from '@influenceth/sdk';

const updateModuleTypes = async (dispatcher, account) => {
  for (const [name, type] of Object.entries(BuildingModule.TYPES)) {
    const id = BigInt(BuildingModule.getTypeId(name));
    const data = [4n, BigInt(type.hostType), BigInt(BuildingModule.KINDS[type.kind]), BigInt(type.max), BigInt(type.processType)];
    let existing = [];
    try {
      existing = await dispatcher.compileAndCall('run_system', { name: 'ReadComponent', calldata: ['ModuleType', 1n, id] });
    } catch (error) {
      // A new configuration entry has no component to read yet.
      if (!error.message.includes('module type not found')) throw error;
    }
    if (isEqual(existing, data)) {
      console.log(`ModuleType #${id} already up to date: ${name}`);
      continue;
    }
    const result = await dispatcher.compileAndInvoke('run_system', {
      name: 'WriteComponent', calldata: ['ModuleType', 1n, id, ...data]
    });
    await account.waitForTransaction(result.transaction_hash);
    console.log(`Updated ModuleType #${id}: ${name}`);
  }
};

export default updateModuleTypes;
