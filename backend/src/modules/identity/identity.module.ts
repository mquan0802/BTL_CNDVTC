import { Module } from '@nestjs/common';
import { JwtModule } from '@nestjs/jwt';
import { TypeOrmModule } from '@nestjs/typeorm';
import { UserEntity } from '../auth/entities/user.entity';
import { IdentityVerificationEntity } from './entities/identity-verification.entity';
import { IdentityController } from './identity.controller';
import { IdentityService } from './identity.service';
import { EKYC_PROVIDER } from './providers/ekyc-provider.interface';
import { MockEkycProvider } from './providers/mock-ekyc.provider';

@Module({
  // Khoá ký step-up token truyền theo từng lần gọi (suy từ IDENTITY_MASTER_KEY), không dùng khoá JWT đăng nhập.
  imports: [TypeOrmModule.forFeature([UserEntity, IdentityVerificationEntity]), JwtModule.register({})],
  controllers: [IdentityController],
  // Thêm adapter thật thì chọn theo env.identity.provider ở đây.
  providers: [IdentityService, { provide: EKYC_PROVIDER, useClass: MockEkycProvider }],
  exports: [IdentityService]
})
export class IdentityModule {}
