import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/offline/queue/outbox_store.dart';
import 'package:group_expense/core/offline/storage/local_store.dart';
import 'package:group_expense/core/offline/sync/outbox_sender.dart';

import '../../support/in_memory_local_store.dart';
import '../../support/offline_fakes.dart';

void main() {
  late InMemoryLocalStore store;
  late OutboxStore outbox;
  late FakeOutboxApi api;
  late List<String> refreshed;
  late List<Duration> timers;
  late List<void Function()> timerCallbacks;
  var reachable = true;
  String? owner = 'u1';
  var tick = 0;

  // Đồng hồ giả: trên Windows `DateTime.now` có thể trùng nhau giữa hai lần xếp hàng liền nhau.
  OutboxStore newOutbox() => OutboxStore(store, clock: () => DateTime.utc(2026, 10, 9).add(Duration(seconds: tick++)));

  OutboxSender newSender({OutboxStore? using}) => OutboxSender(
        outbox: using ?? outbox,
        store: store,
        api: api,
        currentUserId: () async => owner,
        serverReachable: () => reachable,
        onGroupSent: refreshed.add,
        startTimer: (d, cb) {
          timers.add(d);
          timerCallbacks.add(cb);
          return Timer(Duration.zero, () {}); // timer rỗng: không để lại timer treo sau test
        },
      );

  Future<String> enqueue(String title, {String groupId = 'g1', String who = 'u1'}) => outbox.enqueueCreate(
        groupId: groupId,
        ownerUserId: who,
        body: {'title': title, 'amount': '10000'},
        preview: {
          'title': title,
          'amount': '10000',
          'paidByMemberId': 'm1',
          'spentAt': '2026-10-09T05:00:00.000Z',
          'shares': <dynamic>[],
        },
      );

  setUp(() {
    store = InMemoryLocalStore();
    tick = 0;
    outbox = newOutbox();
    api = FakeOutboxApi();
    refreshed = [];
    timers = [];
    timerCallbacks = [];
    reachable = true;
    owner = 'u1';
  });

  test('gửi theo thứ tự tạo, header khóa = localId, ghi bản máy chủ vào kho, xóa khỏi hàng đợi', () async {
    final a = await enqueue('A');
    final b = await enqueue('B');
    await newSender().flush();

    expect(api.keys, [a, b]);
    expect(await outbox.pending('u1'), isEmpty);
    final saved = await store.getByPrefix(Boxes.expenses, Boxes.groupPrefix('g1'));
    expect(saved.map((e) => e['title']).toSet(), {'A', 'B'});
    expect(saved.first['revision'], 0);
    expect(refreshed, ['g1']);
  });

  test('mất mạng → dừng cả lượt, thao tác vẫn trong hàng đợi, không hẹn giờ', () async {
    await enqueue('A');
    await enqueue('B');
    api.errors.add(connectionError());
    await newSender().flush();

    expect(api.keys.length, 1);
    expect((await outbox.pending('u1')).length, 2);
    expect(timers, isEmpty);
    expect(refreshed, isEmpty);
  });

  test('5xx → giữ trong hàng đợi, hẹn thử lại 30s → 1m → 2m → 5m → 5m, thành công thì về lại 30s', () async {
    await enqueue('A');
    final sender = newSender();
    for (var i = 0; i < 5; i++) {
      api.errors.add(httpError(503));
      await sender.flush();
    }
    expect(timers, outboxRetryDelays + [const Duration(minutes: 5)]);
    expect((await outbox.pending('u1')).length, 1);

    await sender.flush(); // lần này thành công
    await enqueue('B');
    api.errors.add(httpError(500));
    await sender.flush();
    expect(timers.last, const Duration(seconds: 30));
  });

  test('một thao tác lỗi 5xx liên tiếp đủ ngưỡng → bỏ qua nó trong lượt, các thao tác sau vẫn được gửi', () async {
    final a = await enqueue('A');
    final b = await enqueue('B');
    final sender = newSender();
    for (var i = 0; i < maxConsecutiveTransientFailures - 1; i++) {
      api.errors.add(httpError(503));
      await sender.flush();
    }
    expect(api.keys.where((k) => k == b), isEmpty); // chưa tới ngưỡng: A vẫn chặn hàng

    api.errors.add(httpError(503));
    await sender.flush();

    expect(api.keys.last, b);
    expect((await outbox.pending('u1')).map((o) => o.localId), [a]);
  });

  test('hẹn giờ đến hạn thì tự gửi lại', () async {
    await enqueue('A');
    api.errors.add(httpError(502));
    await newSender().flush();
    timerCallbacks.single();
    await pumpEventQueue();
    expect(await outbox.pending('u1'), isEmpty);
  });

  test('429 và 401 cũng là lỗi tạm thời', () async {
    await enqueue('A');
    final sender = newSender();
    api.errors.addAll([httpError(429), httpError(401)]);
    await sender.flush();
    await sender.flush();
    expect((await outbox.pending('u1')).length, 1);
    expect(await outbox.dead('u1'), isEmpty);
  });

  test('4xx nghiệp vụ → sang hàng đợi chết kèm mã lỗi, thao tác sau vẫn được gửi', () async {
    final a = await enqueue('A');
    await enqueue('B');
    api.errors.add(httpError(400, code: 'GROUP_ARCHIVED'));
    await newSender().flush();

    final dead = (await outbox.dead('u1')).single;
    expect(dead.localId, a);
    expect(dead.errorCode, 'GROUP_ARCHIVED');
    expect(dead.errorStatus, 400);
    expect(await outbox.pending('u1'), isEmpty);
    expect(api.created.length, 1);
  });

  test('hai lần flush đồng thời → mỗi thao tác gửi một lần', () async {
    await enqueue('A');
    await enqueue('B');
    final sender = newSender();
    await Future.wait([sender.flush(), sender.flush()]);
    expect(api.keys.length, 2);
  });

  test('xếp thêm thao tác trong lúc đang gửi → cùng lượt gửi luôn', () async {
    await enqueue('A');
    final sender = newSender();
    final first = sender.flush();
    await enqueue('B');
    await sender.flush();
    await first;
    expect(api.created.length, 2);
  });

  test('chỉ gửi thao tác của người đang đăng nhập', () async {
    await enqueue('Của u2', who: 'u2');
    await newSender().flush();
    expect(api.keys, isEmpty);
    owner = 'u2';
    await newSender().flush();
    expect(api.keys.length, 1);
  });

  test('chưa đăng nhập hoặc máy chủ không phản hồi → không gửi gì', () async {
    await enqueue('A');
    owner = null;
    await newSender().flush();
    owner = 'u1';
    reachable = false;
    await newSender().flush();
    expect(api.keys, isEmpty);
  });

  test('buộc đóng app giữa chừng (máy chủ đã ghi nhưng app mất phản hồi), mở lại → máy chủ chỉ có một bản mỗi khoản', () async {
    await enqueue('A');
    await enqueue('B');
    // Lần đầu: máy chủ ghi A nhưng app "chết" trước khi nhận phản hồi.
    final crashed = (await outbox.pending('u1')).first;
    await api.createExpense('g1', crashed.body, idempotencyKey: crashed.localId);

    // Mở lại app: kho cũ trên đĩa, OutboxStore và bộ gửi mới.
    outbox = newOutbox();
    await newSender(using: outbox).flush();

    expect(api.created.length, 2);
    expect(api.keys.where((k) => k == crashed.localId).length, 2);
    expect(await outbox.pending('u1'), isEmpty);
    expect((await store.getByPrefix(Boxes.expenses, Boxes.groupPrefix('g1'))).length, 2);
  });

  test('classifySendError', () {
    expect(classifySendError(connectionError()).kind, SendFailure.offline);
    expect(classifySendError(httpError(500)).kind, SendFailure.retryLater);
    expect(classifySendError(httpError(403)).kind, SendFailure.rejected);
    expect(classifySendError(httpError(426)).kind, SendFailure.retryLater);
    expect(classifySendError(StateError('lạ')).kind, SendFailure.retryLater);
  });
}
