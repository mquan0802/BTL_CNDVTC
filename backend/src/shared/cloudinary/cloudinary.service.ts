import { ForbiddenException, Injectable, OnModuleInit } from '@nestjs/common';
import { v2 as cloudinary, type UploadApiErrorResponse, type UploadApiResponse } from 'cloudinary';
import { Readable } from 'stream';

import { env } from 'src/config/env';

@Injectable()
export class CloudinaryService implements OnModuleInit {
  onModuleInit(): void {
    cloudinary.config({
      cloud_name: env.cloudinary.cloudName,
      api_key: env.cloudinary.apiKey,
      api_secret: env.cloudinary.apiSecret
    });
  }

  /**
   * Upload ảnh từ buffer của Multer lên Cloudinary.
   */
  async uploadImage(file: Express.Multer.File, userId: string): Promise<{ url: string; publicId: string }> {
    const folder = this.userFolder(userId);
    const result = await this.uploadToCloudinary(file.buffer, folder);

    return {
      url: result.secure_url,
      publicId: result.public_id
    };
  }

  /**
   * Xóa ảnh trên Cloudinary theo public_id.
   */
  async deleteImage(publicId: string, userId: string): Promise<void> {
    if (!publicId.startsWith(`${this.userFolder(userId)}/`)) {
      throw new ForbiddenException('Bạn không có quyền xóa ảnh này');
    }
    await cloudinary.uploader.destroy(publicId);
  }

  private userFolder(userId: string): string {
    return `${env.cloudinary.mainFolder.replace(/\/+$/, '')}/${userId}`;
  }

  private uploadToCloudinary(buffer: Buffer, folder: string): Promise<UploadApiResponse> {
    return new Promise<UploadApiResponse>((resolve, reject) => {
      const stream = cloudinary.uploader.upload_stream(
        {
          folder,
          resource_type: 'image'
        },
        (error: UploadApiErrorResponse | undefined, result: UploadApiResponse | undefined) => {
          if (error || !result) {
            reject(new Error(error?.message ?? 'Upload failed'));
            return;
          }

          resolve(result);
        }
      );

      Readable.from(buffer).pipe(stream);
    });
  }
}
