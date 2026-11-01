import { Module } from '@nestjs/common';
import { ConfigModule, ConfigService } from '@nestjs/config';
import { TypeOrmModule } from '@nestjs/typeorm';
import { createTransactionalDataSource } from './transactional.config';

/**
 * Kết nối cơ sở dữ liệu dùng chung cho toàn ứng dụng.
 *
 * `autoLoadEntities` cho phép mỗi module tự đăng ký entity của mình bằng
 * TypeOrmModule.forFeature([...]) mà không cần khai báo tập trung ở đây.
 * Nhờ vậy các nhóm làm module khác nhau không phải sửa chung một file.
 */
@Module({
  imports: [
    TypeOrmModule.forRootAsync({
      imports: [ConfigModule],
      inject: [ConfigService],
      useFactory: (config: ConfigService) => ({
        type: 'postgres' as const,
        ...(config.get<string>('database.url')
          ? { url: config.get<string>('database.url') }
          : {
              host: config.get<string>('database.host'),
              port: config.get<number>('database.port'),
              username: config.get<string>('database.username'),
              password: config.get<string>('database.password'),
              database: config.get<string>('database.database')
            }),
        ssl: config.get<boolean>('database.ssl') ? { rejectUnauthorized: false } : false,

        autoLoadEntities: true,
        migrations: [__dirname + '/migrations/*{.ts,.js}'],
        // Image production không có ts-node và thư mục src nên `npm run migration:run` không chạy được
        // trên Render; app tự áp migration còn thiếu lúc khởi động. Không có gì chờ thì không làm gì.
        migrationsRun: true,

        // Xem giải thích trong data-source.ts: schema chỉ đổi bằng migration.
        synchronize: config.get<boolean>('database.synchronize'),
        logging: config.get<boolean>('database.logging')
      }),
      dataSourceFactory: createTransactionalDataSource
    })
  ]
})
export class DatabaseModule {}
