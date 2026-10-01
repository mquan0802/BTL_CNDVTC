import { HttpStatus, Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { QueryFailedError, Repository } from 'typeorm';
import { Transactional } from 'typeorm-transactional';
import { BusinessException } from 'src/common/exceptions/business.exception';
import { parseMoney } from 'src/common/money';
import { BalancesService } from 'src/modules/balances/balances.service';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupsService } from 'src/modules/groups/groups.service';
import { LedgerTargetType } from 'src/modules/ledger/constants/ledger-target-type.constant';
import { LedgerEntryType } from 'src/modules/ledger/enums/ledger-entry-type.enum';
import { LedgerService } from 'src/modules/ledger/ledger.service';
import { SettlementErrorCode } from './constants/settlement-error-code.constant';
import { CreateSettlementDto } from './dto/create-settlement.dto';
import { SettlementEntity } from './entities/settlement.entity';
import { maxPayableAmount } from './settlement-rules';

type CreateKind = 'manual' | 'request';

@Injectable()
export class SettlementsService {
  constructor(
    @InjectRepository(SettlementEntity) private readonly repo: Repository<SettlementEntity>,
    private readonly groupsService: GroupsService,
    private readonly balancesService: BalancesService,
    private readonly ledgerService: LedgerService
  ) {}

  /** Người trả bấm "Tôi đã chuyển" — tạo thẳng dòng AWAITING_CONFIRMATION. */
  @Transactional()
  createManual(membership: GroupMemberEntity, dto: CreateSettlementDto): Promise<SettlementEntity> {
    return this.create(membership, dto, 'manual');
  }

  /** Chủ nợ tạo yêu cầu thanh toán — dòng PENDING, đối phương là người nợ. */
  @Transactional()
  createRequest(membership: GroupMemberEntity, dto: CreateSettlementDto): Promise<SettlementEntity> {
    return this.create(membership, dto, 'request');
  }

  private async create(
    membership: GroupMemberEntity,
    dto: CreateSettlementDto,
    kind: CreateKind
  ): Promise<SettlementEntity> {
    const { groupId } = membership;
    await this.groupsService.assertGroupWritable(groupId);

    const amount = this.parsePositiveAmount(dto.amount);
    await this.assertCounterparty(membership, dto.toMemberId);

    const payerMemberId = kind === 'manual' ? membership.id : dto.toMemberId;
    const payeeMemberId = kind === 'manual' ? dto.toMemberId : membership.id;

    if (kind === 'request') {
      await this.assertNoPendingRequest(groupId, payerMemberId, payeeMemberId);
    }
    await this.assertWithinLimit(groupId, payerMemberId, payeeMemberId, amount);

    const saved = await this.saveNewSettlement(
      this.repo.create({
        groupId,
        payerMemberId,
        payeeMemberId,
        amount: dto.amount,
        paymentMethod: 'MANUAL',
        status: kind === 'manual' ? 'AWAITING_CONFIRMATION' : 'PENDING',
        createdByMemberId: membership.id,
        confirmedAt: null
      })
    );

    this.ledgerService.appendAfterCommit({
      groupId,
      actorUserId: membership.userId,
      action: kind === 'manual' ? LedgerEntryType.SETTLEMENT_CREATED : LedgerEntryType.SETTLEMENT_REQUESTED,
      targetType: LedgerTargetType.SETTLEMENT,
      targetId: saved.id,
      afterData: this.toLedgerData(saved)
    });

    return saved;
  }

  /** DTO đã kiểm định dạng MoneyString; ở đây chặn thêm số 0. */
  private parsePositiveAmount(raw: string): bigint {
    const amount = parseMoney(raw);
    if (amount <= 0n) {
      throw new BusinessException(SettlementErrorCode.INVALID_SETTLEMENT_AMOUNT, 'Số tiền phải lớn hơn 0');
    }
    return amount;
  }

  private async assertCounterparty(membership: GroupMemberEntity, toMemberId: string): Promise<void> {
    if (toMemberId === membership.id) {
      throw new BusinessException(SettlementErrorCode.INVALID_COUNTERPARTY, 'Không thể tạo thanh toán cho chính mình');
    }
    const members = await this.groupsService.getActiveMembers(membership.groupId);
    if (!members.some((m) => m.id === toMemberId)) {
      throw new BusinessException(
        SettlementErrorCode.INVALID_COUNTERPARTY,
        'Người này không phải thành viên đang hoạt động của nhóm'
      );
    }
  }

  /** QT-18, lớp kiểm trước: báo lỗi rõ ràng. Lớp cuối là index UQ_settlements_pending_pair. */
  private async assertNoPendingRequest(groupId: string, memberA: string, memberB: string): Promise<void> {
    const existing = await this.repo.findOne({
      where: [
        { groupId, status: 'PENDING', payerMemberId: memberA, payeeMemberId: memberB },
        { groupId, status: 'PENDING', payerMemberId: memberB, payeeMemberId: memberA }
      ]
    });
    if (existing) {
      throw new BusinessException(
        SettlementErrorCode.PENDING_REQUEST_EXISTS,
        'Cặp thành viên này đang có một yêu cầu thanh toán chưa xử lý',
        HttpStatus.CONFLICT
      );
    }
  }

  /** QT-17: kiểm một lần lúc tạo, số dư lấy trực tiếp (không dùng bản đã pull). */
  private async assertWithinLimit(
    groupId: string,
    payerMemberId: string,
    payeeMemberId: string,
    amount: bigint
  ): Promise<void> {
    const balances = await this.balancesService.getBalances(groupId);
    const payerBalance = parseMoney(balances[payerMemberId] ?? '0', { allowNegative: true });
    const payeeBalance = parseMoney(balances[payeeMemberId] ?? '0', { allowNegative: true });
    const max = maxPayableAmount(payerBalance, payeeBalance);
    if (amount > max) {
      throw new BusinessException(
        SettlementErrorCode.AMOUNT_EXCEEDS_LIMIT,
        max === 0n
          ? 'Người trả đang không nợ nhóm khoản nào đối với người nhận này. Nếu có chi phí phát sinh, hãy tạo khoản chi mới.'
          : `Số tiền vượt mức tối đa có thể thanh toán (${max.toString()})`,
        HttpStatus.BAD_REQUEST,
        { max: max.toString() }
      );
    }
  }

  private async saveNewSettlement(entity: SettlementEntity): Promise<SettlementEntity> {
    try {
      return await this.repo.save(entity);
    } catch (error) {
      if (this.isUniqueViolation(error)) {
        throw new BusinessException(
          SettlementErrorCode.PENDING_REQUEST_EXISTS,
          'Cặp thành viên này đang có một yêu cầu thanh toán chưa xử lý',
          HttpStatus.CONFLICT
        );
      }
      throw error;
    }
  }

  private isUniqueViolation(error: unknown): boolean {
    return error instanceof QueryFailedError && (error.driverError as { code?: string } | undefined)?.code === '23505';
  }

  private toLedgerData(s: SettlementEntity): Record<string, unknown> {
    return {
      status: s.status,
      amount: s.amount,
      payerMemberId: s.payerMemberId,
      payeeMemberId: s.payeeMemberId,
      paymentMethod: s.paymentMethod
    };
  }
}
