import { ForbiddenException } from '@nestjs/common';
import { UserEntity } from '../auth/entities/user.entity';
import { FeedbackController } from './feedback.controller';
import { FeedbackService } from './feedback.service';

jest.mock('../../config/env', () => ({
  env: { admin: { emails: ['admin@example.com'] } }
}));

describe('FeedbackController.create', () => {
  const create = jest.fn().mockResolvedValue({ id: 'f1' });
  const controller = new FeedbackController({ create } as unknown as FeedbackService);
  const dto = { rating: 5 };

  beforeEach(() => create.mockClear());

  it('admin không được gửi đánh giá', () => {
    const admin = { id: 'a', email: 'Admin@Example.com' } as UserEntity;
    expect(() => controller.create(admin, dto)).toThrow(ForbiddenException);
    expect(create).not.toHaveBeenCalled();
  });

  it('người dùng thường gửi được', async () => {
    const user = { id: 'u', email: 'user@example.com' } as UserEntity;
    await expect(controller.create(user, dto)).resolves.toEqual({ id: 'f1' });
    expect(create).toHaveBeenCalledWith('u', dto);
  });
});
