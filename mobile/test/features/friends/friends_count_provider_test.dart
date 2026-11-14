import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/auth/auth_service.dart';
import 'package:group_expense/features/friends/data/friends_service.dart';

class _FakeFriends extends FriendsService {
  _FakeFriends() : super(dio: Dio());

  List<Friend> friends = const [];

  @override
  Future<List<Friend>> getFriends() async => friends;
}

void main() {
  test('đổi tài khoản thì đếm lại số bạn, không giữ số của tài khoản cũ', () async {
    final fake = _FakeFriends()..friends = const [Friend(id: 'b', displayName: 'Bình', avatarUrl: null)];
    final container = ProviderContainer(overrides: [
      friendsServiceProvider.overrideWithValue(fake),
      authStatusProvider.overrideWith((ref) async => AuthStatus.authenticated),
    ]);
    addTearDown(container.dispose);
    container.listen(friendsCountProvider, (previous, next) {});

    expect(await container.read(friendsCountProvider.future), 1);

    // Đăng nhập tài khoản khác (chưa có bạn): màn đăng nhập làm mới authStatusProvider.
    fake.friends = const [];
    container.invalidate(authStatusProvider);
    expect(await container.read(friendsCountProvider.future), 0);
  });
}
