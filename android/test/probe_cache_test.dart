import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/ytdlp_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('safi/ytdlp');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  test('نفس الرابط بيتقرا مرة واحدة بس من المحرك', () async {
    var calls = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method != 'probe') return null;
      calls++;
      return <String, dynamic>{
        'title': 'فيديو',
        'uploader': 'قناة',
        'source': 'youtube',
        'durationSeconds': 100,
        'formats': <Map<String, dynamic>>[
          {
            'id': 'v1',
            'label': '720p',
            'sub': '720p · 20 م.ب',
            'kind': 'video',
            'height': 720,
            'sizeBytes': 20000000,
            'formatId': 'v1',
          },
        ],
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final service = YtdlpService();
    final first = await service.probe('https://youtu.be/abc');
    final second = await service.probe('https://youtu.be/abc');
    final other = await service.probe('https://youtu.be/xyz');

    expect(calls, 2, reason: 'نداء واحد للرابط الأول ونداء للتاني');
    expect(first.formats.length, 1);
    expect(identical(first, second), isTrue, reason: 'نفس الكائن من الكاش');
    expect(other.formats.length, 1);
  });
}
