import { Controller, Get, Param, ParseUUIDPipe, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { GroupMembershipGuard } from '../groups/guards/group-membership.guard';
import { GetLedgerQueryDto } from './dto/get-ledger-query.dto';
import { LedgerPageResponseDto } from './dto/ledger-entry-response.dto';
import { LedgerService } from './ledger.service';

/**
 * Controller nhật ký nhóm (G1-7).
 *
 * Ràng buộc QT-10:
 *  - Chỉ tồn tại phương thức GET → PATCH/DELETE/POST trả về 404 (NestJS mặc định).
 *  - Không có endpoint xóa bản ghi (kể cả chủ nhóm).
 *  - Mọi thành viên nhóm đều đọc được toàn bộ nhật ký.
 */
@ApiTags('ledger')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('groups')
export class LedgerController {
  constructor(private readonly ledgerService: LedgerService) { }

  /**
   * GET /groups/:id/ledger
   *
   * Trả về danh sách bản ghi nhật ký của nhóm (có phân trang).
   * Chỉ thành viên đang hoạt động mới truy cập được (GroupMembershipGuard).
   * Không phân biệt người tạo — mọi thành viên đọc được bản ghi của nhau.
   */
  @Get(':id/ledger')
  @UseGuards(GroupMembershipGuard)
  @SwaggerDoc({
    summary: 'Xem nhật ký nhóm (append-only, không có POST/PATCH/DELETE)',
    responseType: LedgerPageResponseDto,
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
  getGroupLedger(
    @Param('id', ParseUUIDPipe) groupId: string,
    @Query() query: GetLedgerQueryDto
  ): Promise<LedgerPageResponseDto> {
    const limit = query.limit ?? 20;
    const offset = query.offset ?? 0;
    return this.ledgerService.findAll(groupId, limit, offset);
  }
}
