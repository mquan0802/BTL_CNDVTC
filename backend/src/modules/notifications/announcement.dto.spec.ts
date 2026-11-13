import { plainToInstance } from 'class-transformer';
import { validate } from 'class-validator';
import { CreateAnnouncementDto, ListAnnouncementsQueryDto, ScheduleAnnouncementDto } from './dto/announcement.dto';

const errorsOf = <T extends object>(cls: new () => T, body: object) => validate(plainToInstance(cls, body));

describe('DTO thông báo hệ thống', () => {
  it('tạo: bắt buộc tiêu đề 1–200 và nội dung 1–2.000', async () => {
    expect(await errorsOf(CreateAnnouncementDto, { title: 'A', body: 'B' })).toHaveLength(0);
    expect(await errorsOf(CreateAnnouncementDto, { title: '', body: 'B' })).not.toHaveLength(0);
    expect(await errorsOf(CreateAnnouncementDto, { title: 'x'.repeat(201), body: 'B' })).not.toHaveLength(0);
    expect(await errorsOf(CreateAnnouncementDto, { title: 'A', body: 'x'.repeat(2001) })).not.toHaveLength(0);
  });

  it.each(['2026-11-13T02:00:00.000Z', '2026-11-13T09:00:00+07:00'])('hẹn giờ: nhận %s', async (sendAt) => {
    expect(await errorsOf(ScheduleAnnouncementDto, { sendAt })).toHaveLength(0);
  });

  it.each(['2026-11-13T09:00:00', 'ngày mai', ''])(
    'hẹn giờ: từ chối %p (thiếu múi giờ / không phải ISO)',
    async (sendAt) => {
      expect(await errorsOf(ScheduleAnnouncementDto, { sendAt })).not.toHaveLength(0);
    }
  );

  it('lọc: chỉ nhận ba trạng thái', async () => {
    expect(await errorsOf(ListAnnouncementsQueryDto, { status: 'SENT' })).toHaveLength(0);
    expect(await errorsOf(ListAnnouncementsQueryDto, { status: 'CANCELLED' })).not.toHaveLength(0);
  });
});
