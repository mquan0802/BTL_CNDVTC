import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/widgets/snack_bar_now.dart';

void main() {
  testWidgets('thông báo mới thay ngay thông báo cũ, không xếp hàng', (tester) async {
    late ScaffoldMessengerState messenger;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) {
      messenger = ScaffoldMessenger.of(context);
      return const SizedBox();
    }))));

    for (var i = 1; i <= 5; i++) {
      messenger.showSnackBarNow(SnackBar(content: Text('Lỗi $i')));
    }
    await tester.pumpAndSettle();
    expect(find.text('Lỗi 5'), findsOneWidget);
    expect(find.text('Lỗi 1'), findsNothing);

    // Hết 4 giây là sạch — không còn 4 cái xếp hàng phía sau.
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });
}
