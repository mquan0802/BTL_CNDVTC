import { randomUUID } from 'node:crypto';
import { config as loadEnv } from 'dotenv';
import { Provider, Type } from '@nestjs/common';
import { Test, TestingModule } from '@nestjs/testing';
import { ThrottlerModule } from '@nestjs/throttler';
import { getRepositoryToken, TypeOrmModule } from '@nestjs/typeorm';
import { DataSource, IsNull, Repository } from 'typeorm';
import { configureTransactionalContext, createTransactionalDataSource } from 'src/database/transactional.config';
import { AppSettingsEntity } from 'src/modules/admin/entities/app-settings.entity';
import { BalancesService } from 'src/modules/balances/balances.service';
import { SettlementBalanceViewEntity } from 'src/modules/balances/entities/settlement-view.entity';
import { ExpenseApprovalEntity } from 'src/modules/expenses/entities/expense-approval.entity';
import { ExpenseCategoryEntity } from 'src/modules/expenses/entities/expense-category.entity';
import { ExpenseShareEntity } from 'src/modules/expenses/entities/expense-share.entity';
import { ExpenseEntity } from 'src/modules/expenses/entities/expense.entity';
import { IdempotencyKeyEntity } from 'src/modules/expenses/entities/idempotency-key.entity';
import { FeedbackEntity } from 'src/modules/feedback/entities/feedback.entity';
import { UserEntity } from 'src/modules/auth/entities/user.entity';
import { CreateExpenseDto, ExpenseResponseDto } from 'src/modules/expenses/dto/expense.dto';
import { ExpensesService } from 'src/modules/expenses/expenses.service';
import { GroupMemberEntity } from 'src/modules/groups/entities/group-member.entity';
import { GroupEntity } from 'src/modules/groups/entities/group.entity';
import { FriendshipEntity } from 'src/modules/friendships/entities/friendship.entity';
import { FriendRequestEntity } from 'src/modules/friendships/entities/friend-request.entity';
import { GroupSettingsEntity } from 'src/modules/groups/entities/group-settings.entity';
import { GroupLabelEntity } from 'src/modules/groups/entities/group-label.entity';
import { GroupLabelMapEntity } from 'src/modules/groups/entities/group-label-map.entity';
import { GroupsService } from 'src/modules/groups/groups.service';
import { LabelsService } from 'src/modules/groups/labels.service';
import { ConsentEventEntity } from 'src/modules/credit-sharing/entities/consent-event.entity';
import { CreditShareConsentEntity } from 'src/modules/credit-sharing/entities/credit-share-consent.entity';
import { LenderEntity } from 'src/modules/credit-sharing/entities/lender.entity';
import { IdentityVerificationEntity } from 'src/modules/identity/entities/identity-verification.entity';
import { LedgerEntryEntity } from 'src/modules/ledger/entities/ledger-entry.entity';
import { LedgerService } from 'src/modules/ledger/ledger.service';
import { AnnouncementEntity } from 'src/modules/notifications/entities/announcement.entity';
import { DeviceTokenEntity } from 'src/modules/notifications/entities/device-token.entity';
import { NotificationChannelEntity } from 'src/modules/notifications/entities/notification-channel.entity';
import { NotificationDeliveryEntity } from 'src/modules/notifications/entities/notification-delivery.entity';
import { NotificationPreferenceEntity } from 'src/modules/notifications/entities/notification-preference.entity';
import { NotificationEntity } from 'src/modules/notifications/entities/notification.entity';
import { NotificationDispatcherService } from 'src/modules/notifications/notification-dispatcher.service';
import { NotificationsService } from 'src/modules/notifications/notifications.service';
import { BankRuleEntity } from 'src/modules/payments/entities/bank-rule.entity';
import { ListenerDeviceUserEntity } from 'src/modules/payments/entities/listener-device-user.entity';
import { ListenerDeviceEntity } from 'src/modules/payments/entities/listener-device.entity';
import { PaymentIntentEntity } from 'src/modules/payments/entities/payment-intent.entity';
import { WebhookEventEntity } from 'src/modules/payments/entities/webhook-event.entity';
import { DebtReminderSendEntity } from 'src/modules/recurring/entities/debt-reminder-send.entity';
import { PersonalDebtReminderEntity } from 'src/modules/recurring/entities/personal-debt-reminder.entity';
import { RecurringRuleEntity } from 'src/modules/recurring/entities/recurring-rule.entity';
import { RecurringRunEntity } from 'src/modules/recurring/entities/recurring-run.entity';
import { SettlementEntity } from 'src/modules/settlements/entities/settlement.entity';
import { SettlementsService } from 'src/modules/settlements/settlements.service';
import { UsersService } from 'src/modules/users/users.service';

loadEnv();

/**
 * Cùng DB mà `jest.integration.global-setup.js` vừa chạy migration lên: `DATABASE_URL` trong
 * `.env` nếu có (Neon của dự án — người dùng chọn chạy test trên DB thật, 2026-10-27), không thì
 * Postgres test trong Docker qua TEST_DB_*. Hai file phải chọn giống hệt nhau, lệch là test chạy
 * trên một DB trống trong khi migration đã lên DB kia.
 */
const TEST_DB = process.env.DATABASE_URL
  ? { url: process.env.DATABASE_URL, ssl: { rejectUnauthorized: false } }
  : {
      host: process.env.TEST_DB_HOST ?? 'localhost',
      port: parseInt(process.env.TEST_DB_PORT ?? '5433', 10),
      username: process.env.TEST_DB_USERNAME ?? 'postgres',
      password: process.env.TEST_DB_PASSWORD ?? 'postgres',
      database: process.env.TEST_DB_NAME ?? 'group_expense_test'
    };

const ENTITIES = [
  UserEntity,
  SettlementEntity,
  SettlementBalanceViewEntity,
  ExpenseEntity,
  ExpenseShareEntity,
  ExpenseApprovalEntity,
  ExpenseCategoryEntity,
  GroupMemberEntity,
  GroupEntity,
  FriendshipEntity,
  GroupSettingsEntity,
  FriendRequestEntity,
  GroupLabelEntity,
  GroupLabelMapEntity,
  LedgerEntryEntity,
  IdempotencyKeyEntity,
  PaymentIntentEntity,
  WebhookEventEntity,
  BankRuleEntity,
  ListenerDeviceEntity,
  ListenerDeviceUserEntity,
  NotificationChannelEntity,
  DeviceTokenEntity,
  NotificationPreferenceEntity,
  NotificationEntity,
  NotificationDeliveryEntity,
  AppSettingsEntity,
  FeedbackEntity,
  RecurringRuleEntity,
  RecurringRunEntity,
  DebtReminderSendEntity,
  PersonalDebtReminderEntity,
  AnnouncementEntity,
  IdentityVerificationEntity,
  LenderEntity,
  CreditShareConsentEntity,
  ConsentEventEntity
];

/** DataSource của module test gần nhất — `seedExpense` dùng để duyệt hộ, giữ nguyên chữ ký cho các chỗ gọi cũ. */
let seedDataSource: DataSource | undefined;

/** Mọi người đồng thuận (ghi thẳng SQL): test cũ cần khoản chi tính vào số dư ngay như trước ĐT-03. */
export async function approveAllForTest(ds: DataSource, expenseId: string): Promise<void> {
  await ds.query(
    `UPDATE expense_approvals SET decision = 'APPROVED', reason = NULL, decided_at = now() WHERE expense_id = $1`,
    [expenseId]
  );
  await ds.query(`UPDATE expenses SET status = 'ACTIVE' WHERE id = $1 AND status IN ('PENDING_APPROVAL', 'REJECTED')`, [
    expenseId
  ]);
}

/**
 * Dựng module Nest thật nối vào Postgres test: SettlementsService, ExpensesService,
 * BalancesService, LedgerService đều là bản thật. Chỉ GroupsService và UsersService
 * được thay bằng bản tối giản (GroupsService thật kéo theo cả cây module nhóm).
 */
export async function createIntegrationModule(opts?: {
  providers?: Provider[];
  controllers?: Type<unknown>[];
}): Promise<TestingModule> {
  configureTransactionalContext();

  const moduleRef = await Test.createTestingModule({
    imports: [
      TypeOrmModule.forRootAsync({
        useFactory: () => ({ type: 'postgres' as const, ...TEST_DB, entities: ENTITIES, synchronize: false }),
        dataSourceFactory: createTransactionalDataSource
      }),
      TypeOrmModule.forFeature(ENTITIES),
      // Controller có @UseGuards(ThrottlerGuard) (vd. cổng thông báo ngân hàng) cần module này; ở app nó do AuthModule nạp.
      ThrottlerModule.forRoot([{ ttl: 60_000, limit: 10 }])
    ],
    controllers: opts?.controllers ?? [],
    providers: [
      SettlementsService,
      ExpensesService,
      BalancesService,
      LedgerService,
      LabelsService,
      NotificationsService,
      // Dispatcher mặc định là bản "câm": các test nghiệp vụ không muốn thấy hàng đợi bị rút hết giữa chừng.
      // Test của dispatcher truyền bản thật qua `opts.providers` (provider khai sau thắng).
      { provide: NotificationDispatcherService, useValue: { drain: () => Promise.resolve() } },
      ...(opts?.providers ?? []),
      {
        provide: GroupsService,
        inject: [getRepositoryToken(GroupMemberEntity)],
        useFactory: (members: Repository<GroupMemberEntity>) => ({
          assertGroupWritable: () => Promise.resolve(),
          findGroupOrThrow: (id: string) => Promise.resolve({ id }),
          getMembership: (groupId: string, userId: string) =>
            members.findOne({ where: { groupId, userId, leftAt: IsNull() } }),
          getActiveMembers: (groupId: string) => members.find({ where: { groupId, leftAt: IsNull() } })
        })
      },
      {
        provide: UsersService,
        useValue: {
          findByIds: () => Promise.resolve([]),
          // Mọi người nhận đều có tài khoản hợp lệ, để luồng QR (tạo thanh toán, sinh mã) chạy được.
          getPayoutAccount: () =>
            Promise.resolve({ bankCode: 'MB', accountNumber: '0123456789', accountName: 'NGUYEN VAN TEST' })
        }
      }
    ]
  }).compile();

  seedDataSource = moduleRef.get(DataSource);
  return moduleRef;
}

export async function membershipOf(ds: DataSource, groupId: string, userId: string): Promise<GroupMemberEntity> {
  return ds.getRepository(GroupMemberEntity).findOneByOrFail({ groupId, userId });
}

/** Tạo user + nhóm + thành viên bằng SQL thô. Id ngẫu nhiên nên các test không đụng nhau. */
export async function seedGroup(
  ds: DataSource,
  memberCount = 3
): Promise<{ groupId: string; userIds: string[]; memberIds: string[] }> {
  const userIds: string[] = [];
  for (let i = 0; i < memberCount; i++) {
    const [row] = await ds.query<{ id: string }[]>(`INSERT INTO users (email, username) VALUES ($1, $2) RETURNING id`, [
      `u-${randomUUID()}@test.local`,
      `user${i}`
    ]);
    userIds.push(row.id);
  }
  const [group] = await ds.query<{ id: string }[]>(
    `INSERT INTO groups (name, created_by) VALUES ($1, $2) RETURNING id`,
    ['Nhóm test', userIds[0]]
  );
  const memberIds: string[] = [];
  for (const [i, userId] of userIds.entries()) {
    const [member] = await ds.query<{ id: string }[]>(
      `INSERT INTO group_members (group_id, user_id, role) VALUES ($1, $2, $3) RETURNING id`,
      [group.id, userId, i === 0 ? 'OWNER' : 'MEMBER']
    );
    memberIds.push(member.id);
  }
  return { groupId: group.id, userIds, memberIds };
}

/** Tạo khoản chi chia đều qua ExpensesService thật, rồi duyệt hộ mọi người (mặc định) để khoản chi tính vào số dư. */
export async function seedExpense(
  expenses: ExpensesService,
  p: { groupId: string; payerUserId: string; payerMemberId: string; participantMemberIds: string[]; amount: string },
  opts: { approve?: boolean } = {}
): Promise<ExpenseResponseDto> {
  const dto = {
    title: 'Chi test',
    amount: p.amount,
    paidByMemberId: p.payerMemberId,
    spentAt: new Date().toISOString(),
    split: { kind: 'EQUAL', participants: p.participantMemberIds }
  } as CreateExpenseDto;
  const created = await expenses.createExpense(p.groupId, p.payerUserId, dto);
  if (opts.approve === false || created.status === 'ACTIVE') return created;
  if (!seedDataSource) throw new Error('seedExpense cần createIntegrationModule() chạy trước');
  await approveAllForTest(seedDataSource, created.id);
  return { ...created, status: 'ACTIVE' };
}

/** Thử lại assertion tới khi qua hoặc hết giờ — dùng cho việc ghi nhật ký chạy sau commit. */
export async function eventually(assertion: () => Promise<void>, timeoutMs = 3000): Promise<void> {
  const deadline = Date.now() + timeoutMs;
  for (;;) {
    try {
      await assertion();
      return;
    } catch (error) {
      if (Date.now() >= deadline) throw error;
      await new Promise((resolve) => setTimeout(resolve, 100));
    }
  }
}

/**
 * Xoá nhóm và người dùng do test tạo — DB test là DB dùng chung, không được để rác (ngày 2026-11-14 đã phải
 * dọn hơn 20.000 user test). `ledger_entries` chỉ ghi thêm (trigger chặn xoá) nên giữ nguyên.
 */
export async function purgeSeeded(ds: DataSource, seeded: { groupIds: string[]; userIds: string[] }): Promise<void> {
  const { groupIds, userIds } = seeded;
  await ds.query(
    `DELETE FROM expense_approvals WHERE expense_id IN (SELECT id FROM expenses WHERE group_id = ANY($1::uuid[]))`,
    [groupIds]
  );
  await ds.query(
    `DELETE FROM expense_shares WHERE expense_id IN (SELECT id FROM expenses WHERE group_id = ANY($1::uuid[]))`,
    [groupIds]
  );
  await ds.query(`DELETE FROM expenses WHERE group_id = ANY($1::uuid[])`, [groupIds]);
  await ds.query(`DELETE FROM group_members WHERE group_id = ANY($1::uuid[])`, [groupIds]);
  await ds.query(`DELETE FROM groups WHERE id = ANY($1::uuid[])`, [groupIds]);
  await ds.query(`DELETE FROM users WHERE id = ANY($1::uuid[])`, [userIds]);
}
