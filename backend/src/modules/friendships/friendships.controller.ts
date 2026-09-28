import { Body, Controller, Delete, Get, Param, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { UserEntity } from '../auth/entities/user.entity';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { PublicUserResponseDto } from '../users/dto/user-response.dto';
import { UsersService } from '../users/users.service';
import { CreateFriendRequestDto } from './dto/create-friend-request.dto';
import { FriendRequestResponseDto, FriendResponseDto } from './dto/friend-response.dto';
import { FriendshipsService } from './friendships.service';

@ApiTags('friends')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('friends')
export class FriendshipsController {
  constructor(
    private readonly friendshipsService: FriendshipsService,
    private readonly usersService: UsersService
  ) {}

  @Get()
  @SwaggerDoc({ summary: 'Get the current user friend list', responseType: FriendResponseDto })
  async listFriends(@CurrentUser() user: UserEntity) {
    const friends = await this.friendshipsService.listFriends(user.id);
    return friends.map(({ friend, friendDate }) => ({ ...friend, friendDate }));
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
