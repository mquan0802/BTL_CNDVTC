import { Injectable, Logger, NotFoundException, UnauthorizedException } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { Cron } from '@nestjs/schedule';
import { InjectRepository } from '@nestjs/typeorm';
import * as bcrypt from 'bcrypt';
import { createHash, randomBytes } from 'crypto';
import { OAuth2Client } from 'google-auth-library';
import { IsNull, LessThan, Not, Repository } from 'typeorm';
import { Transactional } from 'typeorm-transactional';
import { env } from 'src/config/env';
import { RefreshTokenEntity } from './entities/refresh-token.entity';
import { UserEntity } from './entities/user.entity';
import { JwtPayload } from './strategies/jwt.strategy';
import { RefreshJwtPayload } from './strategies/jwt-refresh.strategy';

/** Token vừa bị xoay vẫn đổi được trong khoảng này — phòng phản hồi /auth/refresh bị mất trên đường về. */
const REFRESH_GRACE_MS = 60_000;

@Injectable()
export class AuthService {
  private readonly googleClient: OAuth2Client;
  private readonly logger = new Logger(AuthService.name);

  constructor(
    private readonly jwtService: JwtService,
    @InjectRepository(UserEntity)
    private readonly userRepo: Repository<UserEntity>,
    @InjectRepository(RefreshTokenEntity)
    private readonly refreshTokenRepo: Repository<RefreshTokenEntity>
  ) {
    this.googleClient = new OAuth2Client(env.auth.google.clientId);
  }

  // ─── Google Sign-In ────────────────────────────────────────────────────────

  @Transactional()
  async googleSignIn(idToken: string) {
    const googleUser = await this.verifyGoogleToken(idToken);

    let user = await this.userRepo.findOne({ where: { googleId: googleUser.sub } });

    if (!user) {
      // Kiểm tra email đã tồn tại chưa (người dùng cũ đổi sang Google)
      user = await this.userRepo.findOne({ where: { email: googleUser.email } });
      if (user) {
        user.googleId = googleUser.sub;
        user.avatarUrl = user.avatarUrl ?? googleUser.picture ?? null;
        user = await this.userRepo.save(user);
      } else {
        user = await this.userRepo.save(
          this.userRepo.create({
            email: googleUser.email,
            googleId: googleUser.sub,
            username: googleUser.name ?? googleUser.email.split('@')[0],
            avatarUrl: googleUser.picture ?? null
          })
        );
      }
    } else if (googleUser.picture && !user.avatarUrl) {
      // Chỉ lấy ảnh Google khi chưa có ảnh — không đè ảnh người dùng tự chọn.
      user.avatarUrl = googleUser.picture;
      user = await this.userRepo.save(user);
    }

    this.assertActive(user);
    return this.issueTokens(user);
  }

  // ─── Demo Sign-In ──────────────────────────────────────────────────────────

  async demoSignIn(email: string, password: string) {
    const user = await this.userRepo.findOne({ where: { email } });

    if (!user || !user.passwordHash) {
      throw new UnauthorizedException('Email hoặc mật khẩu không đúng');
    }

    this.assertActive(user);

    const valid = await bcrypt.compare(password, user.passwordHash);
    if (!valid) {
      throw new UnauthorizedException('Email hoặc mật khẩu không đúng');
    }

    return this.issueTokens(user);
  }

  // ─── Refresh Token ─────────────────────────────────────────────────────────

  /**
   * Kiểm tra revocation trong DB rồi xoay vòng token.
   * Chữ ký và expiry đã được JwtRefreshStrategy verify trước — không decode lại.
   *
   * @param rawRefreshToken  token thô từ body — dùng để hash và tìm bản ghi trong DB
   * @param payload          đã validate bởi JwtRefreshStrategy, gắn vào req.user
   */
  @Transactional()
  async refresh(rawRefreshToken: string, payload: RefreshJwtPayload) {
    const hash = this.hashToken(rawRefreshToken);
    const user = await this.userRepo.findOne({
      where: { id: payload.sub },
      lock: { mode: 'pessimistic_write' }
    });
    if (!user) {
      throw new UnauthorizedException('Refresh token không hợp lệ');
    }

    this.assertActive(user);

    const stored = await this.refreshTokenRepo.findOne({
      where: { tokenHash: hash },
      lock: { mode: 'pessimistic_write' }
    });

    // Chỉ rotation còn đặt revokedAt (đăng xuất / khoá tài khoản XOÁ dòng). Token vừa bị xoay trong
    // REFRESH_GRACE_MS vẫn đổi được: phản hồi /auth/refresh lần trước có thể đã mất (Render ngủ dậy chậm hơn
    // timeout của app, 4G chập chờn) — không có cửa sổ này thì lần refresh kế tiếp 401 và người dùng bị đăng xuất.
    const inGrace = stored?.revokedAt != null && Date.now() - stored.revokedAt.getTime() <= REFRESH_GRACE_MS;
    if (!stored || (stored.revokedAt !== null && !inGrace) || stored.expiresAt < new Date()) {
      throw new UnauthorizedException('Refresh token đã hết hạn hoặc bị thu hồi');
    }

    // Extra guard: đảm bảo token trong DB thuộc đúng user trong payload
    if (stored.userId !== payload.sub) {
      throw new UnauthorizedException('Refresh token không hợp lệ');
    }

    // Rotation: thu hồi token cũ (lần đổi trong cửa sổ ân hạn giữ nguyên mốc cũ để cửa sổ không bị kéo dài)
    if (!inGrace) {
      stored.revokedAt = new Date();
      await this.refreshTokenRepo.save(stored);
    }

    return this.issueTokens(user);
  }

  @Transactional()
  async setAccountStatus(userId: string, status: UserEntity['status']): Promise<void> {
    const user = await this.userRepo.findOne({
      where: { id: userId },
      lock: { mode: 'pessimistic_write' }
    });
    if (!user) {
      throw new NotFoundException('Không tìm thấy tài khoản');
    }

    user.status = status;
    await this.userRepo.save(user);

    if (status === 'LOCKED') {
      // Xoá (không đặt revokedAt) để cửa sổ ân hạn của rotation không cứu được token nào. Xoá cả device_tokens để
      // tài khoản bị khoá không còn nhận push.
      await this.refreshTokenRepo.delete({ userId });
      await this.userRepo.manager.query(`DELETE FROM device_tokens WHERE user_id = $1`, [userId]);
    }
  }

  // ─── Sign-Out ──────────────────────────────────────────────────────────────

  /**
   * Thu hồi một refresh token cụ thể (QT-14) — xoá dòng, cùng các token đã bị xoay của user này để chúng không
   * dùng được trong cửa sổ ân hạn.
   */
  @Transactional()
  async signOut(rawRefreshToken: string): Promise<void> {
    const hash = this.hashToken(rawRefreshToken);
    const stored = await this.refreshTokenRepo.findOne({ where: { tokenHash: hash } });
    if (!stored) return;
    await this.userRepo.findOne({
      where: { id: stored.userId },
      lock: { mode: 'pessimistic_write' }
    });
    await this.refreshTokenRepo.delete({ tokenHash: hash });
    await this.refreshTokenRepo.delete({ userId: stored.userId, revokedAt: Not(IsNull()) });
  }

  /** Thu hồi toàn bộ refresh token của user — đăng xuất mọi thiết bị (Mục 7.1). */
  @Transactional()
  async signOutAll(userId: string): Promise<void> {
    await this.userRepo.findOne({
      where: { id: userId },
      lock: { mode: 'pessimistic_write' }
    });
    await this.refreshTokenRepo.delete({ userId });
  }

  // ─── Helpers ───────────────────────────────────────────────────────────────

  private async verifyGoogleToken(idToken: string) {
    try {
      const ticket = await this.googleClient.verifyIdToken({
        idToken,
        audience: env.auth.google.clientId
      });
      const payload = ticket.getPayload();
      if (!payload?.sub || !payload.email) {
        throw new Error('Payload thiếu thông tin');
      }
      // Email chưa xác minh thì không được dùng để gộp vào tài khoản có sẵn cùng email.
      if (payload.email_verified === false) {
        throw new UnauthorizedException('Email tài khoản Google chưa được xác minh');
      }
      return { sub: payload.sub, email: payload.email, name: payload.name, picture: payload.picture };
    } catch (error) {
      // Ghi lý do thật của thư viện (sai audience, hết hạn, lệch giờ…) ở mức warn để lên Better Stack — 401 của bộ lọc
      // chung chỉ ở mức log nên không lên. Chỉ giữ phần trước dấu ":" đầu tiên: google-auth-library gắn nguyên JWT
      // hoặc payload (email, tên) vào sau dấu đó, vd. "Invalid token signature: <jwt>".
      const reason = (error instanceof Error ? error.message : String(error)).split(':')[0].trim();
      this.logger.warn(`Google ID Token bị từ chối: ${reason}`);
      throw error instanceof UnauthorizedException
        ? error
        : new UnauthorizedException('Google ID Token không hợp lệ hoặc đã hết hạn');
    }
  }

  private assertActive(user: UserEntity): void {
    if (user.status === 'LOCKED') {
      throw new UnauthorizedException('Tài khoản đã bị khóa');
    }
  }

  private async issueTokens(user: UserEntity) {
    const accessPayload: JwtPayload = { sub: user.id, email: user.email };
    // env.auth.jwt.accessExpiresIn có kiểu literal '15m' (as const)
    // nên khớp thẳng với StringValue của @nestjs/jwt — không cần cast
    const accessToken = this.jwtService.sign(accessPayload, {
      secret: env.auth.jwt.accessSecret,
      expiresIn: env.auth.jwt.accessExpiresIn
    });

    // Tạo refresh token: random bytes → sign JWT chứa tokenId → lưu hash
    const tokenId = randomBytes(32).toString('hex');
    const refreshPayload: RefreshJwtPayload = { sub: user.id, tokenId };
    const refreshToken = this.jwtService.sign(refreshPayload, {
      secret: env.auth.jwt.refreshSecret,
      expiresIn: env.auth.jwt.refreshExpiresInSeconds
    });

    const expiresAt = new Date(Date.now() + env.auth.jwt.refreshExpiresInSeconds * 1000);

    await this.refreshTokenRepo.save(
      this.refreshTokenRepo.create({
        userId: user.id,
        tokenHash: this.hashToken(refreshToken),
        expiresAt
      })
    );

    return {
      accessToken,
      refreshToken,
      user: {
        id: user.id,
        email: user.email,
        username: user.username,
        avatarUrl: user.avatarUrl
      }
    };
  }

  /** SHA-256 của token — không lưu token thô xuống DB. */
  private hashToken(token: string): string {
    return createHash('sha256').update(token).digest('hex');
  }

  /** Mỗi đêm xoá refresh token đã hết hạn (kể cả đã thu hồi — chúng cũng hết hạn sau 7 ngày). Không bao giờ ném. */
  @Cron('0 3 * * *', { name: 'purge-refresh-tokens', timeZone: 'Asia/Ho_Chi_Minh' })
  async purgeExpiredTokens(): Promise<void> {
    try {
      const { affected } = await this.refreshTokenRepo.delete({ expiresAt: LessThan(new Date()) });
      if (affected) this.logger.log(`Đã xoá ${affected} refresh token hết hạn`);
    } catch (error) {
      this.logger.error('Dọn refresh token hết hạn thất bại', error);
    }
  }
}
