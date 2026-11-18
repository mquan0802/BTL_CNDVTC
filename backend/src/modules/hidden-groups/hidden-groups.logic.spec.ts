import { hiddenGroupName, hiddenMemberKey } from './hidden-groups.logic';

describe('hiddenMemberKey', () => {
  it('không phụ thuộc thứ tự truyền vào', () => {
    expect(hiddenMemberKey(['c', 'a', 'b'])).toBe('a,b,c');
    expect(hiddenMemberKey(['b', 'c', 'a'])).toBe('a,b,c');
  });
});

describe('hiddenGroupName', () => {
  it('nối tên bằng ", " và cắt ở 150 ký tự', () => {
    expect(hiddenGroupName(['An', 'Bình'])).toBe('An, Bình');
    expect(hiddenGroupName(['x'.repeat(100), 'y'.repeat(100)])).toHaveLength(150);
  });
});
