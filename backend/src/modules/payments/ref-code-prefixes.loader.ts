import { Injectable, OnModuleInit } from '@nestjs/common';
import { DataSource } from 'typeorm';
import { env } from 'src/config/env';
import { configureReferenceCodes } from './reference-code';

/**
 * Nạp danh sách tiền tố mã tham chiếu đúng một lần lúc khởi động (migrationsRun đã chạy xong trước
 * đó): ghi tiền tố trong REF_CODE_PREFIX vào bảng, rồi nhận diện MỌI tiền tố từng dùng — đổi env
 * thì QR cũ, tiền về muộn vẫn đối soát được.
 */
@Injectable()
export class RefCodePrefixesLoader implements OnModuleInit {
  constructor(private readonly dataSource: DataSource) {}

  onModuleInit(): Promise<void> {
    return this.load(env.listener.refCodePrefix);
  }

  async load(current: string): Promise<void> {
    await this.dataSource.query(`INSERT INTO ref_code_prefixes (prefix) VALUES ($1) ON CONFLICT DO NOTHING`, [current]);
    const rows = await this.dataSource.query<{ prefix: string }[]>(`SELECT prefix FROM ref_code_prefixes`);
    configureReferenceCodes(
      current,
      rows.map((r) => r.prefix)
    );
  }
}
