import { LogtailTransport } from '@logtail/winston';
import { MESSAGE } from 'triple-beam';
import type { Logger } from 'winston';
import DailyRotateFile from 'winston-daily-rotate-file';
import { APP_ENV } from '../constants';
import { AppLogger } from './app-logger.service';

function getWinstonLogger(logger: AppLogger): Logger {
  return (logger as unknown as { logger: Logger }).logger;
}

describe('AppLogger', () => {
  afterEach(() => {
    jest.restoreAllMocks();
  });

  it('adds Nest-style ANSI colors to development logs', () => {
    // Winston's Console transport picks console.log vs the real stdout stream
    // depending on whether Jest has replaced the global console for this run
    // (differs between an isolated file run and a full-suite run), so spying
    // on either is flaky. Read the formatted string straight off the
    // transport's `log(info, callback)` call instead — that's the one place
    // guaranteed to receive the final, fully-formatted message.
    const logger = new AppLogger('log', APP_ENV.DEVELOPMENT);
    const [consoleTransport] = getWinstonLogger(logger).transports;
    const transportLog = jest.spyOn(consoleTransport, 'log').mockImplementation((_info, callback) => {
      if (typeof callback === 'function') callback();
      return true;
    });

    logger.log('Server ready', 'Bootstrap');

    const [info] = transportLog.mock.calls[0] as unknown as [Record<typeof MESSAGE, string>];
    const output = info[MESSAGE];
    expect(output).toContain('[32mLOG    [39m');
    expect(output).toContain('[33m[Bootstrap][39m');
    expect(output).toContain('[32mServer ready[39m');
  });

  it('still shows log/warn/error messages when the threshold is set to debug (the default LOG_LEVEL)', () => {
    // Regression: LEVEL_ORDER must rank fatal/error lowest and verbose highest —
    // Winston treats a lower number as higher priority (always shown), so an
    // inverted ranking here silently drops log/warn/error under a debug threshold.
    const logger = new AppLogger('debug', APP_ENV.DEVELOPMENT);
    const [consoleTransport] = getWinstonLogger(logger).transports;
    const transportLog = jest.spyOn(consoleTransport, 'log').mockImplementation((_info, callback) => {
      if (typeof callback === 'function') callback();
      return true;
    });

    logger.log('should still appear', 'X');
    logger.warn('should still appear', 'X');
    logger.error('should still appear', undefined, 'X');

    expect(transportLog).toHaveBeenCalledTimes(3);
  });

  it('does not write to a rotating log file in development', () => {
    const winstonLogger = getWinstonLogger(new AppLogger('log', APP_ENV.DEVELOPMENT));

    expect(winstonLogger.transports.some((t) => t instanceof DailyRotateFile)).toBe(false);
    expect(winstonLogger.exceptions.handlers.size).toBe(0);
    expect(winstonLogger.rejections.handlers.size).toBe(0);
  });

  it('writes to a daily-rotating log file and captures uncaught exceptions (not rejections) in production', () => {
    const winstonLogger = getWinstonLogger(new AppLogger('log', APP_ENV.PRODUCTION));

    try {
      expect(winstonLogger.transports.some((t) => t instanceof DailyRotateFile)).toBe(true);
      expect(winstonLogger.exceptions.handlers.size).toBeGreaterThan(0);
      // main.ts tự ghi unhandledRejection mà không giết tiến trình — winston không được chen vào và exit(1).
      expect(winstonLogger.rejections.handlers.size).toBe(0);
    } finally {
      // Winston đăng ký listener process.on('uncaughtException'/'unhandledRejection') —
      // phải gỡ để không rò rỉ listener sang các test khác trong cùng process.
      winstonLogger.exceptions.unhandle();
      winstonLogger.rejections.unhandle();
    }
  });

  it('ships logs to Better Stack only in production and only with both source token and ingesting host', () => {
    const full = { sourceToken: 'tok', ingestingHost: 's1.betterstackdata.com' };
    const hasLogtail = (...args: ConstructorParameters<typeof AppLogger>) => {
      const winstonLogger = getWinstonLogger(new AppLogger(...args));
      winstonLogger.exceptions.unhandle(); // production gắn listener uncaughtException — gỡ để không rò sang test khác
      return winstonLogger.transports.some((t) => t instanceof LogtailTransport);
    };

    expect(hasLogtail('log', APP_ENV.PRODUCTION, full)).toBe(true);
    expect(hasLogtail('log', APP_ENV.DEVELOPMENT, full)).toBe(false);
    expect(hasLogtail('log', APP_ENV.TEST, full)).toBe(false);
    expect(hasLogtail('log', APP_ENV.PRODUCTION, { ...full, ingestingHost: '' })).toBe(false);
    expect(hasLogtail('log', APP_ENV.PRODUCTION)).toBe(false);
  });
});
