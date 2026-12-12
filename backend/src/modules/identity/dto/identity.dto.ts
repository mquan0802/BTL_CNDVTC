import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsIn, IsNotEmpty, IsOptional, IsString, Matches, MaxLength } from 'class-validator';
import { MOCK_SCENARIOS, MockScenario } from '../providers/ekyc-provider.interface';

/** Trường chữ đi kèm 3 ảnh trong multipart `POST /identity/verifications`. */
export class SubmitVerificationDto {
  @ApiProperty({
    example: '2026-12',
    description: 'Phiên bản văn bản đồng ý xử lý dữ liệu sinh trắc đã hiện cho người dùng'
  })
  @IsString()
  @IsNotEmpty()
  @MaxLength(20)
  consentVersion: string;

  @ApiPropertyOptional({ enum: MOCK_SCENARIOS, description: 'Chỉ khi EKYC_PROVIDER=mock. Mặc định PASS' })
  @IsOptional()
  @IsIn(MOCK_SCENARIOS)
  mockScenario?: MockScenario;

  @ApiPropertyOptional({ example: '001200012345', description: 'Chỉ khi EKYC_PROVIDER=mock. Mặc định suy từ user ID' })
  @IsOptional()
  @Matches(/^\d{12}$/, { message: 'mockIdNumber phải gồm đúng 12 chữ số' })
  mockIdNumber?: string;

  @ApiPropertyOptional({
    example: 'NGUYỄN VĂN AN',
    description: 'Chỉ khi EKYC_PROVIDER=mock. Mặc định lấy tên hiển thị'
  })
  @IsOptional()
  @IsString()
  @MaxLength(100)
  mockFullName?: string;
}

export class IdentityStatusResponseDto {
  @ApiProperty({ enum: ['UNVERIFIED', 'VERIFIED'] })
  kycStatus: 'UNVERIFIED' | 'VERIFIED';

  @ApiProperty({ nullable: true, example: 'NGUYỄN VĂN AN', type: String })
  legalName: string | null;

  @ApiProperty({ nullable: true, type: String, format: 'date-time' })
  verifiedAt: string | null;

  @ApiProperty({ example: 4, description: 'Số lần còn được thử trong 24 giờ' })
  attemptsLeft: number;
}

export class VerificationResultResponseDto extends IdentityStatusResponseDto {
  @ApiProperty({ enum: ['PASSED', 'REJECTED'] })
  result: 'PASSED' | 'REJECTED';

  @ApiProperty({
    nullable: true,
    type: String,
    enum: [
      'DOCUMENT_INVALID',
      'DOCUMENT_EXPIRED',
      'LIVENESS_FAILED',
      'FACE_MISMATCH',
      'UNDERAGE',
      'IDENTITY_ALREADY_LINKED'
    ]
  })
  rejectReason: string | null;
}
