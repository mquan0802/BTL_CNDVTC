import { Body, Controller, Delete, Get, Param, ParseUUIDPipe, Post, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { UserEntity } from '../auth/entities/user.entity';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { PublicUserResponseDto } from '../users/dto/user-response.dto';
import { UsersService } from '../users/users.service';
import { CreateFriendRequestDto } from './dto/create-friend-request.dto';
import {
  FriendDebtDetailDto,
  FriendDebtSummaryPageDto,
  FriendDebtSummaryQueryDto,
  FriendPaymentPageDto,
  FriendPaymentsQueryDto
} from './dto/friend-debt-summary.dto';
import { FriendRequestResponseDto, FriendResponseDto } from './dto/friend-response.dto';
import { FriendDebtService } from './friend-debt.service';
import { FriendshipsService } from './friendships.service';

@ApiTags('friends')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('friends')
export class FriendshipsController {
  constructor(
    private readonly friendshipsService: FriendshipsService,
    private readonly friendDebtService: FriendDebtService,
    private readonly usersService: UsersService
  ) {}

  @Get()
  @SwaggerDoc({ summary: 'Get the current user friend list', responseType: FriendResponseDto })
  async listFriends(@CurrentUser() user: UserEntity) {
    const friends = await this.friendshipsService.listFriends(user.id);
    return friends.map(({ friend, friendDate }) => ({ ...friend, friendDate }));
  }

  @Get('debt-summary')
  @SwaggerDoc({
    summary: 'Tổng nợ trực tiếp với bạn bè qua các nhóm',
    description:
      'netAmount tính từ gợi ý thanh toán của mọi nhóm chung (cả nhóm ẩn của Chi riêng), giống tab Chi riêng — trả theo gợi ý thì về 0. Cursor sắp theo friendId. Người có netAmount bằng 0 được lược bỏ.',
    responseType: FriendDebtSummaryPageDto,
    queryParams: [
      { name: 'cursor', required: false, type: 'string', format: 'uuid' },
      { name: 'limit', required: false, type: 'integer', minimum: 1, maximum: 100, example: 20 }
    ]
  })
  listDebtSummary(
    @CurrentUser() user: UserEntity,
    @Query() query: FriendDebtSummaryQueryDto
  ): Promise<FriendDebtSummaryPageDto> {
    return this.friendDebtService.list(user.id, query.limit, query.cursor);
  }

  @Get('payments')
  @SwaggerDoc({
    summary: 'Lịch sử thanh toán đã hoàn tất của mình (trả hoặc nhận), ở mọi nhóm và Chi riêng',
    description: 'Mới nhất trước. Phân trang bằng con trỏ: truyền nextCursor của trang trước.',
    responseType: FriendPaymentPageDto,
    queryParams: [
      { name: 'cursor', required: false, type: 'string' },
      { name: 'limit', required: false, type: 'integer', minimum: 1, maximum: 50, example: 20 }
    ]
  })
  listPayments(@CurrentUser() user: UserEntity, @Query() query: FriendPaymentsQueryDto): Promise<FriendPaymentPageDto> {
    return this.friendDebtService.listPayments(user.id, query.limit, query.cursor);
  }

  @Get(':userId/debt')
  @SwaggerDoc({
    summary: 'Nợ với một người bạn, tách theo từng nhóm chung (Chi riêng và nhóm thường)',
    description:
      'Mỗi nguồn là một nhóm có nợ khác 0 giữa hai người, kèm thanh toán đang mở (PENDING/AWAITING_CONFIRMATION) để trả bằng các API settlements sẵn có. Không phải bạn bè thì 403.',
    responseType: FriendDebtDetailDto
  })
  getDebtDetail(
    @CurrentUser() user: UserEntity,
    @Param('userId', ParseUUIDPipe) friendId: string
  ): Promise<FriendDebtDetailDto> {
    return this.friendDebtService.detail(user.id, friendId);
  }

  @Post(':userId/remind-debt')
  @SwaggerDoc({
    summary: 'Nhắc bạn bè trả khoản nợ trực tiếp',
    description: 'Chỉ nhắc bạn bè hiện tại đang nợ người gọi; tối đa một lần mỗi ngày cho mỗi cặp tài khoản.',
    status: 200
  })
  async remindDebt(
    @CurrentUser() user: UserEntity,
    @Param('userId', ParseUUIDPipe) friendId: string
  ): Promise<{ sent: true }> {
    await this.friendDebtService.remind(user.id, friendId);
    return { sent: true };
  }

  @Get('link/:userId')
  @SwaggerDoc({
    summary: 'Preview an account by its friend QR code / deep link before sending a request',
    responseType: PublicUserResponseDto
  })
  getFriendLinkPreview(@Param('userId') userId: string) {
    return this.friendshipsService.getFriendLinkPreview(userId);
  }

  @Post('requests')
  @SwaggerDoc({ summary: 'Send a friend request to another user', bodyType: CreateFriendRequestDto })
  sendRequest(@CurrentUser() user: UserEntity, @Body() dto: CreateFriendRequestDto) {
    return this.friendshipsService.sendRequest(user.id, dto.receiverId);
  }

  @Get('requests')
  @SwaggerDoc({
    summary: 'Get pending friend requests addressed to the current user',
    responseType: FriendRequestResponseDto
  })
  async listIncomingRequests(@CurrentUser() user: UserEntity) {
    const requests = await this.friendshipsService.listIncomingRequests(user.id);
    const senders = await this.usersService.findByIds(requests.map((request) => request.senderId));
    const senderById = new Map(senders.map((sender) => [sender.id, sender]));

    return requests.map((request) => ({
      id: request.id,
      sender: senderById.get(request.senderId),
      createdAt: request.createdAt
    }));
  }

  @Post('requests/:id/accept')
  @SwaggerDoc({ summary: 'Accept a pending friend request' })
  acceptRequest(@CurrentUser() user: UserEntity, @Param('id') requestId: string) {
    return this.friendshipsService.acceptRequest(user.id, requestId);
  }

  @Post('requests/:id/decline')
  @SwaggerDoc({ summary: 'Decline a pending friend request' })
  declineRequest(@CurrentUser() user: UserEntity, @Param('id') requestId: string) {
    return this.friendshipsService.declineRequest(user.id, requestId);
  }

  @Delete(':userId')
  @SwaggerDoc({ summary: 'Remove a friend silently — shared groups and balances are unaffected' })
  removeFriend(@CurrentUser() user: UserEntity, @Param('userId') otherUserId: string) {
    return this.friendshipsService.removeFriend(user.id, otherUserId);
  }
}
