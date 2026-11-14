import { ApiProperty, ApiPropertyOptional, OmitType, PartialType, PickType } from '@nestjs/swagger';
import { IsBoolean, IsIn, IsOptional, IsString, Length, Matches, MaxLength } from 'class-validator';
import { MAX_PATTERN_LENGTH } from '../bank-rule-validator';
import { BANK_RULE_CHANNELS, BankRuleChannel } from '../entities/bank-rule.entity';
import { VIETQR_BANK_CODES } from 'src/modules/users/constants/vietqr-banks.constant';

export class CreateBankRuleDto {
  @ApiProperty({ example: 'MB_PUSH', description: 'Mã duy nhất, không sửa được sau khi tạo' })
  @Matches(/^[A-Z0-9_]{2,20}$/)
  code: string;

  @ApiProperty({ example: 'MB Bank (app)' })
  @IsString()
  @Length(1, 100)
  label: string;

  @ApiProperty({ example: 'MB', enum: VIETQR_BANK_CODES, description: 'Ngân hàng VietQR mà quy tắc này đọc thông báo' })
  @IsIn(VIETQR_BANK_CODES)
  bankCode: string;

  @ApiProperty({ enum: BANK_RULE_CHANNELS })
  @IsIn(BANK_RULE_CHANNELS)
  channel: BankRuleChannel;

  @ApiProperty({ example: 'com.mbmobile' })
  @MaxLength(100)
  @Matches(/^[a-zA-Z]\w*(\.[a-zA-Z]\w*)+$/)
  packageName: string;

  @ApiProperty({
    example: String.raw`\+([\d.,]+)\s*VND`,
    description: 'Regex tiền VÀO: đúng một nhóm bắt, bắt buộc đòi dấu hiệu ghi có (Mục 2.1.5)'
  })
  @IsString()
  @MaxLength(MAX_PATTERN_LENGTH)
  creditAmountPattern: string;

  @ApiPropertyOptional({ example: String.raw`-([\d.,]+)\s*VND`, nullable: true, description: 'Regex tiền RA (trục A)' })
  @IsOptional()
  @IsString()
  @MaxLength(MAX_PATTERN_LENGTH)
  debitAmountPattern?: string | null;

  @ApiProperty({ description: 'Thông báo tiền vào THẬT, chứa mã tham chiếu thanh toán' })
  @IsString()
  @Length(1, 4000)
  sampleText: string;

  @ApiPropertyOptional({ nullable: true, description: 'Bắt buộc nếu có debitAmountPattern' })
  @IsOptional()
  @IsString()
  @Length(1, 4000)
  debitSampleText?: string | null;

  @ApiPropertyOptional({ default: true })
  @IsOptional()
  @IsBoolean()
  enabled?: boolean;
}

/** `code` bị loại hẳn — ValidationPipe (forbidNonWhitelisted) trả 400 nếu gửi kèm. */
export class UpdateBankRuleDto extends PartialType(OmitType(CreateBankRuleDto, ['code'] as const)) {}

export class DryRunBankRuleDto extends PickType(CreateBankRuleDto, [
  'creditAmountPattern',
  'debitAmountPattern',
  'sampleText',
  'debitSampleText'
] as const) {}

export class DryRunResultDto {
  @ApiProperty({ example: '2000' }) creditAmount: string;
  @ApiProperty({ type: String, example: '2000', nullable: true }) debitAmount: string | null;
  @ApiProperty({ example: 'BTL7K3M4X' }) refCode: string;
}

export class BankEventFailureItemDto {
  @ApiProperty() id: string;
  @ApiProperty({ type: String, format: 'date-time' }) receivedAt: Date;
  @ApiProperty() refCode: string;
  @ApiProperty({ type: String, nullable: true, description: 'Văn bản thông báo thật — dán vào ô mẫu để sửa quy tắc' })
  rawText: string | null;
}

export class BankRuleCatalogItemDto {
  @ApiProperty() code: string;
  @ApiProperty() label: string;
  @ApiProperty({ enum: BANK_RULE_CHANNELS }) channel: BankRuleChannel;
  @ApiProperty() packageName: string;
}
