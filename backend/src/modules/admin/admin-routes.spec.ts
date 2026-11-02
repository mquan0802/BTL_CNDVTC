import { readdirSync } from 'node:fs';
import { join } from 'node:path';
import { RequestMethod } from '@nestjs/common';
import { GUARDS_METADATA, METHOD_METADATA, PATH_METADATA } from '@nestjs/common/constants';
import { ADMIN_ROUTES, FINANCIAL_TABLES } from './admin-routes';
import { AdminGuard } from './guards/admin.guard';

type Ctor = abstract new (...args: never[]) => unknown;

interface DiscoveredRoute {
  route: string;
  controller: string;
}

function findControllerFiles(dir: string): string[] {
  return readdirSync(dir, { withFileTypes: true }).flatMap((entry) => {
    const path = join(dir, entry.name);
    if (entry.isDirectory()) return findControllerFiles(path);
    return entry.name.endsWith('.controller.ts') ? [path] : [];
  });
}

function joinPath(...parts: (string | undefined)[]): string {
  const path = parts
    .filter((p): p is string => !!p)
    .join('/')
    .replace(/\/+/g, '/')
    .replace(/\/$/, '');
  return path.startsWith('/') ? path : `/${path}`;
}

function hasAdminGuard(target: object): boolean {
  const guards = (Reflect.getMetadata(GUARDS_METADATA, target) as unknown[] | undefined) ?? [];
  return guards.includes(AdminGuard);
}

/** Đọc route thẳng từ metadata decorator của Nest — không cần dựng app hay kết nối DB. */
function discoverAdminRoutes(): DiscoveredRoute[] {
  const modulesDir = join(__dirname, '..');
  const routes: DiscoveredRoute[] = [];

  for (const file of findControllerFiles(modulesDir)) {
    // eslint-disable-next-line @typescript-eslint/no-require-imports
    const exported = Object.values(require(file) as Record<string, unknown>);
    const controllers = exported.filter(
      (value): value is Ctor => typeof value === 'function' && Reflect.hasMetadata(PATH_METADATA, value)
    );

    for (const controller of controllers) {
      const basePath = Reflect.getMetadata(PATH_METADATA, controller) as string;
      const classIsAdmin = hasAdminGuard(controller);
      const proto = controller.prototype as Record<string, unknown>;

      for (const name of Object.getOwnPropertyNames(proto)) {
        const handler = proto[name];
        if (name === 'constructor' || typeof handler !== 'function') continue;
        const method = Reflect.getMetadata(METHOD_METADATA, handler) as RequestMethod | undefined;
        if (method === undefined) continue;
        if (!classIsAdmin && !hasAdminGuard(handler)) continue;

        const methodPath = Reflect.getMetadata(PATH_METADATA, handler) as string;
        routes.push({
          route: `${RequestMethod[method]} ${joinPath(basePath, methodPath)}`,
          controller: controller.name
        });
      }
    }
  }

  return routes;
}

describe('Ma trận route quản trị (G2-7.4)', () => {
  const discovered = discoverAdminRoutes();

  it('tìm được route admin — nếu rỗng thì chính phần dò route đã hỏng', () => {
    expect(discovered.length).toBeGreaterThan(0);
  });

  it('mọi route có AdminGuard đều đã khai trong ADMIN_ROUTES, và ngược lại', () => {
    expect(discovered.map((r) => r.route).sort()).toEqual(ADMIN_ROUTES.map((r) => r.route).sort());
  });

  it('không có route admin nào dùng DELETE — admin không xóa được dữ liệu, kể cả nhật ký', () => {
    expect(discovered.filter((r) => r.route.startsWith('DELETE '))).toEqual([]);
  });

  it('không route admin nào ghi vào nhật ký nhóm ngoài đường ngoại lệ đã duyệt', () => {
    const ledgerWriters = ADMIN_ROUTES.filter((r) => r.writes.includes('ledger_entries') && !r.financialException);
    expect(ledgerWriters).toEqual([]);
  });

  it('route ghi vào bảng tài chính chỉ là các ngoại lệ đã duyệt, mỗi cái có giải trình', () => {
    const financial = new Set<string>(FINANCIAL_TABLES);
    const writers = ADMIN_ROUTES.filter((r) => r.writes.some((table) => financial.has(table)));

    // Thêm ngoại lệ mới là phải sửa dòng này — tức là phải được nhóm duyệt, không lọt qua im lặng.
    expect(writers.map((r) => r.route)).toEqual(['POST /admin/bank-rules/:id/reprocess']);
    for (const route of writers) {
      expect(route.financialException?.trim()).toBeTruthy();
    }
  });

  it('chỉ khóa và mở khóa được ghi vào bảng tài khoản người dùng', () => {
    const userWriters = ADMIN_ROUTES.filter((r) => r.writes.includes('users')).map((r) => r.route);
    expect(userWriters.sort()).toEqual(['POST /admin/users/:id/lock', 'POST /admin/users/:id/unlock']);
  });
});
