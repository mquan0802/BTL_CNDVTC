import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Transform, Type } from 'class-transformer';
import {
  ArrayMaxSize,
  ArrayUnique,
  IsArray,
  IsIn,
  IsInt,
  IsOptional,
  IsString,
  Max,
  MaxLength,
  Min
} from 'class-validator';
import { CursorPaginationQueryDto } from 'src/common/dto/pagination-query.dto';
import { FEEDBACK_TAG_KEYS, FeedbackTag } from '../feedback-tags';

export class CreateFeedbackDto {
  @ApiProperty({ minimum: 1, maximum: 5, example: 4 })
  @IsInt()
  @Min(1)
  @Max(5)
  rating: number;

  @ApiPropertyOptional({ enum: FEEDBACK_TAG_KEYS, isArray: true })
  @IsOptional()
  @IsArray()
  @ArrayMaxSize(FEEDBACK_TAG_KEYS.length)
  @ArrayUnique()
  @IsIn(FEEDBACK_TAG_KEYS, { each: true })
  tags?: FeedbackTag[];

  /** Cắt khoảng trắng hai đầu; rỗng thì thành `null` (`@IsOptional` bỏ qua kiểm tra với `null`). */
  @ApiPropertyOptional({ maxLength: 1000, nullable: true })
  @IsOptional()
  @Transform(({ value }: { value: unknown }) => (typeof value === 'string' ? value.trim() || null : value))
  @IsString()
  @MaxLength(1000)
  message?: string | null;
}

export class ListFeedbackQueryDto extends CursorPaginationQueryDto {
  @ApiPropertyOptional({ minimum: 1, maximum: 5, description: 'Chỉ lấy phản hồi có đúng số sao này' })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(5)
  rating?: number;

  @ApiPropertyOptional({ enum: FEEDBACK_TAG_KEYS, description: 'Chỉ lấy phản hồi có gắn nhãn này' })
  @IsOptional()
  @IsIn(FEEDBACK_TAG_KEYS)
  tag?: FeedbackTag;
}

export class FeedbackUserDto {
  @ApiProperty()
  id: string;

  @ApiProperty()
  username: string;

  @ApiProperty()
  email: string;
}

export class FeedbackResponseDto {
  @ApiProperty()
  id: string;

  @ApiProperty({ minimum: 1, maximum: 5 })
  rating: number;

  @ApiProperty({ enum: FEEDBACK_TAG_KEYS, isArray: true })
  tags: string[];

  @ApiProperty({ nullable: true })
  message: string | null;

  @ApiProperty()
  createdAt: string;

  @ApiProperty({ type: FeedbackUserDto })
  user: FeedbackUserDto;
}

export class FeedbackListResponseDto {
  @ApiProperty({ type: [FeedbackResponseDto] })
  items: FeedbackResponseDto[];

  @ApiPropertyOptional({ nullable: true })
  nextCursor: string | null;
}
