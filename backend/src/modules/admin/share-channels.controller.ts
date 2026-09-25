import { Controller, Get, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { ShareChannelResponseDto } from './dto/share-channel-response.dto';
import { ShareChannelsService } from './share-channels.service';

@ApiTags('share-channels')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('share-channels')
export class ShareChannelsController {
  constructor(private readonly shareChannelsService: ShareChannelsService) {}

  @Get()
  @SwaggerDoc({ summary: 'Get enabled friend-link share channels', responseType: ShareChannelResponseDto })
  listEnabled() {
    return this.shareChannelsService.listEnabled();
  }
}
