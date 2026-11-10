import { ForbiddenException } from '@nestjs/common';
import { v2 as cloudinary } from 'cloudinary';
import { env } from 'src/config/env';
import { CloudinaryService } from './cloudinary.service';

describe('CloudinaryService account isolation', () => {
  let service: CloudinaryService;
  let destroy: jest.SpyInstance;

  beforeEach(() => {
    service = new CloudinaryService();
    destroy = jest.spyOn(cloudinary.uploader, 'destroy').mockResolvedValue({ result: 'ok' });
  });

  afterEach(() => {
    destroy.mockRestore();
  });

  it('rejects deleting another account image before calling Cloudinary', async () => {
    await expect(service.deleteImage(`${env.cloudinary.mainFolder}/user-b/photo`, 'user-a')).rejects.toBeInstanceOf(
      ForbiddenException
    );
    expect(destroy).not.toHaveBeenCalled();
  });

  it('allows deleting an image within the authenticated account folder', async () => {
    const publicId = `${env.cloudinary.mainFolder}/user-a/photo`;

    await service.deleteImage(publicId, 'user-a');

    expect(destroy).toHaveBeenCalledWith(publicId);
  });

  it('does not treat a sibling account folder as owned', async () => {
    await expect(service.deleteImage(`${env.cloudinary.mainFolder}/user-a-2/photo`, 'user-a')).rejects.toBeInstanceOf(
      ForbiddenException
    );
    expect(destroy).not.toHaveBeenCalled();
  });
});
