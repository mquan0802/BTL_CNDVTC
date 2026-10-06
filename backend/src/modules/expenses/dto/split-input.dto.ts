import { ApiProperty } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import {
  IsArray,
  IsEnum,
  IsNotEmpty,
  IsNumber,
  IsObject,
  IsString,
  IsUUID,
  Min,
  ValidateIf,
  ValidateNested
} from 'class-validator';

export enum SplitTypeDto {
  EQUAL = 'EQUAL',
  EXACT = 'EXACT',
  PERCENTAGE = 'PERCENTAGE',
  SHARE = 'SHARE'
}

export class EqualSplitDto {
  @ApiProperty({ enum: [SplitTypeDto.EQUAL] })
  @IsEnum(SplitTypeDto)
  kind: SplitTypeDto.EQUAL;

  @ApiProperty({
    isArray: true,
    type: String,
    description: 'Danh sách group_member_id của những người tham gia chia tiền',
    example: ['member-uuid-1', 'member-uuid-2']
  })
  @IsArray()
  @IsUUID('4', { each: true })
  @IsNotEmpty({ each: true })
  participants: string[];
}

export class ExactSplitItemDto {
  @ApiProperty()
  @IsUUID('4')
  groupMemberId: string;

  @ApiProperty({
    description: 'Số tiền chính xác mà người này phải trả (MoneyString - nguyên dương)',
    example: '50000'
  })
  @IsString()
  amount: string;
}

export class ExactSplitDto {
  @ApiProperty({ enum: [SplitTypeDto.EXACT] })
  @IsEnum(SplitTypeDto)
  kind: SplitTypeDto.EXACT;

  @ApiProperty({ type: [ExactSplitItemDto] })
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => ExactSplitItemDto)
  amounts: ExactSplitItemDto[];
}

export class PercentageSplitItemDto {
  @ApiProperty()
  @IsUUID('4')
  groupMemberId: string;

  @ApiProperty({
    description: 'Phần trăm phải trả (tổng phải bằng 100%)',
    example: 60
  })
  @IsNumber()
  @Min(0)
  percent: number;
}

export class PercentageSplitDto {
  @ApiProperty({ enum: [SplitTypeDto.PERCENTAGE] })
  @IsEnum(SplitTypeDto)
  kind: SplitTypeDto.PERCENTAGE;

  @ApiProperty({ type: [PercentageSplitItemDto] })
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => PercentageSplitItemDto)
  percents: PercentageSplitItemDto[];
}

export class ShareSplitItemDto {
  @ApiProperty()
  @IsUUID('4')
  groupMemberId: string;

  @ApiProperty({
    description: 'Số tiền của suất này (MoneyString - nguyên không âm). Tổng các suất không được vượt tổng tiền',
    example: '50000'
  })
  @IsString()
  amount: string;
}

export class ShareSplitDto {
  @ApiProperty({ enum: [SplitTypeDto.SHARE] })
  @IsEnum(SplitTypeDto)
  kind: SplitTypeDto.SHARE;

  @ApiProperty({ type: [ShareSplitItemDto] })
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => ShareSplitItemDto)
  shares: ShareSplitItemDto[];
}

export type SplitInputDto = EqualSplitDto | ExactSplitDto | PercentageSplitDto | ShareSplitDto;

export class SplitInputWrapperDto {
  @ApiProperty({
    oneOf: [
      { $ref: '#/components/schemas/EqualSplitDto' },
      { $ref: '#/components/schemas/ExactSplitDto' },
      { $ref: '#/components/schemas/PercentageSplitDto' },
      { $ref: '#/components/schemas/ShareSplitDto' }
    ]
  })
  @ValidateIf((o) => typeof o === 'object' && o !== null)
  @IsObject()
  value: SplitInputDto;
}
