import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { UserEntity } from '../auth/entities/user.entity';
import { IdentityVerificationEntity } from './entities/identity-verification.entity';
import { IdentityController } from './identity.controller';
import { IdentityService } from './identity.service';
import { EKYC_PROVIDER } from './providers/ekyc-provider.interface';
import { MockEkycProvider } from './providers/mock-ekyc.provider';

@Module({
  imports: [TypeOrmModule.forFeature([UserEntity, IdentityVerificationEntity])],
  controllers: [IdentityController],
  // Thêm adapter thật thì chọn theo env.identity.provider ở đây.
  providers: [IdentityService, { provide: EKYC_PROVIDER, useClass: MockEkycProvider }],
  exports: [IdentityService]
})
export class IdentityModule {}
