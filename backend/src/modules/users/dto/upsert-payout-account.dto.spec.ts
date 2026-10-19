import { validate } from 'class-validator';
import { plainToInstance } from 'class-transformer';
import { UpsertPayoutAccountDto } from './upsert-payout-account.dto';

function makeDto(overrides: Partial<UpsertPayoutAccountDto> = {}): UpsertPayoutAccountDto {
  return plainToInstance(UpsertPayoutAccountDto, {
    bankCode: 'VCB',
    accountNumber: '0123456789',
    accountName: 'NGUYEN VAN AN',
    ...overrides
  });
}

describe('UpsertPayoutAccountDto', () => {
  it('chấp nhận mã ngân hàng có trong danh sách VietQR hỗ trợ', async () => {
    const errors = await validate(makeDto({ bankCode: 'MB' }));
    expect(errors).toHaveLength(0);
  });

  it('từ chối mã ngân hàng không nằm trong danh sách hỗ trợ', async () => {
    const errors = await validate(makeDto({ bankCode: 'NGANHANGMA' }));
    expect(errors.some((e) => e.property === 'bankCode')).toBe(true);
  });

  it('cắt khoảng trắng thừa nhưng KHÔNG đổi hoa thường', async () => {
    const dto = makeDto({ bankCode: '  momo  ' });
    expect(dto.bankCode).toBe('momo');
    expect(await validate(dto)).toHaveLength(0);
  });

  it.each(['momo', 'KBank', 'Ubank'])(
    'chấp nhận mã chính thức có chữ thường: %s — viết hoa lên là hỏng',
    async (code) => {
      expect(await validate(makeDto({ bankCode: code }))).toHaveLength(0);
      expect((await validate(makeDto({ bankCode: code.toUpperCase() }))).length).toBeGreaterThan(0);
    }
  );
});
