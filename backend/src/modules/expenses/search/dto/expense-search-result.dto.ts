import { ApiProperty } from '@nestjs/swagger';
import { ExpenseResponseDto } from 'src/modules/expenses/dto/expense.dto';

export class ExpenseSearchResultDto {
  @ApiProperty({ type: [ExpenseResponseDto] })
  items: ExpenseResponseDto[];

  @ApiProperty({ description: 'Con trỏ cho trang kế tiếp (null = hết)', nullable: true, example: 'NEXT_CURSOR_STRING' })
  nextCursor: string | null;

  @ApiProperty({
    description: 'Tổng MoneyString của TOÀN BỘ tập kết quả đang lọc, không phải trang hiện tại',
    example: '450000'
  })
  totalAmount: string;

  @ApiProperty({ description: 'Tổng số khoản chi của TOÀN BỘ tập kết quả đang lọc', example: 12 })
  totalCount: number;
}
