import { ApiProperty } from '@nestjs/swagger';
import { IsString, IsUUID, Validate } from 'class-validator';
import { IsMoneyStringConstraint } from 'src/modules/expenses/dto/expense.dto';

/** Dùng chung cho `manual` và `requests` — cùng hình dạng. */
export class CreateSettlementDto {
  @ApiProperty({
    description:
      'group_member_id của đối phương. Với `manual`: người nhận tiền. Với `requests`: người bị yêu cầu (người nợ).',
    example: '11111111-1111-4111-8111-111111111111'
  })
  @IsUUID('4')
  toMemberId: string;

  @ApiProperty({ description: 'Số tiền (MoneyString, phải lớn hơn 0)', example: '30000' })
  @IsString()
  @Validate(IsMoneyStringConstraint)
  amount: string;
}
