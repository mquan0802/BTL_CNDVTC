import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import { IsEmail, IsIn, IsInt, IsOptional, IsString, Length, Max, Min } from 'class-validator';
import { CREDIT_SHARE_SCOPES, type CreditShareScope, MAX_CONSENT_DAYS } from '../credit-sharing.logic';

const trimLower = ({ value }: { value: unknown }) => (typeof value === 'string' ? value.trim().toLowerCase() : value);

/** Đối tác xin xem hồ sơ của một người dùng (thiết kế 5.1). */
export class CreateConsentRequestDto {
  @ApiProperty({ example: 'nguoidung@example.com', description: 'Email tài khoản UyTín của khách hàng' })
  @Transform(trimLower)
  @IsEmail()
  userEmail: string;

  @ApiProperty({ enum: CREDIT_SHARE_SCOPES })
  @IsIn(CREDIT_SHARE_SCOPES)
  scope: CreditShareScope;

  @ApiProperty({ example: 'Thẩm định khoản vay tiêu dùng', minLength: 5, maxLength: 300 })
  @IsString()
  @Length(5, 300)
  purpose: string;

  @ApiProperty({ example: 30, minimum: 1, maximum: MAX_CONSENT_DAYS })
  @IsInt()
  @Min(1)
  @Max(MAX_CONSENT_DAYS)
  durationDays: number;
}

/** Màn Quản trị gửi yêu cầu thử thay đối tác demo; phạm vi, mục đích, thời hạn có mặc định. */
export class DemoConsentRequestDto {
  @ApiProperty({ example: 'nguoidung@example.com' })
  @Transform(trimLower)
  @IsEmail()
  userEmail: string;

  @ApiPropertyOptional({ enum: CREDIT_SHARE_SCOPES, default: 'SCORE_AND_HISTORY_12M' })
  @IsOptional()
  @IsIn(CREDIT_SHARE_SCOPES)
  scope?: CreditShareScope;
}

export class ProfileQueryDto {
  @ApiPropertyOptional({ enum: CREDIT_SHARE_SCOPES, default: 'SCORE' })
  @IsOptional()
  @IsIn(CREDIT_SHARE_SCOPES)
  scope?: CreditShareScope;
}

export class ConsentResponseDto {
  @ApiProperty({ format: 'uuid' })
  id: string;

  @ApiProperty({ example: 'Công ty Tài chính Demo' })
  lenderName: string;

  @ApiProperty({ example: 'DEMO_FINANCE' })
  lenderCode: string;

  @ApiProperty({ enum: CREDIT_SHARE_SCOPES })
  scope: CreditShareScope;

  @ApiProperty()
  purpose: string;

  @ApiProperty()
  durationDays: number;

  @ApiProperty({
    enum: ['PENDING', 'APPROVED', 'DECLINED', 'REVOKED', 'EXPIRED'],
    description: 'APPROVED nghĩa là đang có hiệu lực'
  })
  status: 'PENDING' | 'APPROVED' | 'DECLINED' | 'REVOKED' | 'EXPIRED';

  @ApiProperty({ type: String, format: 'date-time' })
  createdAt: string;

  @ApiProperty({ nullable: true, type: String, format: 'date-time' })
  expiresAt: string | null;

  @ApiProperty({ nullable: true, type: String, format: 'date-time' })
  revokedAt: string | null;

  @ApiProperty({ nullable: true, type: String, description: 'Bằng chứng đồng ý (SHA-256), có khi đã ký' })
  consentHash: string | null;

  @ApiProperty({ description: 'Số lần đối tác đã đọc hồ sơ theo đồng ý này' })
  accessCount: number;

  @ApiProperty({ nullable: true, type: String, format: 'date-time' })
  lastAccessedAt: string | null;
}

export class CreditProfileSummaryDto {
  @ApiProperty({ example: 12 })
  windowMonths: number;

  @ApiProperty({ description: 'Số lần trả nợ trong nhóm đã được người nhận xác nhận' })
  completedPayments: number;

  @ApiProperty({
    nullable: true,
    type: Number,
    example: 0.92,
    description: 'Tỉ lệ trả xong trong 7 ngày kể từ lúc tạo'
  })
  completedWithin7DaysRatio: number | null;

  @ApiProperty({ example: '1250000', description: 'Tổng tiền đã trả (VND)' })
  totalPaidVnd: string;

  @ApiProperty({ description: 'Khoản trả nợ đang chờ (chưa chuyển hoặc chờ xác nhận)' })
  openSettlements: number;

  @ApiProperty({ example: '200000' })
  openAmountVnd: string;

  @ApiProperty({ description: 'Số lần người nhận từ chối xác nhận' })
  rejectedSettlements: number;

  @ApiProperty()
  activeGroups: number;
}

export class CreditProfileMonthDto {
  @ApiProperty({ example: '2026-11' })
  month: string;

  @ApiProperty()
  completedPayments: number;

  @ApiProperty({ example: '350000' })
  paidVnd: string;
}

export class CreditProfileResponseDto {
  @ApiProperty({ format: 'uuid' })
  consentId: string;

  @ApiProperty({ enum: CREDIT_SHARE_SCOPES })
  scope: CreditShareScope;

  @ApiProperty({ example: 'NGUYỄN VĂN AN', description: 'Họ tên theo CCCD' })
  legalName: string;

  @ApiProperty({ type: String, format: 'date-time' })
  kycVerifiedAt: string;

  @ApiProperty({ type: String, format: 'date-time' })
  accountCreatedAt: string;

  @ApiProperty({ type: CreditProfileSummaryDto })
  summary: CreditProfileSummaryDto;

  @ApiPropertyOptional({ type: [CreditProfileMonthDto], description: 'Chỉ có với SCORE_AND_HISTORY_12M' })
  history?: CreditProfileMonthDto[];

  @ApiProperty({ type: String, format: 'date-time' })
  generatedAt: string;
}
