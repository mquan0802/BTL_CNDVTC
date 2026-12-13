import { Body, Controller, Get, Headers, Param, Patch, Put, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { UserEntity } from '../auth/entities/user.entity';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { UpdateProfileDto } from './dto/update-profile.dto';
import { UpsertPayoutAccountDto } from './dto/upsert-payout-account.dto';
import {
  BankResponseDto,
  OwnProfileResponseDto,
  PayoutAccountResponseDto,
  PublicUserResponseDto
} from './dto/user-response.dto';
import { UsersService } from './users.service';

const USER_ID_PARAM = {
  name: 'id',
  description: 'UUID của người dùng',
  type: 'string',
  format: 'uuid',
  example: '33333333-3333-4333-8333-333333333333'
};

@ApiTags('users')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('users')
export class UsersController {
  constructor(private readonly usersService: UsersService) {}

  @Get('me')
  @SwaggerDoc({ summary: 'Get the current user profile', responseType: OwnProfileResponseDto })
  getOwnProfile(@CurrentUser() user: UserEntity) {
    return this.usersService.getOwnProfile(user.id);
  }

  @Patch('me')
  @SwaggerDoc({
    summary: 'Update the current user profile',
    bodyType: UpdateProfileDto,
    responseType: OwnProfileResponseDto
  })
  updateOwnProfile(@CurrentUser() user: UserEntity, @Body() dto: UpdateProfileDto) {
    return this.usersService.updateOwnProfile(user.id, dto);
  }

  @Put('me/payout-account')
  @SwaggerDoc({
    summary: 'Create or replace the current user payout account',
    description:
      'Cần eKYC; tên chủ tài khoản phải khớp họ tên CCCD. Đổi sang số khác phải gửi header `X-Step-Up-Token` ' +
      'lấy từ `POST /identity/step-up` (purpose PAYOUT_CHANGE), thiếu thì 403 `STEP_UP_REQUIRED`.',
    bodyType: UpsertPayoutAccountDto,
    responseType: PayoutAccountResponseDto
  })
  upsertPayoutAccount(
    @CurrentUser() user: UserEntity,
    @Body() dto: UpsertPayoutAccountDto,
    @Headers('x-step-up-token') stepUpToken?: string
  ) {
    return this.usersService.upsertPayoutAccount(user.id, dto, stepUpToken);
  }

  @Get('me/payout-account')
  @SwaggerDoc({ summary: 'Get the current user payout account', responseType: PayoutAccountResponseDto })
  getPayoutAccount(@CurrentUser() user: UserEntity) {
    return this.usersService.getPayoutAccount(user.id);
  }

  @Get('banks')
  @SwaggerDoc({
    summary: 'List banks supported for VietQR payout accounts',
    responseType: BankResponseDto,
    isArray: true
  })
  getBanks() {
    return this.usersService.getBanks();
  }

  // '/users/banks' phải khai TRƯỚC '/users/:id', không thì Nest khớp 'banks'
  // vào tham số :id và route này không bao giờ được gọi tới.
  @Get(':id')
  @SwaggerDoc({
    summary: 'Get a public user profile',
    responseType: PublicUserResponseDto,
    params: [USER_ID_PARAM]
  })
  getPublicProfile(@Param('id') id: string) {
    return this.usersService.getPublicProfile(id);
  }
}
