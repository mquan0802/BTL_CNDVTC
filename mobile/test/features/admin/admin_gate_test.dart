import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/admin/presentation/admin_gate.dart';
import 'package:group_expense/features/admin/presentation/admin_screen.dart';
import 'package:group_expense/features/profile/domain/user_profile.dart';
import 'package:group_expense/features/profile/presentation/user_profile_notifier.dart';
import 'package:group_expense/features/share_channels/data/share_channels_service.dart';

class _Profile extends UserProfileNotifier {
  _Profile(this.isAdmin);
  final bool isAdmin;

  @override
  Future<UserProfile> build() async => UserProfile(id: 'u1', name: 'An', email: 'an@x', isAdmin: isAdmin);
}

/// Mọi lời gọi API quản trị đều làm test hỏng — người thường không được kích hoạt AdminScreen.
class _NoCallsShareChannels implements ShareChannelsService {
  @override
  noSuchMethod(Invocation invocation) => throw StateError('Không được gọi API quản trị: ${invocation.memberName}');
}

Widget _app(bool isAdmin) => ProviderScope(
      overrides: [
        userProfileNotifierProvider.overrideWith(() => _Profile(isAdmin)),
        shareChannelsServiceProvider.overrideWithValue(_NoCallsShareChannels()),
      ],
      child: const MaterialApp(home: AdminGate()),
    );

void main() {
  testWidgets('người thường mở /admin bằng deep link: báo không có quyền, không dựng màn quản trị', (tester) async {
    await tester.pumpWidget(_app(false));
    await tester.pumpAndSettle();

    expect(find.text('Bạn không có quyền truy cập trang quản trị.'), findsOneWidget);
    expect(find.byType(AdminScreen), findsNothing);
  });

  testWidgets('admin: vào thẳng màn quản trị', (tester) async {
    await tester.pumpWidget(_app(true));
    await tester.pump();

    expect(find.byType(AdminScreen), findsOneWidget);
    expect(find.text('Bạn không có quyền truy cập trang quản trị.'), findsNothing);
  });
}
