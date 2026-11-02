import { Transactional } from 'typeorm-transactional';
import '../modules/groups/groups.service';
import '../modules/auth/auth.service';
import '../modules/admin/admin-users.service';

jest.mock('typeorm-transactional', () => ({
  Transactional: jest.fn(() => jest.fn())
}));

type DecoratorSpy = jest.Mock<void, [object, string | symbol, PropertyDescriptor]>;

describe('transactional service methods', () => {
  it('wraps multi-write operations in a shared transaction', () => {
    const transactional = jest.mocked(Transactional);
    const decoratedMethods = transactional.mock.results.map((result) => {
      const decorator = result.value as unknown as DecoratorSpy;
      return decorator.mock.calls[0]?.[1];
    });

    expect(decoratedMethods).toEqual(['createGroup', 'googleSignIn', 'refresh', 'lockUser']);
  });
});
