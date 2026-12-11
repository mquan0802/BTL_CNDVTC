import { deriveStatus, initialDecisions, requiredApprovers } from './approval-rules';

describe('quy tắc đồng thuận khoản chi', () => {
  it('ĐT-01: người chịu phần > 0 và người trả, không trùng', () => {
    expect(requiredApprovers({ a: '50', b: '50' }, 'a').sort()).toEqual(['a', 'b']);
    expect(requiredApprovers({ b: '50', c: '50' }, 'a').sort()).toEqual(['a', 'b', 'c']);
  });

  it('ĐT-01: phần chia 0đ không cần đồng thuận', () => {
    expect(requiredApprovers({ a: '100', b: '0' }, 'a')).toEqual(['a']);
  });

  it('ĐT-02: người tạo đồng thuận sẵn, người khác chờ', () => {
    expect(initialDecisions(['a', 'b'], 'a')).toEqual({ a: 'APPROVED', b: 'PENDING' });
    expect(initialDecisions(['a', 'b'], null)).toEqual({ a: 'PENDING', b: 'PENDING' });
  });

  it('ĐT-05: có người từ chối → REJECTED; còn người chờ → PENDING_APPROVAL; đủ → ACTIVE', () => {
    expect(deriveStatus(['APPROVED', 'REJECTED', 'PENDING'])).toBe('REJECTED');
    expect(deriveStatus(['APPROVED', 'PENDING'])).toBe('PENDING_APPROVAL');
    expect(deriveStatus(['APPROVED', 'APPROVED'])).toBe('ACTIVE');
  });

  it('ĐT-02: chỉ người tạo cần đồng thuận → ACTIVE ngay', () => {
    const decisions = initialDecisions(requiredApprovers({ a: '100' }, 'a'), 'a');
    expect(deriveStatus(Object.values(decisions))).toBe('ACTIVE');
  });
});
