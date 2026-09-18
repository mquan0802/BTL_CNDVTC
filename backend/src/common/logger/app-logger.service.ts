import { LoggerService, LogLevel } from '@nestjs/common';
import { createLogger, format, transports, type Logger, type transport } from 'winston';
import DailyRotateFile from 'winston-daily-rotate-file';
import { APP_ENV, type AppEnvironment } from '../constants';

// Winston coi số nhỏ hơn là ưu tiên cao hơn: khi lọc theo ngưỡng `level`, mọi
// mức có số <= ngưỡng đều được in. fatal/error phải là số nhỏ nhất để luôn
// hiện bất kể ngưỡng đặt cao đến đâu; verbose là số lớn nhất, chỉ hiện khi
// ngưỡng cũng đặt tới verbose.
const LEVEL_ORDER: Record<LogLevel, number> = {
  fatal: 0,
  error: 1,
  warn: 2,
  log: 3,
  debug: 4,
  verbose: 5
};

// Mã màu ANSI theo phong cách ConsoleLogger của NestJS.
const LEVEL_ANSI_CODE: Record<LogLevel, number> = {
  verbose: 36, // cyan
  debug: 35, // magenta
  log: 32, // green
  warn: 33, // yellow
  error: 31, // red
  fatal: 31 // red
};
const CONTEXT_ANSI_CODE = 33; // vàng, cố định bất kể level — giống NestJS

function colorize(code: number, text: string): string {
  return `[${code}m${text}[39m`;
}

/**
 * Logger dùng chung cho toàn ứng dụng.
 *
 * Ở môi trường production, log được in ra dưới dạng JSON một dòng để công cụ
 * thu thập log (Loki, CloudWatch, ELK...) đọc được. Ở môi trường phát triển,
 * log in ra dạng dễ đọc cho người.
 *
 * Mức log thấp hơn ngưỡng LOG_LEVEL sẽ bị bỏ qua, nhờ vậy có thể bật log chi
 * tiết khi gỡ lỗi mà không phải sửa mã nguồn.
 */
export class AppLogger implements LoggerService {
  private readonly logger: Logger;

  constructor(
    level: LogLevel = 'log',
    private readonly env: AppEnvironment = APP_ENV.DEVELOPMENT
  ) {
    const resolvedLevel = LEVEL_ORDER[level] === undefined ? 'log' : level;
    const isProduction = env === APP_ENV.PRODUCTION;
    const productionFormat = format.combine(format.timestamp(), format.errors({ stack: true }), format.json());

    const transportsList: transport[] = [new transports.Console()];
    const exceptionHandlers: transport[] = [];
    const rejectionHandlers: transport[] = [];

    if (isProduction) {
      // Xoay file theo ngày, giữ tối đa 14 ngày, mỗi file tối đa 50MB — đủ cho
      // một đợt demo/triển khai đồ án mà không cần dịch vụ thu log bên ngoài.
      const rotateFileTransport = new DailyRotateFile({
        filename: 'logs/app-%DATE%.log',
        datePattern: 'YYYY-MM-DD',
        maxFiles: '14d',
        maxSize: '50m',
        format: productionFormat
      });
      transportsList.push(rotateFileTransport);
      // Winston tự bắt uncaughtException/unhandledRejection của process và ghi
      // vào cùng file rotate — nhờ đó không mất log khi server crash.
      exceptionHandlers.push(rotateFileTransport);
      rejectionHandlers.push(rotateFileTransport);
    }

    // Winston in ra console.warn "Level 'log' not defined..." mỗi khi tạo logger,
    // vì 'log' trùng tên với phương thức Logger.prototype.log — ta không dùng
    // shortcut đó (luôn gọi logger.log(level, msg, meta)) nên cảnh báo này chỉ
    // gây nhiễu console lúc khởi động, không phản ánh lỗi thật.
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
                const timestamp = typeof info.timestamp === 'string' ? info.timestamp : String(info.timestamp);
                const levelName = (info.level in LEVEL_ANSI_CODE ? info.level : 'log') as LogLevel;
                const code = LEVEL_ANSI_CODE[levelName];
                const context = typeof info.context === 'string' ? info.context : 'Application';
                const message = typeof info.message === 'string' ? info.message : JSON.stringify(info.message);
                const stack = typeof info.stack === 'string' ? `\n${info.stack}` : '';
                const coloredLevel = colorize(code, levelName.toUpperCase().padEnd(7));
                const coloredContext = colorize(CONTEXT_ANSI_CODE, `[${context}]`);
                const coloredMessage = colorize(code, message);
                return `${timestamp} ${coloredLevel} ${coloredContext} ${coloredMessage}${stack}`;
              })
            ),
        transports: transportsList,
        exceptionHandlers,
        rejectionHandlers
      });
    } finally {
      console.warn = originalConsoleWarn;
    }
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
    const text = typeof message === 'string' ? message : (JSON.stringify(message) ?? String(message));
    this.logger.log(level, text, { context: context ?? 'Application', stack });
  }
}
