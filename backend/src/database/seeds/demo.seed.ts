import './seed-env';
import 'reflect-metadata';
import { INestApplicationContext } from '@nestjs/common';
import { NestFactory } from '@nestjs/core';
import { getRepositoryToken } from '@nestjs/typeorm';
import * as bcrypt from 'bcrypt';
import { DataSource, Repository } from 'typeorm';
import { AppModule } from '../../app.module';
import { UserEntity } from '../../modules/auth/entities/user.entity';
import { CreateExpenseDto, CreateExpenseSplitDto } from '../../modules/expenses/dto/expense.dto';
import { SplitTypeDto } from '../../modules/expenses/dto/split-input.dto';
import { ExpensesService } from '../../modules/expenses/expenses.service';
import { GroupsService } from '../../modules/groups/groups.service';
import { BankRulesService } from '../../modules/payments/bank-rules.service';
import { ListenerDevicesService } from '../../modules/payments/listener-devices.service';
import { SettlementsService } from '../../modules/settlements/settlements.service';
import { VIETQR_BANK_CODES } from '../../modules/users/constants/vietqr-banks.constant';
import { UsersService } from '../../modules/users/users.service';
import { configureTransactionalContext } from '../transactional.config';
import { DEMO_BANK_PACKAGE, DEMO_DEVICE_LABEL, DEMO_PASSWORD, DEMO_WEBHOOK_GROUP } from './demo-constants';

/**
 * `npm run seed` — dữ liệu trình diễn cho bảy kịch bản demo (G4-6, xem docs/demo/).
 *
 * Chạy lại bao nhiêu lần cũng được: mỗi lần xóa MỌI nhóm do tài khoản demo (`@demo.test`) tạo rồi
 * dựng lại từ đầu. CHỈ đụng dữ liệu demo — chạy nhầm lên DB chung của nhóm cũng không mất dữ liệu
 * thật. Tài khoản demo được upsert: giữ nguyên id, và giữ tài khoản nhận tiền đã nhập trên app.
 * Tên nhóm cố ý không gắn tiền tố "Demo": ảnh đại diện nhóm lấy chữ cái đầu của tên.
 *
 * Khoản chi và thanh toán đi qua service thật (không chèn SQL tay), nên phần chia tiền, việc khóa
 * khoản chi và nhật ký nhóm giống hệt khi người dùng thao tác.
 */

type AccountKey = 'an' | 'binh' | 'chi' | 'dung' | 'ha' | 'khoa';

/** Đuôi `.test` là tên miền dành riêng cho thử nghiệm (RFC 2606) — không trùng email thật của ai. */
const ACCOUNTS: Record<AccountKey, { email: string; username: string }> = {
  an: { email: 'an@demo.test', username: 'Nguyễn Văn An' },
  binh: { email: 'binh@demo.test', username: 'Trần Thị Bình' },
  chi: { email: 'chi@demo.test', username: 'Lê Minh Chi' },
  dung: { email: 'dung@demo.test', username: 'Phạm Quốc Dũng' },
  ha: { email: 'ha@demo.test', username: 'Đỗ Thu Hà' },
  khoa: { email: 'khoa@demo.test', username: 'Vũ Đăng Khoa' }
};

interface SeededGroup {
  id: string;
  name: string;
  members: Partial<Record<AccountKey, string>>;
}

interface ExpenseSpec {
  title: string;
  amount: string;
  paidBy: AccountKey;
  daysAgo: number;
  split: (g: SeededGroup) => CreateExpenseSplitDto;
  description?: string;
}

function memberId(group: SeededGroup, key: AccountKey): string {
  const id = group.members[key];
  if (!id) throw new Error(`${key} không phải thành viên của "${group.name}"`);
  return id;
}

function byMember<T>(group: SeededGroup, entries: Partial<Record<AccountKey, T>>): Record<string, T> {
  return Object.fromEntries(Object.entries(entries).map(([key, value]) => [memberId(group, key as AccountKey), value]));
}

const equal =
  (...keys: AccountKey[]) =>
  (g: SeededGroup): CreateExpenseSplitDto => ({
    kind: SplitTypeDto.EQUAL,
    participants: keys.map((k) => memberId(g, k))
  });
const exact =
  (amounts: Partial<Record<AccountKey, string>>) =>
  (g: SeededGroup): CreateExpenseSplitDto => ({ kind: SplitTypeDto.EXACT, amounts: byMember(g, amounts) });
const percentage =
  (percents: Partial<Record<AccountKey, number>>) =>
  (g: SeededGroup): CreateExpenseSplitDto => ({ kind: SplitTypeDto.PERCENTAGE, percents: byMember(g, percents) });
/**
 * Kiểu SHARE: người được liệt kê chịu đúng số tiền ghi; phần dư cộng về người trả NẾU người trả có
 * trong danh sách, không thì về người đầu danh sách (`applyRemainder` trong common/money).
 */
const share =
  (shares: Partial<Record<AccountKey, string>>) =>
  (g: SeededGroup): CreateExpenseSplitDto => ({ kind: SplitTypeDto.SHARE, shares: byMember(g, shares) });

function daysAgo(days: number, hour = 12): string {
  const d = new Date();
  d.setDate(d.getDate() - days);
  d.setHours(hour, 0, 0, 0);
  return d.toISOString();
}

class DemoSeeder {
  private readonly users = {} as Record<AccountKey, UserEntity>;
  private readonly groupsService: GroupsService;
  private readonly expensesService: ExpensesService;
  private readonly settlementsService: SettlementsService;
  private readonly ds: DataSource;

  constructor(private readonly app: INestApplicationContext) {
    this.groupsService = app.get(GroupsService);
    this.expensesService = app.get(ExpensesService);
    this.settlementsService = app.get(SettlementsService);
    this.ds = app.get(DataSource);
  }

  async run(): Promise<SeededGroup[]> {
    await this.upsertAccounts();
    await this.removePreviousDemoData();
    await this.ensureDemoBankRule();
    await this.applyPayeeBankAccountFromEnv();

    const groups = [
      await this.scenario1(),
      await this.scenario2(),
      await this.scenario3('Thanh toán QR — đủ tiền'),
      await this.scenario3('Thanh toán QR — chuyển thiếu'),
      await this.scenario4(),
      await this.scenario5(),
      await this.scenario6(),
      await this.scenario7()
    ];
    await this.waitForLedger(groups.map((g) => g.id));
    return groups;
  }

  // ─── Tài khoản ──────────────────────────────────────────────────────────────

  private async upsertAccounts(): Promise<void> {
    const repo = this.app.get<Repository<UserEntity>>(getRepositoryToken(UserEntity));
    const passwordHash = await bcrypt.hash(DEMO_PASSWORD, 10);

    for (const [key, account] of Object.entries(ACCOUNTS) as [AccountKey, (typeof ACCOUNTS)[AccountKey]][]) {
      const existing = await repo.findOne({ where: { email: account.email } });
      const user = existing ?? repo.create({ email: account.email, googleId: null, avatarUrl: null });
      // Không đụng tài khoản nhận tiền: người diễn có thể đã nhập số tài khoản thật trên app.
      Object.assign(user, { username: account.username, passwordHash, status: 'ACTIVE' as const });
      this.users[key] = await repo.save(user);
    }
  }

  /**
   * Kịch bản 3 và 6 chuyển tiền thật vào tài khoản của Bình. Có thể nhập trên app (Hồ sơ → Tài khoản
   * nhận tiền), hoặc đặt ba biến môi trường này trước khi chạy seed.
   */
  private async applyPayeeBankAccountFromEnv(): Promise<void> {
    const bankCode = process.env.DEMO_PAYEE_BANK_CODE;
    const accountNumber = process.env.DEMO_PAYEE_ACCOUNT_NO;
    const accountName = process.env.DEMO_PAYEE_ACCOUNT_NAME;
    if (!bankCode && !accountNumber && !accountName) return;
    if (!bankCode || !accountNumber || !accountName) {
      throw new Error('Cần đủ cả DEMO_PAYEE_BANK_CODE, DEMO_PAYEE_ACCOUNT_NO và DEMO_PAYEE_ACCOUNT_NAME');
    }
    if (!VIETQR_BANK_CODES.includes(bankCode)) {
      throw new Error(`DEMO_PAYEE_BANK_CODE phải là một trong: ${VIETQR_BANK_CODES.join(', ')}`);
    }
    await this.app.get(UsersService).upsertPayoutAccount(this.users.binh.id, { bankCode, accountNumber, accountName });
  }

  // ─── Dọn dữ liệu demo cũ ────────────────────────────────────────────────────

  /**
   * Khóa ngoại để RESTRICT nên xóa từ lá lên gốc. Nhật ký vốn bất biến với người dùng; ở đây xóa vì
   * đây là dữ liệu dựng để diễn, cả nhóm demo bị dựng lại từ đầu.
   */
  private async removePreviousDemoData(): Promise<void> {
    const userIds = Object.values(this.users).map((u) => u.id);

    await this.ds.transaction(async (m) => {
      const groupRows = await m.query<{ id: string }[]>(`SELECT id FROM groups WHERE created_by = ANY($1)`, [userIds]);
      const deviceRows = await m.query<{ id: string }[]>(
        `SELECT id FROM listener_devices WHERE user_id = ANY($1) AND label = $2`,
        [userIds, DEMO_DEVICE_LABEL]
      );
      const groupIds = groupRows.map((r) => r.id);
      const deviceIds = deviceRows.map((r) => r.id);

      await m.query(
        `DELETE FROM webhook_events
         WHERE raw_payload ->> 'deviceId' = ANY($2)
            OR ref_code IN (SELECT pi.ref_code FROM payment_intents pi
                            JOIN settlements s ON s.id = pi.settlement_id WHERE s.group_id = ANY($1))`,
        [groupIds, deviceIds]
      );
      await m.query(`DELETE FROM listener_devices WHERE id = ANY($1)`, [deviceIds]);
      if (groupIds.length === 0) return;

      await m.query(
        `DELETE FROM payment_intents WHERE settlement_id IN (SELECT id FROM settlements WHERE group_id = ANY($1))`,
        [groupIds]
      );
      await m.query(`DELETE FROM settlements WHERE group_id = ANY($1)`, [groupIds]);
      // Không có khóa ngoại, nhưng để lại thì thành khóa chống trùng trỏ vào khoản chi đã mất.
      await m.query(
        `DELETE FROM idempotency_keys WHERE target_id IN (SELECT id FROM expenses WHERE group_id = ANY($1))`,
        [groupIds]
      );
      await m.query(
        `DELETE FROM expense_shares WHERE expense_id IN (SELECT id FROM expenses WHERE group_id = ANY($1))`,
        [groupIds]
      );
      for (const table of [
        'expenses',
        'expense_categories',
        'recurring_rules',
        'group_invites',
        'group_join_requests',
        'ledger_entries',
        'group_members'
      ]) {
        await m.query(`DELETE FROM ${table} WHERE group_id = ANY($1)`, [groupIds]);
      }
      await m.query(`DELETE FROM groups WHERE id = ANY($1)`, [groupIds]);
    });
  }

  /** Quy tắc cho gói ngân hàng giả lập — chỉ `npm run demo:webhook` gửi thông báo của gói này. */
  private async ensureDemoBankRule(): Promise<void> {
    const service = this.app.get(BankRulesService);
    const rules = await service.listAll();
    if (rules.some((r) => r.packageName === DEMO_BANK_PACKAGE)) return;

    await service.create({
      code: 'DEMO_PUSH',
      label: 'Ngân hàng giả lập (chỉ dùng cho kịch bản 4)',
      channel: 'PUSH',
      packageName: DEMO_BANK_PACKAGE,
      creditAmountPattern: String.raw`\+([\d.,]+)\s*VND`,
      debitAmountPattern: String.raw`-([\d.,]+)\s*VND`,
      sampleText: 'TK 0000000000|GD: +2,000VND|SD: 5,230,000VND|ND: BTL7K3M4X chuyen tien',
      debitSampleText: 'TK 0000000000|GD: -2,000VND|SD: 1,000,000VND|ND: BTL7K3M4X chuyen tien'
    });
  }

  // ─── Các nhóm theo kịch bản ─────────────────────────────────────────────────

  /** Kịch bản 1: đủ 4 kiểu chia, số dư cuối An +195k, Bình +925k, Chi −355k, Dũng −765k. */
  private async scenario1(): Promise<SeededGroup> {
    const g = await this.createGroup('Đà Lạt 4 ngày', 'an', ['binh', 'chi', 'dung']);
    await this.addExpenses(g, [
      {
        title: 'Vé xe giường nằm Hà Nội – Đà Lạt',
        amount: '1600000',
        paidBy: 'an',
        daysAgo: 12,
        split: equal('an', 'binh', 'chi', 'dung'),
        description: 'Chia đều 4 người'
      },
      {
        title: 'Homestay 3 đêm',
        amount: '2400000',
        paidBy: 'binh',
        daysAgo: 12,
        split: percentage({ an: 30, binh: 30, chi: 20, dung: 20 }),
        description: 'An và Bình ở phòng đôi nên chịu 30%, Chi và Dũng phòng ghép chịu 20%'
      },
      {
        title: 'Lẩu gà lá é',
        amount: '960000',
        paidBy: 'chi',
        daysAgo: 11,
        split: exact({ an: '300000', binh: '260000', chi: '200000', dung: '200000' }),
        description: 'Mỗi người gọi thêm món riêng nên chia theo số tiền cụ thể'
      },
      {
        title: 'Thuê xe máy 2 ngày',
        amount: '600000',
        paidBy: 'dung',
        daysAgo: 11,
        split: equal('an', 'binh', 'dung'),
        description: 'Chi không đi xe máy nên không chịu'
      },
      {
        title: 'Vé tham quan Langbiang',
        amount: '450000',
        paidBy: 'an',
        daysAgo: 10,
        split: share({ an: '100000', binh: '150000', chi: '150000' }),
        description:
          'Dũng ở lại homestay. Mỗi suất 150.000; An ghi suất của mình 100.000, phần dư 50.000 tự cộng về người trả'
      },
      {
        title: 'Cà phê và bánh tráng nướng',
        amount: '340000',
        paidBy: 'binh',
        daysAgo: 10,
        split: equal('an', 'binh', 'chi', 'dung')
      }
    ]);
    return g;
  }

  /** Kịch bản 2: chỉ dựng nhóm và khoản chi thường — quy tắc định kỳ chờ G3-5 được merge vào main. */
  private async scenario2(): Promise<SeededGroup> {
    const g = await this.createGroup('Phòng trọ 302', 'chi', ['dung', 'ha']);
    await this.addExpenses(g, [
      {
        title: 'Tiền nhà tháng 10',
        amount: '4500000',
        paidBy: 'chi',
        daysAgo: 30,
        split: equal('chi', 'dung', 'ha')
      },
      {
        title: 'Tiền điện tháng 9',
        amount: '612000',
        paidBy: 'dung',
        daysAgo: 25,
        split: equal('chi', 'dung', 'ha'),
        description: 'Số tiền thay đổi theo tháng — chính là lý do quy tắc định kỳ cần "xác nhận số tiền"'
      }
    ]);
    return g;
  }

  /** Kịch bản 3a/3b: An nợ Bình đúng 2.000 — nút Thanh toán trên app sẽ mở QR 2.000. */
  private async scenario3(name: string): Promise<SeededGroup> {
    const g = await this.createGroup(name, 'binh', ['an']);
    await this.addExpenses(g, [
      { title: 'Trà đá vỉa hè', amount: '4000', paidBy: 'binh', daysAgo: 1, split: equal('an', 'binh') }
    ]);
    return g;
  }

  /**
   * Kịch bản 4: Hà nợ Khoa 2.000 và đã mở một thanh toán PENDING; Khoa có một thiết bị lắng nghe
   * giả lập. Không có tiền thật — Khoa dùng số tài khoản giả, `npm run demo:webhook` đóng vai máy.
   */
  private async scenario4(): Promise<SeededGroup> {
    await this.app.get(UsersService).upsertPayoutAccount(this.users.khoa.id, {
      bankCode: 'MB',
      accountNumber: '0000000000',
      accountName: 'VU DANG KHOA DEMO'
    });
    const g = await this.createGroup(DEMO_WEBHOOK_GROUP, 'khoa', ['ha']);
    await this.addExpenses(g, [
      { title: 'Bánh mì sáng', amount: '4000', paidBy: 'khoa', daysAgo: 1, split: equal('ha', 'khoa') }
    ]);
    const ha = await this.membership(g, 'ha');
    await this.settlementsService.createSelfPay(ha, { toMemberId: memberId(g, 'khoa'), amount: '2000' });
    await this.app.get(ListenerDevicesService).register(this.users.khoa.id, DEMO_DEVICE_LABEL);
    return g;
  }

  /**
   * Kịch bản 5: một thanh toán đã hoàn tất nên mọi khoản chi chuyển LOCKED. "Mua nước uống" cố ý
   * nhập thừa 20.000 (đúng ra 100.000) để demo sửa sai bằng khoản chi bù.
   */
  private async scenario5(): Promise<SeededGroup> {
    const g = await this.createGroup('Liên hoan cuối kỳ', 'an', ['chi']);
    await this.addExpenses(g, [
      { title: 'Thuê phòng karaoke', amount: '400000', paidBy: 'an', daysAgo: 6, split: equal('an', 'chi') },
      {
        title: 'Mua nước uống',
        amount: '120000',
        paidBy: 'an',
        daysAgo: 6,
        split: equal('an', 'chi'),
        description: 'Hóa đơn thật là 100.000'
      }
    ]);
    const chi = await this.membership(g, 'chi');
    const settlement = await this.settlementsService.createManual(chi, {
      toMemberId: memberId(g, 'an'),
      amount: '260000'
    });
    await this.settlementsService.confirm(settlement.id, this.users.an.id);
    return g;
  }

  /** Kịch bản 6 (đặc tả Mục 13): Bình trả 90.000 chia đều, An và Chi mỗi người nợ Bình 30.000. */
  private async scenario6(): Promise<SeededGroup> {
    const g = await this.createGroup('Ăn trưa 3 người', 'binh', ['an', 'chi']);
    await this.addExpenses(g, [
      { title: 'Cơm tấm trưa thứ Sáu', amount: '90000', paidBy: 'binh', daysAgo: 1, split: equal('an', 'binh', 'chi') }
    ]);
    return g;
  }

  /** Kịch bản 7: nhóm có sẵn dữ liệu để app tải về một lần trước khi bật chế độ máy bay. */
  private async scenario7(): Promise<SeededGroup> {
    const g = await this.createGroup('Đi chợ cuối tuần', 'an', ['binh', 'chi']);
    await this.addExpenses(g, [
      { title: 'Rau củ chợ sáng', amount: '150000', paidBy: 'an', daysAgo: 2, split: equal('an', 'binh', 'chi') },
      { title: 'Thịt và cá', amount: '330000', paidBy: 'binh', daysAgo: 2, split: equal('an', 'binh', 'chi') }
    ]);
    return g;
  }

  // ─── Tiện ích ───────────────────────────────────────────────────────────────

  private async createGroup(name: string, owner: AccountKey, others: AccountKey[]): Promise<SeededGroup> {
    const detail = await this.groupsService.createGroup(this.users[owner].id, { name });
    const group: SeededGroup = { id: detail.id, name, members: {} };
    group.members[owner] = detail.members.find((m) => m.userId === this.users[owner].id)?.id;
    for (const key of others) {
      const added = await this.groupsService.addMember(detail.id, this.users[key].id, this.users[owner].id);
      group.members[key] = added.id;
    }
    return group;
  }

  private async addExpenses(group: SeededGroup, specs: ExpenseSpec[]): Promise<void> {
    for (const spec of specs) {
      const dto: CreateExpenseDto = {
        title: spec.title,
        description: spec.description,
        amount: spec.amount,
        paidByMemberId: memberId(group, spec.paidBy),
        spentAt: daysAgo(spec.daysAgo),
        split: spec.split(group)
      };
      await this.expensesService.createExpense(group.id, this.users[spec.paidBy].id, dto);
    }
  }

  private async membership(group: SeededGroup, key: AccountKey) {
    const m = await this.groupsService.getMembership(group.id, this.users[key].id);
    if (!m) throw new Error(`${key} không phải thành viên của "${group.name}"`);
    return m;
  }

  /** Nhật ký ghi sau commit, không chờ được trực tiếp — đợi tới khi số dòng ngừng tăng rồi mới đóng app. */
  private async waitForLedger(groupIds: string[]): Promise<void> {
    let previous = -1;
    for (let i = 0; i < 50; i++) {
      const [{ count }] = await this.ds.query<{ count: string }[]>(
        `SELECT COUNT(*) AS count FROM ledger_entries WHERE group_id = ANY($1)`,
        [groupIds]
      );
      if (Number(count) === previous) return;
      previous = Number(count);
      await new Promise((resolve) => setTimeout(resolve, 300));
    }
  }

  printSummary(groups: SeededGroup[]): void {
    const db = this.ds.options as { host?: string; url?: string; database?: string };
    console.log(`\nĐã dựng dữ liệu demo trên ${db.url ? 'DATABASE_URL' : `${db.host}/${db.database}`}\n`);
    console.log(`Tài khoản (mật khẩu chung: ${DEMO_PASSWORD})`);
    for (const [key, account] of Object.entries(ACCOUNTS)) {
      console.log(`  ${key.padEnd(5)} ${account.email.padEnd(16)} ${account.username}`);
    }
    console.log('\nNhóm');
    for (const g of groups) console.log(`  ${g.name}`);
    if (!this.users.binh.bankAccountNo && !process.env.DEMO_PAYEE_ACCOUNT_NO) {
      console.log('\n⚠ Bình chưa có tài khoản nhận tiền — kịch bản 3 và 6 không tạo được QR.');
      console.log('  Nhập trên app (Hồ sơ → Tài khoản nhận tiền) hoặc đặt DEMO_PAYEE_* rồi chạy lại seed.');
    }
  }
}

async function main(): Promise<void> {
  configureTransactionalContext();
  const app = await NestFactory.createApplicationContext(AppModule, { logger: ['error', 'warn'] });
  try {
    const seeder = new DemoSeeder(app);
    const groups = await seeder.run();
    seeder.printSummary(groups);
  } finally {
    await app.close();
  }
}

main().catch((error: unknown) => {
  console.error('Seed demo thất bại:', error);
  process.exit(1);
});
