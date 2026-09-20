import { DataSource, DataSourceOptions } from 'typeorm';
import { addTransactionalDataSource, initializeTransactionalContext, StorageDriver } from 'typeorm-transactional';

export function configureTransactionalContext(): void {
  initializeTransactionalContext({ storageDriver: StorageDriver.ASYNC_LOCAL_STORAGE });
}

export function createTransactionalDataSource(options?: DataSourceOptions): Promise<DataSource> {
  if (!options) {
    return Promise.reject(new Error('TypeORM data source options are required'));
  }

  return Promise.resolve(addTransactionalDataSource(new DataSource(options)));
}
