import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/logging/app_logger.dart';
import 'package:group_expense/core/logging/remote_log_sink.dart';

Map<String, Object?> rec(int i) => {'message': 'm$i'};

void main() {
  test('gom thành lô; đủ batchSize thì gửi ngay, không chờ hẹn giờ', () async {
    final sent = <List<Map<String, Object?>>>[];
    final sink = RemoteLogSink((b) async => sent.add(b), batchSize: 3, flushDelay: const Duration(hours: 1));

    sink.add(rec(1));
    sink.add(rec(2));
    expect(sent, isEmpty);
    sink.add(rec(3));
    await Future<void>.delayed(Duration.zero);

    expect(sent.single.map((r) => r['message']), ['m1', 'm2', 'm3']);
  });

  test('gửi hỏng thì giữ lại đúng thứ tự để gửi lần sau', () async {
    var fail = true;
    final sent = <List<Map<String, Object?>>>[];
    final sink = RemoteLogSink((b) async {
      if (fail) throw Exception('mất mạng');
      sent.add(b);
    }, flushDelay: const Duration(hours: 1));

    sink.add(rec(1));
    await sink.flush();
    sink.add(rec(2));
    fail = false;
    await sink.flush();

    expect(sent.single.map((r) => r['message']), ['m1', 'm2']);
  });

  test('mất mạng lâu: bộ đệm chỉ giữ maxBuffered dòng mới nhất', () async {
    final sent = <List<Map<String, Object?>>>[];
    final sink = RemoteLogSink((b) async => sent.add(b),
        batchSize: 100, maxBuffered: 3, flushDelay: const Duration(hours: 1));

    for (var i = 1; i <= 5; i++) {
      sink.add(rec(i));
    }
    await sink.flush();

    expect(sent.single.map((r) => r['message']), ['m3', 'm4', 'm5']);
  });

  test('AppLogger chỉ đẩy warn và error lên máy chủ log, kèm ngữ cảnh', () async {
    final sent = <List<Map<String, Object?>>>[];
    final sink = RemoteLogSink((b) async => sent.add(b), flushDelay: const Duration(hours: 1));
    AppLogger.remote = sink;
    addTearDown(() => AppLogger.remote = null);

    AppLogger.debug('d');
    AppLogger.info('i');
    AppLogger.warning('w', context: 'Sync');
    AppLogger.error('e', context: 'HTTP', error: 'boom', stackTrace: StackTrace.current);
    await sink.flush();

    final batch = sent.single;
    expect(batch.map((r) => [r['level'], r['context'], r['message']]), [
      ['warn', 'Sync', 'w'],
      ['error', 'HTTP', 'e'],
    ]);
    expect(batch.last['error'], 'boom');
    expect(batch.last['stack'], isA<String>());
    expect(DateTime.tryParse(batch.first['dt']! as String), isNotNull);
  });
}
