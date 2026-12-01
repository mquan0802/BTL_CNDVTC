import { CallHandler, ExecutionContext, Logger } from '@nestjs/common';
import { lastValueFrom, of } from 'rxjs';
import { LoggingInterceptor } from './logging.interceptor';

describe('LoggingInterceptor', () => {
  const run = async (path: string) => {
    const log = jest.spyOn(Logger.prototype, 'log').mockImplementation(() => undefined);
    const request = { method: 'GET', path, originalUrl: path, headers: {} };
    const context = {
      getType: () => 'http',
      switchToHttp: () => ({ getRequest: () => request, getResponse: () => ({ statusCode: 200 }) })
    } as unknown as ExecutionContext;
    const next: CallHandler = { handle: () => of('ok') };
    await lastValueFrom(new LoggingInterceptor().intercept(context, next));
    const calls = log.mock.calls.length;
    log.mockRestore();
    return calls;
  };

  it('không ghi log /health (Render dò liên tục)', async () => {
    expect(await run('/api/v1/health')).toBe(0);
  });

  it('vẫn ghi log /health/db và các route khác', async () => {
    expect(await run('/api/v1/health/db')).toBe(1);
    expect(await run('/api/v1/groups')).toBe(1);
  });
});
