import { DataSource, DataSourceOptions } from 'typeorm';
import {
  addTransactionalDataSource,
  deleteDataSourceByName,
  initializeTransactionalContext,
  StorageDriver
} from 'typeorm-transactional';
import { configureTransactionalContext, createTransactionalDataSource } from './transactional.config';

jest.mock('typeorm-transactional', () => ({
  StorageDriver: { ASYNC_LOCAL_STORAGE: 'ASYNC_LOCAL_STORAGE' },
  initializeTransactionalContext: jest.fn(),
  addTransactionalDataSource: jest.fn((dataSource: DataSource) => dataSource),
  deleteDataSourceByName: jest.fn()
}));

describe('transactional configuration', () => {
  it('initializes the transaction context with AsyncLocalStorage', () => {
    configureTransactionalContext();

    expect(initializeTransactionalContext).toHaveBeenCalledWith({
      storageDriver: StorageDriver.ASYNC_LOCAL_STORAGE
    });
  });

  it('wraps the TypeORM data source for transactional repositories', async () => {
    const options: DataSourceOptions = {
      type: 'postgres',
      host: 'localhost',
      username: 'postgres',
      password: 'postgres',
      database: 'group_expense'
    };

    const dataSource = await createTransactionalDataSource(options);

    expect(dataSource).toBeInstanceOf(DataSource);
    expect(addTransactionalDataSource).toHaveBeenCalledWith(dataSource);
  });

  it('gỡ bản đăng ký cũ trước khi đăng ký lại, để Nest thử kết nối lại không vấp lỗi "already added"', async () => {
    const options: DataSourceOptions = { type: 'postgres', host: 'localhost', database: 'group_expense' };

    await createTransactionalDataSource(options);

    expect(deleteDataSourceByName).toHaveBeenCalledWith('default');
    const [deleteOrder] = (deleteDataSourceByName as jest.Mock).mock.invocationCallOrder.slice(-1);
    const [addOrder] = (addTransactionalDataSource as jest.Mock).mock.invocationCallOrder.slice(-1);
    expect(deleteOrder).toBeLessThan(addOrder);
  });
});
