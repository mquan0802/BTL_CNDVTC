import { LoggerService, LogLevel, OnApplicationShutdown } from '@nestjs/common';
import { Logtail } from '@logtail/node';
import { LogtailTransport } from '@logtail/winston';
import { createLogger, format, transports, type Logger, type transport } from 'winston';
import DailyRotateFile from 'winston-daily-rotate-file';
import { APP_ENV, type AppEnvironment } from '../constants';

const LEVEL_ORDER: Record<LogLevel, number> = {
  fatal: 0,
  error: 1,
  warn: 2,
  log: 3,
  debug: 4,
  verbose: 5
};

const LEVEL_ANSI_CODE: Record<LogLevel, number> = {
  verbose: 36,
  debug: 35,
  log: 32,
  warn: 33,
  error: 31,
  fatal: 31
};

const CONTEXT_ANSI_CODE = 33;

function colorize(code: number, text: string): string {
  return `\u001b[${code}m${text}\u001b[39m`;
}

function stringifyUnknown(value: unknown): string {
  if (typeof value === 'string') {
    return value;
  }

  if (value instanceof Error) {
    return value.stack ?? value.message;
  }

  try {
    return JSON.stringify(value) ?? '<unknown>';
  } catch {
    return '<unserializable>';
  }
}

/** Nguồn log trên Better Stack (Telemetry → Sources → Configure). Thiếu một trong hai thì không gửi. */
export interface BetterStackOptions {
  sourceToken: string;
  ingestingHost: string;
}

export class AppLogger implements LoggerService, OnApplicationShutdown {
  private readonly logger: Logger;
  private readonly logtail?: Logtail;

  constructor(
    level: LogLevel = 'log',
    private readonly env: AppEnvironment = APP_ENV.DEVELOPMENT,
    betterStack?: BetterStackOptions
  ) {
    const resolvedLevel = LEVEL_ORDER[level] === undefined ? 'log' : level;
    const isProduction = env === APP_ENV.PRODUCTION;

    const productionFormat = format.combine(format.timestamp(), format.errors({ stack: true }), format.json());

    const transportsList: transport[] = [new transports.Console()];

    // Chỉ production mới gửi lên Better Stack: log dev/test không làm bẩn nguồn log thật.
    if (isProduction && betterStack?.sourceToken && betterStack.ingestingHost) {
      // Gửi theo lô mỗi giây; context, stack, timestamp đi kèm thành trường tìm kiếm được trên Better Stack.
      // ponytail: lỗi làm sập tiến trình có thể chưa kịp gửi — vẫn còn trên console của Render.
      this.logtail = new Logtail(betterStack.sourceToken, { endpoint: betterStack.ingestingHost });
      // Chỉ warn trở lên: tránh tốn hạn mức Better Stack cho log thường; console/file vẫn theo LOG_LEVEL.
      transportsList.push(new LogtailTransport(this.logtail, { level: 'warn' }));
    }

    const exceptionHandlers: transport[] = [];
    // Không gắn rejectionHandlers: winston sẽ process.exit(1) khi có promise bị bỏ quên, ngược với
    // lưới chặn ở main.ts (ghi log rồi chạy tiếp). Lưới đó ghi qua chính logger này nên vẫn vào file/Better Stack.

    if (isProduction) {
      const rotateFileTransport = new DailyRotateFile({
        filename: 'logs/app-%DATE%.log',
        datePattern: 'YYYY-MM-DD',
        maxFiles: '14d',
        maxSize: '50m',
        format: productionFormat
      });

      transportsList.push(rotateFileTransport);
      exceptionHandlers.push(rotateFileTransport);
    }

    const originalConsoleWarn = console.warn;
    console.warn = () => {};

    try {
      this.logger = createLogger({
        levels: LEVEL_ORDER,
        level: resolvedLevel,
        format: isProduction
          ? productionFormat
          : format.combine(
              format.timestamp(),
              format.printf((info) => {
                const timestamp =
                  typeof info.timestamp === 'string' ? info.timestamp : stringifyUnknown(info.timestamp);

                const levelName = (info.level in LEVEL_ANSI_CODE ? info.level : 'log') as LogLevel;

                const code = LEVEL_ANSI_CODE[levelName];

                const context = typeof info.context === 'string' ? info.context : 'Application';

                const message = typeof info.message === 'string' ? info.message : stringifyUnknown(info.message);

                const stack = typeof info.stack === 'string' ? `\n${info.stack}` : '';

                const coloredLevel = colorize(code, levelName.toUpperCase().padEnd(7));

                const coloredContext = colorize(CONTEXT_ANSI_CODE, `[${context}]`);

                const coloredMessage = colorize(code, message);

                return `${timestamp} ${coloredLevel} ${coloredContext} ${coloredMessage}${stack}`;
              })
            ),
        transports: transportsList,
        exceptionHandlers
      });
    } finally {
      console.warn = originalConsoleWarn;
    }
  }

  /** Đẩy nốt lô log còn trong bộ đệm trước khi tiến trình tắt (cần app.enableShutdownHooks()). */
  async onApplicationShutdown(): Promise<void> {
    await this.logtail?.flush();
  }

  log(message: unknown, context?: string): void {
    this.write('log', message, context);
  }

  error(message: unknown, stack?: string, context?: string): void {
    this.write('error', message, context, stack);
  }

  warn(message: unknown, context?: string): void {
    this.write('warn', message, context);
  }

  debug(message: unknown, context?: string): void {
    this.write('debug', message, context);
  }

  verbose(message: unknown, context?: string): void {
    this.write('verbose', message, context);
  }

  fatal(message: unknown, context?: string): void {
    this.write('fatal', message, context);
  }

  private write(level: LogLevel, message: unknown, context?: string, stack?: string): void {
    const text = stringifyUnknown(message);

    this.logger.log(level, text, {
      context: context ?? 'Application',
      stack
    });
  }
}
