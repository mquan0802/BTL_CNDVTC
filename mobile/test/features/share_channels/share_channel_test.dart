import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/features/share_channels/data/share_channels_service.dart';

void main() {
  ShareChannel channel({String launchType = 'url_template', String? urlTemplate}) {
    return ShareChannel.fromJson({
      'id': 'c1',
      'key': 'k',
      'label': 'L',
      'iconUrl': null,
      'launchType': launchType,
      'urlTemplate': urlTemplate,
      'enabled': true,
      'sortOrder': 1,
    });
  }

  test('buildUri thay {link} bằng liên kết đã encode', () {
    final uri = channel(urlTemplate: 'https://t.me/share/url?url={link}')
        .buildUri('group_expense://friend/abc');

    expect(uri.toString(), 'https://t.me/share/url?url=group_expense%3A%2F%2Ffriend%2Fabc');
  });

  test('buildUri giữ nguyên mẫu không có {link} (copy_then_open)', () {
    expect(channel(launchType: 'copy_then_open', urlTemplate: 'zalo://').buildUri('x').toString(), 'zalo://');
  });

  test('buildUri trả null (không ném) khi admin nhập mẫu URL sai cú pháp', () {
    expect(channel(urlTemplate: 'https://[bad-host/{link}').buildUri('x'), isNull);
  });

  test('buildUri trả null khi không có mẫu URL', () {
    expect(channel(launchType: 'system_share').buildUri('x'), isNull);
  });
}
