import { Controller, Get } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { HealthCheck, HealthCheckResult, HealthCheckService, TypeOrmHealthIndicator } from '@nestjs/terminus';

/**
 * Endpoint kiểm tra sức khỏe hệ thống.
 *
 * `GET /health` chỉ báo tiến trình còn sống, KHÔNG chạm cơ sở dữ liệu: Render
 * gọi nó 5 giây một lần, nếu mỗi lần đều ping DB thì Neon không bao giờ được tự
 * tạm nghỉ và gói free cạn 100 CU-giờ/tháng.
 *
 * `GET /health/db` ping cơ sở dữ liệu, dùng khi cần kiểm tra kết nối DB bằng tay.
 * Đừng cho công cụ giám sát gọi nó dày hơn 5 phút một lần, vì lý do trên.
 */
@ApiTags('health')
@Controller('health')
export class HealthController {
  constructor(
    private readonly health: HealthCheckService,
    private readonly db: TypeOrmHealthIndicator
  ) {}

  @Get()
  @HealthCheck()
  check(): Promise<HealthCheckResult> {
    return this.health.check([]);
  }

  @Get('db')
  @HealthCheck()
  checkDb(): Promise<HealthCheckResult> {
    return this.health.check([() => this.db.pingCheck('database', { timeout: 3000 })]);
  }
}
