import { Body, Controller, Get, Param, ParseUUIDPipe, Patch, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { CreateShareChannelDto } from './dto/create-share-channel.dto';
import { ShareChannelResponseDto } from './dto/share-channel-response.dto';
import { UpdateShareChannelDto } from './dto/update-share-channel.dto';
import { AdminGuard } from './guards/admin.guard';
import { ShareChannelsService } from './share-channels.service';

@ApiTags('admin')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, AdminGuard)
@Controller('admin/share-channels')
export class AdminShareChannelsController {
  constructor(private readonly shareChannelsService: ShareChannelsService) {}

  @Get()
  @SwaggerDoc({
    summary: 'Get every share channel including disabled ones (admin)',
    responseType: ShareChannelResponseDto
  })
  listAll() {
    return this.shareChannelsService.listAll();
  }

  @Post()
  @SwaggerDoc({
    summary: 'Create a share channel (admin)',
    bodyType: CreateShareChannelDto,
    responseType: ShareChannelResponseDto,
    status: 201
  })
  create(@Body() dto: CreateShareChannelDto) {
    return this.shareChannelsService.create(dto);
  }

  @Patch(':id')
  @SwaggerDoc({
    summary: 'Update a share channel — key cannot change (admin)',
    bodyType: UpdateShareChannelDto,
    responseType: ShareChannelResponseDto
  })
  update(@Param('id', ParseUUIDPipe) id: string, @Body() dto: UpdateShareChannelDto) {
    return this.shareChannelsService.update(id, dto);
  }
}
