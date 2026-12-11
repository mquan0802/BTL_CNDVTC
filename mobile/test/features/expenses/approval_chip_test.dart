import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/expenses/data/expenses_service.dart';
import 'package:group_expense/features/expenses/presentation/approval_chip.dart';

ExpenseSummary _e(String status, String myDecision) => ExpenseSummary.fromJson({
      'id': 'e',
      'title': 't',
      'amount': '1',
      'paidByMemberId': 'a',
      'createdByUserId': 'u',
      'spentAt': '2026-12-11T00:00:00.000Z',
      'status': status,
      'shares': <dynamic>[],
      'approvals': [
        {'memberId': 'b', 'decision': myDecision},
      ],
    });

Future<void> _pump(WidgetTester t, ExpenseSummary e) => t.pumpWidget(
      MaterialApp(home: Scaffold(body: ApprovalChip(expense: e, myMemberId: 'b'))),
    );

void main() {
  testWidgets('đang chờ tôi → "Chờ bạn đồng thuận"', (t) async {
    await _pump(t, _e('PENDING_APPROVAL', 'PENDING'));
    expect(find.text('Chờ bạn đồng thuận'), findsOneWidget);
  });

  testWidgets('tôi đã trả lời, người khác còn chờ → "Chờ đồng thuận"', (t) async {
    await _pump(t, _e('PENDING_APPROVAL', 'APPROVED'));
    expect(find.text('Chờ đồng thuận'), findsOneWidget);
  });

  testWidgets('bị từ chối → "Bị từ chối"; ACTIVE → không hiện gì', (t) async {
    await _pump(t, _e('REJECTED', 'REJECTED'));
    expect(find.text('Bị từ chối'), findsOneWidget);
    await _pump(t, _e('ACTIVE', 'APPROVED'));
    expect(find.byType(Text), findsNothing);
  });
}
