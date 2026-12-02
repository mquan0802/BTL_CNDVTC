import { INestApplication } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import request from 'supertest';
import { CloudinaryService } from 'src/shared/cloudinary/cloudinary.service';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { UploadController } from './upload.controller';

describe('UploadController — lỗi đầu vào trả 400, không phải 500', () => {
  let app: INestApplication;

  beforeAll(async () => {
    const moduleRef = await Test.createTestingModule({
      controllers: [UploadController],
      providers: [{ provide: CloudinaryService, useValue: { uploadImage: jest.fn().mockResolvedValue({}) } }]
    })
      .overrideGuard(JwtAuthGuard)
      .useValue({
        canActivate: (ctx: { switchToHttp: () => { getRequest: () => { user?: unknown } } }) => {
          ctx.switchToHttp().getRequest().user = { id: 'user-1' };
          return true;
        }
      })
      .compile();
    app = moduleRef.createNestApplication();
    await app.init();
  });

  afterAll(() => app.close());

  it('file không phải ảnh → 400 "Chỉ chấp nhận file ảnh"', async () => {
    const res = await request(app.getHttpServer())
      .post('/upload/image')
      .attach('file', Buffer.from('hello'), { filename: 'a.txt', contentType: 'text/plain' });
    expect(res.status).toBe(400);
    expect((res.body as { message: string }).message).toBe('Chỉ chấp nhận file ảnh');
  });

  it('thiếu file → 400 "Thiếu file ảnh" (một ảnh lẫn nhiều ảnh)', async () => {
    const one = await request(app.getHttpServer()).post('/upload/image').field('x', '1');
    expect(one.status).toBe(400);
    expect((one.body as { message: string }).message).toBe('Thiếu file ảnh');

    const many = await request(app.getHttpServer()).post('/upload/images').field('x', '1');
    expect(many.status).toBe(400);
  });

  it('ảnh hợp lệ → 201', async () => {
    const res = await request(app.getHttpServer())
      .post('/upload/image')
      .attach('file', Buffer.from([0xff, 0xd8, 0xff]), { filename: 'a.jpg', contentType: 'image/jpeg' });
    expect(res.status).toBe(201);
  });
});
