import { CanActivate, ExecutionContext, HttpStatus, Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import type { Request } from 'express';
import { Repository } from 'typeorm';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { sha256Hex } from './credit-sharing.logic';
import { LenderEntity } from './entities/lender.entity';

export type PartnerRequest = Request & { lender: LenderEntity };

/** Xác thực tổ chức tín dụng bằng header `X-Partner-Key`; DB chỉ giữ SHA-256 của khoá. */
@Injectable()
export class PartnerKeyGuard implements CanActivate {
  constructor(@InjectRepository(LenderEntity) private readonly lenderRepo: Repository<LenderEntity>) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const request = context.switchToHttp().getRequest<PartnerRequest>();
    const key = request.headers['x-partner-key'];
    const lender =
      typeof key === 'string' && key.length >= 32
        ? await this.lenderRepo.findOne({ where: { apiKeyHash: sha256Hex(key) } })
        : null;
    if (!lender) {
      throw new BusinessException('PARTNER_UNAUTHORIZED', 'Khoá đối tác không hợp lệ', HttpStatus.UNAUTHORIZED);
    }
    request.lender = lender;
    return true;
  }
}
