import { HealthCheckService, TypeOrmHealthIndicator } from '@nestjs/terminus';
import { HealthController } from './health.controller';

describe('HealthController', () => {
  const pingCheck = jest.fn().mockResolvedValue({ database: { status: 'up' } });
  const health = {
    check: jest.fn(async (indicators: Array<() => Promise<unknown>>) => {
      await Promise.all(indicators.map((fn) => fn()));
      return { status: 'ok' };
    })
  };
  const controller = new HealthController(
    health as unknown as HealthCheckService,
    { pingCheck } as unknown as TypeOrmHealthIndicator
  );

  beforeEach(() => jest.clearAllMocks());

  it('GET /health không ping DB, để Neon được tự tạm nghỉ', async () => {
    await controller.check();
    expect(pingCheck).not.toHaveBeenCalled();
  });

  it('GET /health/db ping DB', async () => {
    await controller.checkDb();
    expect(pingCheck).toHaveBeenCalledWith('database', { timeout: 3000 });
  });
});
