export const VIETNAM_TIME_ZONE = 'Asia/Ho_Chi_Minh';

export function vietnamDateParts(date: Date): [number, number, number] {
  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone: VIETNAM_TIME_ZONE,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit'
  }).formatToParts(date);
  const fields = new Map(parts.map((part) => [part.type, part.value]));
  const year = fields.get('year');
  const month = fields.get('month');
  const day = fields.get('day');
  if (!year || !month || !day) throw new Error('Không thể xác định ngày theo múi giờ Việt Nam');
  return [Number(year), Number(month), Number(day)];
}

export function vietnamTimeParts(date: Date): [number, number, number] {
  const parts = new Intl.DateTimeFormat('en-GB', {
    timeZone: VIETNAM_TIME_ZONE,
    hour: '2-digit',
    minute: '2-digit',
    second: '2-digit',
    hourCycle: 'h23'
  }).formatToParts(date);
  const fields = new Map(parts.map((part) => [part.type, part.value]));
  const hour = fields.get('hour');
  const minute = fields.get('minute');
  const second = fields.get('second');
  if (!hour || !minute || !second) throw new Error('Không thể xác định giờ theo múi giờ Việt Nam');
  return [Number(hour), Number(minute), Number(second)];
}

/** Ngày theo giờ VN dạng `YYYY-MM-DD` — cùng định dạng Postgres trả cho cột `date`, nên so sánh chuỗi được. */
export function vietnamDateKey(date: Date): string {
  const [year, month, day] = vietnamDateParts(date);
  return `${year}-${String(month).padStart(2, '0')}-${String(day).padStart(2, '0')}`;
}
