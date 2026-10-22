import { ApiProperty } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import { IsIn, IsNotEmpty, IsString, MaxLength } from 'class-validator';
import { VIETQR_BANK_CODES } from '../constants/vietqr-banks.constant';

export class UpsertPayoutAccountDto {
  /**
   * Phải khớp **đúng chữ hoa chữ thường** với mã do `GET /users/banks` trả về.
   * Cố ý KHÔNG `toUpperCase()`: mã chính thức của VietQR có cả chữ thường
   * (`momo`, `KBank`, `Ubank`), viết hoa lên là không khớp danh sách nữa và
   * người dùng chọn đúng vẫn nhận `400`. Giá trị đến từ bộ chọn trên app chứ
   * không do người gõ tay, nên không cần chuẩn hoá hoa thường.
   */
  @ApiProperty({ example: 'VCB', maxLength: 20, enum: VIETQR_BANK_CODES })
  @Transform(({ value }) => {
    const input: unknown = value;
    return typeof input === 'string' ? input.trim() : input;
  })
  @IsString()
  @IsNotEmpty()
  @MaxLength(20)
  @IsIn(VIETQR_BANK_CODES, { message: `bankCode phải là một trong: ${VIETQR_BANK_CODES.join(', ')}` })
  bankCode: string;

  @ApiProperty({ example: '0123456789', minLength: 4, maxLength: 50 })
  @Transform(({ value }) => {
    const input: unknown = value;
    return typeof input === 'string' ? input.trim() : input;
  })
  @IsString()
  @IsNotEmpty()
  @MaxLength(50)
  accountNumber: string;

  @ApiProperty({ example: 'NGUYEN VAN AN', maxLength: 100 })
  @Transform(({ value }) => {
    const input: unknown = value;
    return typeof input === 'string' ? input.trim() : input;
  })
  @IsString()
  @IsNotEmpty()
  @MaxLength(100)
  accountName: string;
}
