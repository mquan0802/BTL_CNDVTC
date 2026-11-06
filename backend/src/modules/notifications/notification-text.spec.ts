import { formatVnd } from './notification-text';

describe('formatVnd', () => {
  it.each([
    ['0', '0đ'],
    ['500', '500đ'],
    ['100000', '100.000đ'],
    ['1234567', '1.234.567đ']
  ])('%s → %s', (input, expected) => {
    expect(formatVnd(input)).toBe(expected);
  });
});
