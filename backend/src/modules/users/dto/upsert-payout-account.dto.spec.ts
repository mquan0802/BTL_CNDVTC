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
    const errors = await validate(makeDto({ bankCode: 'mb' }));
    expect(errors).toHaveLength(0);
  });

  it('từ chối mã ngân hàng không nằm trong danh sách hỗ trợ', async () => {
    const errors = await validate(makeDto({ bankCode: 'NGANHANGMA' }));
    expect(errors.some((e) => e.property === 'bankCode')).toBe(true);
  });
});
