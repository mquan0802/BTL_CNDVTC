import {
  BadRequestException,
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
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { UserEntity } from '../auth/entities/user.entity';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';

const MAX_FILE_SIZE = 5 * 1024 * 1024;
const MAX_FILES = 10;

const imageFileFilter = (
  _req: unknown,
  file: Express.Multer.File,
  callback: (error: Error | null, acceptFile: boolean) => void
): void => {
  if (!file.mimetype.startsWith('image/')) {
    callback(new BadRequestException('Chỉ chấp nhận file ảnh'), false);
    return;
  }

  callback(null, true);
};

const multerOptions = {
  limits: {
    fileSize: MAX_FILE_SIZE
  },
  fileFilter: imageFileFilter
};

@ApiTags('upload')
@Controller('upload')
@UseGuards(JwtAuthGuard)
export class UploadController {
  constructor(private readonly cloudinaryService: CloudinaryService) {}

  @Post('image')
  @HttpCode(HttpStatus.CREATED)
  @UseInterceptors(FileInterceptor('file', multerOptions))
  @ApiConsumes('multipart/form-data')
  @SwaggerDoc({
    summary: 'Upload 1 ảnh lên Cloudinary',
    status: 201
  })
  @ApiBody({
    schema: {
      type: 'object',
      properties: {
        file: {
          type: 'string',
          format: 'binary'
        }
      }
    }
  })
  uploadOne(@UploadedFile() file: Express.Multer.File, @CurrentUser() user: UserEntity) {
    if (!file) throw new BadRequestException('Thiếu file ảnh');
    return this.cloudinaryService.uploadImage(file, user.id);
  }

  @Post('images')
  @HttpCode(HttpStatus.CREATED)
  @UseInterceptors(FilesInterceptor('files', MAX_FILES, multerOptions))
  @ApiConsumes('multipart/form-data')
  @SwaggerDoc({
    summary: `Upload nhiều ảnh (tối đa ${MAX_FILES})`,
    status: 201
  })
  @ApiBody({
    schema: {
      type: 'object',
      properties: {
        files: {
          type: 'array',
          items: {
            type: 'string',
            format: 'binary'
          }
        }
      }
    }
  })
  uploadMany(@UploadedFiles() files: Express.Multer.File[], @CurrentUser() user: UserEntity) {
    if (!files?.length) throw new BadRequestException('Thiếu file ảnh');
    return Promise.all(files.map((file) => this.cloudinaryService.uploadImage(file, user.id)));
  }

  @Delete('image/:publicId')
  @HttpCode(HttpStatus.NO_CONTENT)
  @SwaggerDoc({
    summary: 'Xoá ảnh trên Cloudinary theo publicId',
    status: 204
  })
  deleteOne(@Param('publicId') publicId: string, @CurrentUser() user: UserEntity) {
    return this.cloudinaryService.deleteImage(publicId, user.id);
  }
}
