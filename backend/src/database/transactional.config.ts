import { DataSource, DataSourceOptions } from 'typeorm';
import {
  addTransactionalDataSource,
  deleteDataSourceByName,
  initializeTransactionalContext,
  StorageDriver
} from 'typeorm-transactional';

export function configureTransactionalContext(): void {
  initializeTransactionalContext({ storageDriver: StorageDriver.ASYNC_LOCAL_STORAGE });
}

export function createTransactionalDataSource(options?: DataSourceOptions): Promise<DataSource> {
  if (!options) {
    return Promise.reject(new Error('TypeORM data source options are required'));
  }

  // Nest gọi lại hàm này mỗi lần thử kết nối lại. Không gỡ bản đăng ký cũ thì từ lần thứ hai chỉ còn lỗi
  // "DataSource with name default has already added" và lỗi thật của lần đầu (kết nối, migration) bị che mất.
  deleteDataSourceByName('default');
  return Promise.resolve(addTransactionalDataSource(new DataSource(options)));
}
