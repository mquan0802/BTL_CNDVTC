import { escapeLikePattern } from './expense-search.util';

describe('escapeLikePattern', () => {
  it('escapes % so it is not treated as a wildcard', () => {
    expect(escapeLikePattern('50%')).toBe('50\\%');
  });

  it('escapes _ so it is not treated as a single-char wildcard', () => {
    expect(escapeLikePattern('a_b')).toBe('a\\_b');
  });

  it('escapes a literal backslash before other escaping runs away', () => {
    expect(escapeLikePattern('a\\b')).toBe('a\\\\b');
  });

  it('leaves ordinary Vietnamese text untouched', () => {
    expect(escapeLikePattern('Đà Lạt')).toBe('Đà Lạt');
  });
});
