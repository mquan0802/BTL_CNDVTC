import { Controller, Get, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { JwtAuthGuard } from 'src/modules/auth/guards/jwt-auth.guard';
import { CurrentMembership } from 'src/modules/groups/decorators/current-membership.decorator';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupMembershipGuard } from 'src/modules/groups/guards/group-membership.guard';
import { ChangesQueryDto } from './dto/changes-query.dto';
import { ChangesResponseDto } from './dto/changes-response.dto';
import { SyncService } from './sync.service';

@ApiTags('sync')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, GroupMembershipGuard)
@Controller('groups/:id/changes')
export class SyncController {
  constructor(private readonly syncService: SyncService) {}

  @Get()
  @SwaggerDoc({
    summary: 'Khoản chi và thanh toán đã thay đổi kể từ một revision (đồng bộ ngoại tuyến)',
    description:
      'Trả các dòng có revision > since, gồm cả khoản chi DELETED. Lưu `revision` trả về làm `since` cho lần sau; `hasMore = true` thì gọi tiếp ngay.',
    responseType: ChangesResponseDto,
    params: [
      {
        name: 'id',
        description: 'UUID của nhóm',
        type: 'string',
        format: 'uuid',
        example: '11111111-1111-4111-8111-111111111111'
      }
    ]
  })
  getChanges(@CurrentMembership() membership: GroupMemberEntity, @Query() query: ChangesQueryDto) {
    return this.syncService.getChanges(membership.groupId, query.since ?? 0, query.limit ?? 200);
  }
}
