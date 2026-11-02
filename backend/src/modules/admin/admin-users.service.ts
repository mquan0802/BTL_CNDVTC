import { HttpStatus, Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Brackets, Repository } from 'typeorm';
import { Transactional } from 'typeorm-transactional';
import { UserStatus } from 'src/common/constants';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { AuthService } from 'src/modules/auth/auth.service';
import { UserEntity } from 'src/modules/auth/entities/user.entity';
import { escapeLikePattern } from 'src/modules/expenses/search/expense-search.util';
import { pageByNewest } from './admin-pagination';
import { AdminListQueryDto } from './dto/admin-list-query.dto';
import { AdminUserDto, AdminUserPageDto } from './dto/admin-user.dto';
import { isAdminEmail } from './is-admin-email';

/**
 * Quản lý tài khoản (G2-7, Mục 7.10). Khóa và mở khóa là hai thao tác GHI duy nhất của admin
 * lên dữ liệu người dùng — và chỉ đổi `users.status`, không đụng bảng tài chính nào.
 */
@Injectable()
export class AdminUsersService {
  constructor(
    @InjectRepository(UserEntity)
    private readonly userRepo: Repository<UserEntity>,
    private readonly authService: AuthService
  ) {}

  async list(query: AdminListQueryDto): Promise<AdminUserPageDto> {
    const qb = this.userRepo.createQueryBuilder('u');

    if (query.q) {
      const pattern = `%${escapeLikePattern(query.q)}%`;
      qb.where(
        new Brackets((b) => {
          b.where('unaccent(u.username) ILIKE unaccent(:q)', { q: pattern }).orWhere('u.email ILIKE :q', {
            q: pattern
          });
        })
      );
    }

    const page = await pageByNewest(qb, 'u', 'users', query);
    return { items: page.rows.map((u) => this.toDto(u)), nextCursor: page.nextCursor };
  }

  /**
   * Đổi trạng thái và thu hồi refresh token trong cùng một giao dịch (G2-7.3): khóa mà token còn
   * sống thì người bị khóa vẫn xin được access token mới. Access token đang cầm thì JwtStrategy
   * chặn ngay ở request kế tiếp vì nó đọc lại `status` từ DB.
   *
   * Khóa lại tài khoản đã khóa không lỗi — vẫn thu hồi token, phòng khi có token cấp sót.
   */
  @Transactional()
  async lockUser(userId: string): Promise<AdminUserDto> {
    const user = await this.findOrThrow(userId);
    if (isAdminEmail(user.email)) {
      throw new BusinessException(
        'ADMIN_ACCOUNT_NOT_LOCKABLE',
        'Không thể khóa tài khoản quản trị viên',
        HttpStatus.CONFLICT
      );
    }

    user.status = UserStatus.LOCKED;
    const saved = await this.userRepo.save(user);
    await this.authService.signOutAll(saved.id);
    return this.toDto(saved);
  }

  /** Không khôi phục token đã thu hồi — người dùng đăng nhập lại từ đầu. */
  async unlockUser(userId: string): Promise<AdminUserDto> {
    const user = await this.findOrThrow(userId);
    user.status = UserStatus.ACTIVE;
    return this.toDto(await this.userRepo.save(user));
  }

  private async findOrThrow(userId: string): Promise<UserEntity> {
    const user = await this.userRepo.findOne({ where: { id: userId } });
    if (!user) {
      throw new NotFoundException('Không tìm thấy người dùng');
    }
    return user;
  }

  private toDto(user: UserEntity): AdminUserDto {
    return {
      id: user.id,
      email: user.email,
      username: user.username,
      avatarUrl: user.avatarUrl,
      status: user.status,
      isAdmin: isAdminEmail(user.email),
      createdAt: user.createdAt
    };
  }
}
