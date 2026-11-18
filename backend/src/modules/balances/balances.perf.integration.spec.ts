import { TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { createIntegrationModule, purgeSeeded } from 'src/test-support/integration-module';
import { BalancesService } from './balances.service';

/**
 * Đo hiệu năng tính số dư (spec nhóm ẩn Mục 7.6) trên Postgres THẬT, theo đúng cách đang chạy: mỗi nhóm một câu,
 * chạy song song. Dựng hàng triệu dòng nên chỉ chạy khi PERF=1, và nên chạy trên DB Docker:
 *
 *   npm run test:db:up
 *   DATABASE_URL= PERF=1 npm run test:integration -- balances.perf
 *
 * PERF_BG_GROUPS (mặc định 200) nhóm nền của người khác × 5.000 khoản × 3 phần chia — mặc định 1 triệu khoản,
 * 3 triệu phần chia — để bảng đủ nặng như production. Số đo KHÔNG gồm độ trễ mạng tới DB ở xa (in kèm RTT để cộng).
 */
const run = process.env.PERF === '1' ? describe : describe.skip;
const BG_GROUPS = Number(process.env.PERF_BG_GROUPS ?? 200);
const BG_EXPENSES_PER_GROUP = 5000;
const HISTORY_SIZES = [100, 1000, 10_000, 100_000];
const GROUP_COUNTS = [10, 50, 200, 1000];
const HOOK_TIMEOUT = 30 * 60_000;

run('BalancesService — hiệu năng tính số dư (Postgres thật)', () => {
  let moduleRef: TestingModule;
  let ds: DataSource;
  let balances: BalancesService;
  const seeded = { groupIds: [] as string[], userIds: [] as string[] };
  const report: string[] = [];
  let users: string[] = [];

  async function seedUser(): Promise<string> {
    const [row] = await ds.query<{ id: string }[]>(
      `INSERT INTO users (email, username) VALUES ('perf-' || gen_random_uuid() || '@test.local', 'perf') RETURNING id`
    );
    seeded.userIds.push(row.id);
    return row.id;
  }

  /** Nhóm có `userIds` làm thành viên, `count` khoản chia đều; người trả luôn là thành viên CUỐI. */
  async function seedGroup(userIds: string[], count: number): Promise<string> {
    const [group] = await ds.query<{ id: string }[]>(
      `INSERT INTO groups (name, created_by) VALUES ('perf', $1) RETURNING id`,
      [userIds[0]]
    );
    seeded.groupIds.push(group.id);
    const memberIds = (
      await ds.query<{ id: string }[]>(
        `INSERT INTO group_members (group_id, user_id, role)
         SELECT $1, u, 'MEMBER' FROM unnest($2::uuid[]) WITH ORDINALITY AS t(u, n) ORDER BY n RETURNING id`,
        [group.id, userIds]
      )
    ).map((m) => m.id);
    await ds.query(
      `INSERT INTO expenses (group_id, title, paid_by_member_id, created_by, amount, split_type, spent_at)
       SELECT $1, 'perf', $2, $3, $4::int * 1000, 'EQUAL', now() FROM generate_series(1, $5::int)`,
      [group.id, memberIds[memberIds.length - 1], userIds[0], memberIds.length, count]
    );
    await ds.query(
      `INSERT INTO expense_shares (expense_id, group_member_id, amount)
       SELECT e.id, m, 1000 FROM expenses e CROSS JOIN unnest($2::uuid[]) AS m WHERE e.group_id = $1`,
      [group.id, memberIds]
    );
    return group.id;
  }

  async function median(fn: () => Promise<unknown>, runs = 5): Promise<number> {
    const times: number[] = [];
    for (let i = 0; i < runs; i++) {
      const t0 = performance.now();
      await fn();
      times.push(performance.now() - t0);
    }
    times.sort((a, b) => a - b);
    return times[Math.floor(runs / 2)];
  }

  const analyze = () =>
    ds.query('ANALYZE expenses; ANALYZE expense_shares; ANALYZE group_members; ANALYZE settlements; ANALYZE groups');

  beforeAll(async () => {
    moduleRef = await createIntegrationModule();
    ds = moduleRef.get(DataSource);
    balances = moduleRef.get(BalancesService);
    users = [await seedUser(), await seedUser(), await seedUser()];
    for (let i = 0; i < BG_GROUPS; i++) await seedGroup(users, BG_EXPENSES_PER_GROUP);
    await analyze();
  }, HOOK_TIMEOUT);

  afterAll(async () => {
    await ds.query('SELECT 1');
    const t0 = performance.now();
    for (let i = 0; i < 5; i++) await ds.query('SELECT 1');
    const rtt = (performance.now() - t0) / 5;
    console.log(
      [
        `[đo] Nền ${BG_GROUPS * BG_EXPENSES_PER_GROUP} khoản / ${BG_GROUPS * BG_EXPENSES_PER_GROUP * 3} phần chia của người khác; ` +
          `1 vòng mạng tới DB này ≈ ${rtt.toFixed(2)} ms (DB ở xa thì cộng thêm ~⌈G/10⌉ vòng)`,
        ...report
      ].join('\n')
    );
    await purgeSeeded(ds, seeded);
    await moduleRef.close();
  }, HOOK_TIMEOUT);

  it(
    'một nhóm có lịch sử dài dần: thời gian tính số dư',
    async () => {
      report.push('| Một nhóm 3 người có | Thời gian tính số dư |', '|---|---|');
      for (const size of HISTORY_SIZES) {
        const groupId = await seedGroup(users, size);
        await analyze();
        const ms = await median(() => balances.getBalances(groupId));
        report.push(`| ${size} khoản (${size * 3} phần chia) | ${ms.toFixed(1)} ms |`);
        expect(Object.keys(await balances.getBalances(groupId))).toHaveLength(3);
      }
    },
    HOOK_TIMEOUT
  );

  it(
    'một người ở G nhóm 2 người × 50 khoản: số dư mọi nhóm, và "Bạn cần trả" đầu-cuối',
    async () => {
      const me = await seedUser();
      const partner = await seedUser();
      const myGroups: string[] = [];
      report.push(
        '',
        '| G nhóm của tôi | Số dư mọi nhóm (G câu song song) | "Bạn cần trả" đầu-cuối |',
        '|---|---|---|'
      );
      for (const G of GROUP_COUNTS) {
        while (myGroups.length < G) myGroups.push(await seedGroup([me, partner], 50));
        await analyze();
        const ids = myGroups.slice(0, G);
        const balancesMs = await median(() => balances.getBalancesForGroups(ids));
        const payablesMs = await median(() => balances.listMyPayables(me, 1, 20));

        const page = await balances.listMyPayables(me, 1, 20);
        // Mỗi nhóm: 50 khoản × 2.000 do người kia trả, tôi chịu 1.000/khoản → đúng một dòng, tôi nợ 50.000.
        expect(page.total).toBe(G);
        expect(page.totalAmount).toBe(String(G * 50_000));
        report.push(`| ${G} | ${balancesMs.toFixed(1)} ms | ${payablesMs.toFixed(1)} ms |`);
      }
    },
    HOOK_TIMEOUT
  );
});
