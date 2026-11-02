import { SelectQueryBuilder } from 'typeorm';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { decodeIdCursor, encodeIdCursor, pageByNewest } from './admin-pagination';

const ID_A = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const ID_B = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

function makeQueryBuilder(rows: { id: string }[]) {
  const qb = {
    andWhere: jest.fn(),
    orderBy: jest.fn(),
    addOrderBy: jest.fn(),
    take: jest.fn(),
    getMany: jest.fn().mockResolvedValue(rows)
  };
  for (const fn of [qb.andWhere, qb.orderBy, qb.addOrderBy, qb.take]) fn.mockReturnValue(qb);
  return qb;
}

describe('admin-pagination', () => {
  it('cursor mã hóa rồi giải mã lại đúng id', () => {
    expect(decodeIdCursor(encodeIdCursor(ID_A))).toBe(ID_A);
  });

  it('cursor không giải ra UUID → INVALID_CURSOR', () => {
    expect(() => decodeIdCursor('rac-khong-hop-le')).toThrow(BusinessException);
    expect(() => decodeIdCursor('rac-khong-hop-le')).toThrow('cursor không hợp lệ');
  });

  it('sắp mới tạo trước, lấy dư một dòng để biết còn trang sau', async () => {
    const qb = makeQueryBuilder([{ id: ID_A }]);

    const page = await pageByNewest(qb as unknown as SelectQueryBuilder<{ id: string }>, 'u', 'users', { limit: 5 });

    expect(qb.orderBy).toHaveBeenCalledWith('u.createdAt', 'DESC');
    expect(qb.addOrderBy).toHaveBeenCalledWith('u.id', 'DESC');
    expect(qb.take).toHaveBeenCalledWith(6);
    expect(qb.andWhere).not.toHaveBeenCalled();
    expect(page).toEqual({ rows: [{ id: ID_A }], nextCursor: null });
  });

  it('có cursor thì lấy tiếp sau đúng dòng đó, mốc thời gian đọc lại từ DB', async () => {
    const qb = makeQueryBuilder([{ id: ID_B }]);

    await pageByNewest(qb as unknown as SelectQueryBuilder<{ id: string }>, 'g', 'groups', {
      limit: 1,
      cursor: encodeIdCursor(ID_A)
    });

    expect(qb.andWhere).toHaveBeenCalledWith(
      '(g.createdAt, g.id) < (SELECT c.created_at, c.id FROM groups c WHERE c.id = :cursorId)',
      { cursorId: ID_A }
    );
  });
});
