import { Module } from '@nestjs/common';
import { ConfigModule, ConfigService } from '@nestjs/config';
import { APP_ENV, type AppEnvironment } from '../../common/constants';
import { AppLogger, type BetterStackOptions } from '../../common/logger/app-logger.service';

@Module({
  imports: [ConfigModule],
  providers: [
    {
      provide: AppLogger,
      useFactory: (config: ConfigService) => {
        const env = config.get<AppEnvironment>('app.nodeEnv') ?? APP_ENV.DEVELOPMENT;
        const logLevel = config.get<string>('log.level') ?? 'log';
        const betterStack = config.get<BetterStackOptions>('log.betterStack');
        return new AppLogger(logLevel as ConstructorParameters<typeof AppLogger>[0], env, betterStack);
      },
      inject: [ConfigService]
    }
  ],
  exports: [AppLogger]
})
export class LoggerModule {}
