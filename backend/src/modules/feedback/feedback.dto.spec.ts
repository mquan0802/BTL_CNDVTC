import { plainToInstance } from 'class-transformer';
import { validate } from 'class-validator';
import feedbackTags from '../../../../contracts/feedback-tags.json';
import { CreateFeedbackDto, ListFeedbackQueryDto } from './dto/feedback.dto';
import { FEEDBACK_TAG_KEYS } from './feedback-tags';

const toCreate = (body: object) => plainToInstance(CreateFeedbackDto, body);
const errorsOf = (body: object) => validate(toCreate(body));
const queryErrorsOf = (query: object) => validate(plainToInstance(ListFeedbackQueryDto, query));

describe('FEEDBACK_TAG_KEYS', () => {
  it('khớp contracts/feedback-tags.json — mobile đọc cùng tệp này', () => {
    expect(FEEDBACK_TAG_KEYS).toEqual(feedbackTags.map((t) => t.key));
  });
});

describe('CreateFeedbackDto', () => {
  it('chấp nhận chỉ có số sao, và đủ cả ba trường', async () => {
    expect(await errorsOf({ rating: 5 })).toHaveLength(0);
    expect(await errorsOf({ rating: 1, tags: ['BUG', 'SLOW'], message: 'Văng app khi mở nhóm' })).toHaveLength(0);
  });

  it.each([0, 6, 2.5, '3', null])('từ chối rating = %p', async (rating) => {
    expect(await errorsOf({ rating })).not.toHaveLength(0);
  });

  it('từ chối thiếu rating', async () => {
    expect(await errorsOf({ tags: ['BUG'] })).not.toHaveLength(0);
  });

  it('từ chối nhãn lạ và nhãn trùng', async () => {
    expect(await errorsOf({ rating: 3, tags: ['XYZ'] })).not.toHaveLength(0);
    expect(await errorsOf({ rating: 3, tags: ['BUG', 'BUG'] })).not.toHaveLength(0);
  });

  it('từ chối lời nhắn quá 1000 ký tự, nhận đúng 1000', async () => {
    expect(await errorsOf({ rating: 3, message: 'a'.repeat(1001) })).not.toHaveLength(0);
    expect(await errorsOf({ rating: 3, message: 'a'.repeat(1000) })).toHaveLength(0);
  });

  it('cắt khoảng trắng; lời nhắn toàn khoảng trắng thành null', () => {
    expect(toCreate({ rating: 3, message: '  hay  ' }).message).toBe('hay');
    expect(toCreate({ rating: 3, message: '   ' }).message).toBeNull();
  });
});

describe('ListFeedbackQueryDto', () => {
  it('nhận query rỗng và bộ lọc hợp lệ (query string là chuỗi)', async () => {
    expect(await queryErrorsOf({})).toHaveLength(0);
    expect(await queryErrorsOf({ rating: '1', tag: 'BUG', limit: '10', cursor: 'abc' })).toHaveLength(0);
  });

  it('từ chối rating và tag sai', async () => {
    expect(await queryErrorsOf({ rating: 'abc' })).not.toHaveLength(0);
    expect(await queryErrorsOf({ rating: '6' })).not.toHaveLength(0);
    expect(await queryErrorsOf({ tag: 'XYZ' })).not.toHaveLength(0);
  });
});
