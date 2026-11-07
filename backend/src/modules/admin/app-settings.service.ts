import { Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { AppSettingsResponseDto } from './dto/app-settings-response.dto';
import { UpdateAppSettingsDto } from './dto/update-app-settings.dto';
import { AppSettingsEntity } from './entities/app-settings.entity';

export { APP_PRIMARY_COLORS } from './app-colors';

/** Dòng duy nhất do migration CreateAppSettings chèn sẵn. */
const SETTINGS_ID = 1;

@Injectable()
export class AppSettingsService {
  constructor(
    @InjectRepository(AppSettingsEntity)
    private readonly settingsRepo: Repository<AppSettingsEntity>
  ) {}

  async get(): Promise<AppSettingsResponseDto> {
    return toResponse(await this.settingsRepo.findOneByOrFail({ id: SETTINGS_ID }));
  }

  async update(dto: UpdateAppSettingsDto): Promise<AppSettingsResponseDto> {
    const settings = await this.settingsRepo.findOneByOrFail({ id: SETTINGS_ID });
    Object.assign(settings, dto, { updatedAt: new Date() });
    return toResponse(await this.settingsRepo.save(settings));
  }
}

function toResponse({ appName, logoUrl, primaryColor, updatedAt }: AppSettingsEntity): AppSettingsResponseDto {
  return { appName, logoUrl, primaryColor, updatedAt };
}
