import {
  Controller,
  Delete,
  HttpCode,
  HttpStatus,
  Param,
  Post,
  UploadedFile,
  UploadedFiles,
  UseGuards,
  UseInterceptors
} from '@nestjs/common';
import { FileInterceptor, FilesInterceptor } from '@nestjs/platform-express';
import { ApiBody, ApiConsumes, ApiTags } from '@nestjs/swagger';

import { CloudinaryService } from 'src/shared/cloudinary/cloudinary.service';
import { SwaggerDoc } from 'src/shared/utils';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';

const MAX_FILE_SIZE = 5 * 1024 * 1024; // 5 MB
const MAX_FILES = 10;
const PUBLIC_ID_PARAM = {
  name: 'publicId',
  description: 'Public ID của ảnh trên Cloudinary',
  type: 'string',
  example: 'group-expense-image-123'
};

const imageFileFilter = (
  _req: unknown,
  file: Express.Multer.File,
  cb: (err: Error | null, accept: boolean) => void
) => {
  if (!file.mimetype.startsWith('image/')) {
    return cb(new Error('Chỉ chấp nhận file ảnh'), false);
  }
  cb(null, true);
};

const multerOptions = { limits: { fileSize: MAX_FILE_SIZE }, fileFilter: imageFileFilter };

@ApiTags('upload')
@Controller('upload')
@UseGuards(JwtAuthGuard)
export class UploadController {
  constructor(private readonly cloudinaryService: CloudinaryService) {}

  @Post('image')
  @HttpCode(HttpStatus.CREATED)
  @UseInterceptors(FileInterceptor('file', multerOptions))
  @ApiConsumes('multipart/form-data')
  @SwaggerDoc({ summary: 'Upload 1 ảnh lên Cloudinary', status: 201 })
  @ApiBody({ schema: { type: 'object', properties: { file: { type: 'string', format: 'binary' } } } })
  uploadOne(@UploadedFile() file: Express.Multer.File) {
    return this.cloudinaryService.uploadImage(file);
  }

  @Post('images')
  @HttpCode(HttpStatus.CREATED)
  @UseInterceptors(FilesInterceptor('files', MAX_FILES, multerOptions))
  @ApiConsumes('multipart/form-data')
  @SwaggerDoc({ summary: `Upload nhiều ảnh (tối đa ${MAX_FILES})`, status: 201 })
  @ApiBody({
    schema: {
      type: 'object',
      properties: { files: { type: 'array', items: { type: 'string', format: 'binary' } } }
    }
  })
  uploadMany(@UploadedFiles() files: Express.Multer.File[]) {
    return Promise.all(files.map((f) => this.cloudinaryService.uploadImage(f)));
  }

  @Delete('image/:publicId')
  @HttpCode(HttpStatus.NO_CONTENT)
  @SwaggerDoc({
    summary: 'Xoá ảnh trên Cloudinary theo publicId',
    status: 204,
    params: [PUBLIC_ID_PARAM]
  })
  deleteOne(@Param('publicId') publicId: string) {
    return this.cloudinaryService.deleteImage(publicId);
  }
}
