import {
  BadRequestException,
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  HttpStatus,
  Post,
  UploadedFile,
  UploadedFiles,
  UseGuards,
  UseInterceptors
} from '@nestjs/common';
import { FileFieldsInterceptor, FileInterceptor } from '@nestjs/platform-express';
import { ApiBearerAuth, ApiBody, ApiConsumes, ApiTags } from '@nestjs/swagger';
import { SwaggerDoc } from 'src/shared/utils';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { UserEntity } from '../auth/entities/user.entity';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import {
  IdentityStatusResponseDto,
  STEP_UP_PURPOSES,
  StepUpDto,
  StepUpResultResponseDto,
  SubmitVerificationDto,
  VerificationResultResponseDto
} from './dto/identity.dto';
import { IdentityService } from './identity.service';

const IMAGE_FIELDS = ['cccdFront', 'cccdBack', 'selfie'] as const;
type ImageField = (typeof IMAGE_FIELDS)[number];

const multerOptions = {
  limits: { fileSize: 5 * 1024 * 1024 },
  fileFilter: (_req: unknown, file: Express.Multer.File, callback: (error: Error | null, accept: boolean) => void) => {
    if (!file.mimetype.startsWith('image/')) {
      callback(new BadRequestException('Chỉ chấp nhận file ảnh'), false);
      return;
    }
    callback(null, true);
  }
};

@ApiTags('identity')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('identity')
export class IdentityController {
  constructor(private readonly identityService: IdentityService) {}

  @Post('verifications')
  @HttpCode(HttpStatus.OK)
  @UseInterceptors(
    FileFieldsInterceptor(
      IMAGE_FIELDS.map((name) => ({ name, maxCount: 1 })),
      multerOptions
    )
  )
  @ApiConsumes('multipart/form-data')
  @ApiBody({
    schema: {
      type: 'object',
      required: [...IMAGE_FIELDS, 'consentVersion'],
      properties: {
        cccdFront: { type: 'string', format: 'binary' },
        cccdBack: { type: 'string', format: 'binary' },
        selfie: { type: 'string', format: 'binary' },
        consentVersion: { type: 'string', example: '2026-12' },
        mockScenario: {
          type: 'string',
          enum: ['PASS', 'LIVENESS_FAILED', 'FACE_MISMATCH', 'DOCUMENT_INVALID', 'DOCUMENT_EXPIRED', 'UNDERAGE']
        },
        mockIdNumber: { type: 'string', example: '001200012345' },
        mockFullName: { type: 'string', example: 'NGUYỄN VĂN AN' }
      }
    }
  })
  @SwaggerDoc({
    summary: 'Xác minh danh tính lần đầu (eKYC): ảnh CCCD hai mặt + ảnh chân dung',
    description:
      'Bị từ chối vẫn trả 200 với `result = REJECTED` và `rejectReason` (lần thử được ghi lại). ' +
      'Ảnh CCCD không được lưu; ảnh chân dung chỉ lưu dạng mã hoá. Tối đa 5 lần mỗi 24 giờ.',
    responseType: VerificationResultResponseDto
  })
  submit(
    @CurrentUser() user: UserEntity,
    @UploadedFiles() files: Partial<Record<ImageField, Express.Multer.File[]>> | undefined,
    @Body() dto: SubmitVerificationDto
  ) {
    const missing = IMAGE_FIELDS.filter((name) => !files?.[name]?.[0]);
    if (missing.length > 0) throw new BadRequestException(`Thiếu ảnh: ${missing.join(', ')}`);
    return this.identityService.submit(
      user.id,
      { cccdFront: files.cccdFront[0].buffer, cccdBack: files.cccdBack[0].buffer, selfie: files.selfie[0].buffer },
      dto
    );
  }

  @Post('step-up')
  @HttpCode(HttpStatus.OK)
  @UseInterceptors(FileInterceptor('selfie', multerOptions))
  @ApiConsumes('multipart/form-data')
  @ApiBody({
    schema: {
      type: 'object',
      required: ['selfie', 'purpose'],
      properties: {
        selfie: { type: 'string', format: 'binary' },
        purpose: { type: 'string', enum: [...STEP_UP_PURPOSES] },
        mockScenario: { type: 'string', enum: ['PASS', 'LIVENESS_FAILED', 'FACE_MISMATCH'] }
      }
    }
  })
  @SwaggerDoc({
    summary: 'Quét mặt xác nhận trước thao tác nhạy cảm (EK-02), so với ảnh chân dung lưu lúc eKYC',
    description:
      'Đạt thì trả `stepUpToken` (hạn 5 phút) để gửi trong header `X-Step-Up-Token`. Token chỉ dùng cho đúng ' +
      'một lần đổi: đổi xong thì trạng thái khác đi và token hết tác dụng. Sai 5 lần trong 24 giờ thì tạm khoá.',
    responseType: StepUpResultResponseDto
  })
  stepUp(
    @CurrentUser() user: UserEntity,
    @UploadedFile() selfie: Express.Multer.File | undefined,
    @Body() dto: StepUpDto
  ) {
    if (!selfie) throw new BadRequestException('Thiếu ảnh: selfie');
    return this.identityService.stepUp(user.id, selfie.buffer, dto);
  }

  @Get('me')
  @SwaggerDoc({ summary: 'Trạng thái xác minh danh tính của tôi', responseType: IdentityStatusResponseDto })
  getStatus(@CurrentUser() user: UserEntity) {
    return this.identityService.getStatus(user.id);
  }

  @Delete('me')
  @SwaggerDoc({
    summary: 'Huỷ xác minh danh tính: xoá ảnh chân dung tham chiếu và HMAC số CCCD',
    description: 'Lịch sử các lần xác minh vẫn giữ (chỉ ghi thêm). Gọi khi chưa xác minh thì không làm gì.',
    responseType: IdentityStatusResponseDto
  })
  revoke(@CurrentUser() user: UserEntity) {
    return this.identityService.revoke(user.id);
  }
}
