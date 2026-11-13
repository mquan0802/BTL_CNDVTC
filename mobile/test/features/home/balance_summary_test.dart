import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/groups/data/groups_service.dart';
import 'package:group_expense/features/home/domain/balance_summary.dart';

GroupSummary group(String id, String? balance) =>
    GroupSummary(id: id, name: 'Nhóm $id', avatarUrl: null, status: 'ACTIVE', myRole: 'MEMBER', myBalance: balance);

void main() {
  test('cần nhận = tổng dương, bạn nợ = tổng âm (số dương), tổng = cộng có dấu', () {
    final s = summarizeBalances([group('a', '1000000'), group('b', '-300000'), group('c', '-150000'), group('d', '0')])!;

    expect(s.receivable, BigInt.from(1000000));
    expect(s.payable, BigInt.from(450000));
    expect(s.net, BigInt.from(550000));
  });

  test('chưa ở nhóm nào → mọi số bằng 0', () {
    final s = summarizeBalances([])!;

    expect([s.net, s.receivable, s.payable], [BigInt.zero, BigInt.zero, BigInt.zero]);
  });

  test('có nhóm thiếu myBalance → null, không đoán số', () {
    expect(summarizeBalances([group('a', '100000'), group('b', null)]), isNull);
  });
}
