import { LoggerService, LogLevel } from '@nestjs/common';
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
      const rotateFileTransport = new DailyRotateFile({
        filename: 'logs/app-%DATE%.log',
        datePattern: 'YYYY-MM-DD',
        maxFiles: '14d',
        maxSize: '50m',
        format: productionFormat
      });

      transportsList.push(rotateFileTransport);
      exceptionHandlers.push(rotateFileTransport);
      rejectionHandlers.push(rotateFileTransport);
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
    const text = stringifyUnknown(message);

    this.logger.log(level, text, {
      context: context ?? 'Application',
      stack
    });
  }
}
