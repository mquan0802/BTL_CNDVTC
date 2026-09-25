import { OmitType, PartialType } from '@nestjs/swagger';
import { CreateShareChannelDto } from './create-share-channel.dto';

/** `key` bị loại hẳn — ValidationPipe (forbidNonWhitelisted) trả 400 nếu phía gọi gửi kèm. */
export class UpdateShareChannelDto extends PartialType(OmitType(CreateShareChannelDto, ['key'] as const)) {}
