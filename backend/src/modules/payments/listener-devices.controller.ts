import { Body, Controller, Delete, Get, HttpCode, HttpStatus, Param, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { CurrentUser } from 'src/modules/auth/decorators/current-user.decorator';
import { UserEntity } from 'src/modules/auth/entities/user.entity';
import { JwtAuthGuard } from 'src/modules/auth/guards/jwt-auth.guard';
import {
  LinkListenerDeviceDto,
  ListenerDeviceResponseDto,
  RegisteredListenerDeviceDto,
  RegisterListenerDeviceDto,
  toListenerDeviceResponse
} from './dto/listener-device.dto';
import { ListenerDevicesService } from './listener-devices.service';

@ApiTags('listener-devices')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('listener-devices')
export class ListenerDevicesController {
  constructor(private readonly listenerDevicesService: ListenerDevicesService) {}

  @Post()
  @SwaggerDoc({
    summary: 'Đăng ký máy này làm thiết bị lắng nghe thông báo ngân hàng — secret trả về DUY NHẤT một lần',
    bodyType: RegisterListenerDeviceDto,
    responseType: RegisteredListenerDeviceDto,
    status: 201
  })
  register(@CurrentUser() user: UserEntity, @Body() dto: RegisterListenerDeviceDto) {
    return this.listenerDevicesService.register(user.id, dto.label);
  }

  @Get()
  @SwaggerDoc({ summary: 'Các máy lắng nghe của chính mình', responseType: ListenerDeviceResponseDto, isArray: true })
  async list(@CurrentUser() user: UserEntity) {
    return (await this.listenerDevicesService.listMine(user.id)).map(toListenerDeviceResponse);
  }

  @Delete(':id')
  @SwaggerDoc({
    summary: 'Thu hồi CẢ thiết bị (mọi tài khoản đã gắn) — mọi sự kiện từ máy đó bị từ chối ngay, độc lập với đăng xuất'
  })
  revoke(@CurrentUser() user: UserEntity, @Param('id') id: string) {
    return this.listenerDevicesService.revoke(user.id, id);
  }

  @Post(':id/link')
  @HttpCode(HttpStatus.NO_CONTENT)
  @SwaggerDoc({
    summary: 'Gắn tài khoản đang đăng nhập vào thiết bị có sẵn — hai tài khoản app trên cùng một máy',
    description:
      'Cần cả JWT lẫn chữ ký của máy trên "link:<userId>" (spec cổng lắng nghe Mục 12.2). 403 nếu chữ ký sai.',
    bodyType: LinkListenerDeviceDto
  })
  async link(@CurrentUser() user: UserEntity, @Param('id') id: string, @Body() dto: LinkListenerDeviceDto) {
    await this.listenerDevicesService.link(user.id, id, dto.timestamp, dto.signature);
  }

  @Delete(':id/link')
  @HttpCode(HttpStatus.NO_CONTENT)
  @SwaggerDoc({ summary: 'Gỡ RIÊNG tài khoản đang đăng nhập khỏi thiết bị — tài khoản khác không ảnh hưởng' })
  async unlink(@CurrentUser() user: UserEntity, @Param('id') id: string) {
    await this.listenerDevicesService.unlink(user.id, id);
  }

  @Post(':id/reissue')
  @SwaggerDoc({
    summary: 'Cấp lại secret cho chính thiết bị này (sau khi khoá chủ đổi) — giữ nguyên mọi tài khoản đã gắn',
    responseType: RegisteredListenerDeviceDto,
    status: 201
  })
  reissue(@CurrentUser() user: UserEntity, @Param('id') id: string) {
    return this.listenerDevicesService.reissue(user.id, id);
  }
}
