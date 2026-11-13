import { plainToInstance } from 'class-transformer';
import { validate } from 'class-validator';
import { RemindDebtorsDto } from './debt-reminders.dto';

const errorsOf = (body: object) => validate(plainToInstance(RemindDebtorsDto, body));
const uuid = (n: number) => `00000000-0000-4000-8000-${n.toString().padStart(12, '0')}`;

describe('RemindDebtorsDto', () => {
  it('nhận danh sách 1–100 UUID không trùng', async () => {
    expect(await errorsOf({ debtorMemberIds: [uuid(1)] })).toHaveLength(0);
    expect(await errorsOf({ debtorMemberIds: Array.from({ length: 100 }, (_, i) => uuid(i)) })).toHaveLength(0);
  });

  it('nhận all = true', async () => {
    expect(await errorsOf({ all: true })).toHaveLength(0);
  });

  it.each([
    ['mảng rỗng', { debtorMemberIds: [] }],
    ['quá 100 ID', { debtorMemberIds: Array.from({ length: 101 }, (_, i) => uuid(i)) }],
    ['ID trùng', { debtorMemberIds: [uuid(1), uuid(1)] }],
    ['không phải UUID', { debtorMemberIds: ['abc'] }],
    ['all = false', { all: false }]
  ])('từ chối %s', async (_label, body) => {
    expect(await errorsOf(body)).not.toHaveLength(0);
  });
});
