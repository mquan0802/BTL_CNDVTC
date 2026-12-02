import { INestApplication } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import request from 'supertest';
import { AuthController } from './auth.controller';
import { LoginThrottlerModule } from './auth.module';
import { AuthService } from './auth.service';
import { JwtAuthGuard, JwtRefreshGuard } from './guards/jwt-auth.guard';

describe('Chặn spam đăng nhập', () => {
  let app: INestApplication;

  beforeAll(async () => {
    const moduleRef = await Test.createTestingModule({
      imports: [LoginThrottlerModule],
      controllers: [AuthController],
      providers: [
        {
          provide: AuthService,
          useValue: { demoSignIn: jest.fn().mockResolvedValue({}), googleSignIn: jest.fn().mockResolvedValue({}) }
        },
        JwtAuthGuard,
        JwtRefreshGuard
      ]
    }).compile();
    app = moduleRef.createNestApplication();
    await app.init();
  });

  afterAll(() => app.close());

  const login = (ip: string) =>
    request(app.getHttpServer()).post('/auth/demo').set('cf-connecting-ip', ip).send({ email: 'a@b.c', password: 'x' });

  it('chặn lượt thứ 11 trong một phút theo IP thật, IP khác không bị ảnh hưởng', async () => {
    for (let i = 0; i < 10; i++) {
      expect((await login('1.1.1.1')).status).toBe(200);
    }
    const blocked = await login('1.1.1.1');
    expect(blocked.status).toBe(429);
    expect((blocked.body as { message: string }).message).toContain('quá nhiều lần');

    expect((await login('2.2.2.2')).status).toBe(200);
  });

  it('đăng nhập Google nới tới 60 lượt/phút mỗi IP (Wi-Fi chung, CGNAT), lượt 61 mới chặn', async () => {
    const google = () =>
      request(app.getHttpServer()).post('/auth/google').set('cf-connecting-ip', '3.3.3.3').send({ idToken: 'x' });
    for (let i = 0; i < 60; i++) {
      expect((await google()).status).toBe(200);
    }
    expect((await google()).status).toBe(429);
  });
});
