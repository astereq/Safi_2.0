import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/error_mapper.dart';

void main() {
  group('بيترجم الأعطال الشائعة', () {
    const cases = <String, String>{
      'ERROR: [generic] Unable to download: <urlopen error [Errno -2] Name or service not known>': 'مفيش نت',
      'ERROR: HTTP Error 403: Forbidden': 'الموقع رفض الطلب',
      'ERROR: unable to download video data: HTTP Error 403: Forbidden': 'يوتيوب رفض التنزيل',
      'WARNING: Your yt-dlp version is older than 90 days': 'يوتيوب رفض التنزيل',
      'ERROR: [youtube] abc: SABR only, player response is missing': 'يوتيوب رفض التنزيل',
      'ERROR: [youtube] dQw4w9WgXcQ: Private video. Sign in if you have been granted access': 'الفيديو مش متاح',
      'ERROR: [youtube] abc: Video unavailable': 'الفيديو مش متاح',
      'ERROR: [youtube] abc: The uploader has not made this video available in your country': 'محتوى محجوب في بلدك',
      'ERROR: Postprocessing: ffmpeg not found. Please install or provide the path using --ffmpeg-location': 'مشكلة في الدمج',
      'OSError: [Errno 28] No space left on device': 'المساحة خلصت',
      'مفيش مساحة كفاية.': 'المساحة خلصت',
      'ERROR: [youtube] abc: Sign in to confirm you are not a bot. Use --cookies': 'يوتيوب طلب تأكيد',
      'ERROR: HTTP Error 429: Too Many Requests': 'يوتيوب طلب تأكيد',
      'java.io.IOException: Permission denied': 'مش قادر أكتب الملف',
      'إعداد «تنزيل على Wi-Fi فقط» شغّال، والجهاز مش متوصّل بـWi-Fi.': 'مفيش نت مناسب',
      'ConnectivityService: Neither user 10427 nor current process has android.permission.ACCESS_NETWORK_STATE.': 'صلاحية ناقصة في النظام',
    };

    cases.forEach((raw, expectedTitle) {
      test(expectedTitle, () {
        final info = ErrorMapper.describe(raw);
        expect(info.title, expectedTitle, reason: 'for: $raw');
        expect(info.message, isNotEmpty);
        expect(info.action, isNotNull);
      });
    });

    test('خطأ غير معروف بياخد رسالة عامة وبيحتفظ بالنص', () {
      final info = ErrorMapper.describe('ERROR: something odd happened');
      expect(info.title, 'التنزيل وقف');
      expect(info.action, isNotNull);
      expect(info.raw, contains('something odd'));
    });

    test('رسالة فاضية مابتكسرش حاجة', () {
      final info = ErrorMapper.describe(null);
      expect(info.title, 'التنزيل وقف');
      expect(info.raw, isEmpty);
    });
  });

  group('الجملة الودّية للمستخدم العادي', () {
    test('مفيش نت', () {
      expect(ErrorMapper.friendlyTitle('ERROR: <urlopen error [Errno -2] Name or service not known>'), 'مفيش نت');
      expect(ErrorMapper.friendlyTitle('SocketException: Connection reset by peer'), 'مفيش نت');
    });

    test('مفيش مساحة', () {
      expect(ErrorMapper.friendlyTitle('OSError: [Errno 28] No space left on device'), 'مفيش مساحة');
      expect(ErrorMapper.friendlyTitle('مفيش مساحة كفاية.'), 'مفيش مساحة');
    });

    test('أي حاجة تانية بترجع جملة واحدة قصيرة', () {
      const fallback = 'مش قادر أنزّل دلوقتي، جرّب تاني';
      expect(ErrorMapper.friendlyTitle('ERROR: unable to download video data: HTTP Error 403: Forbidden'), fallback);
      expect(ErrorMapper.friendlyTitle('ConnectivityService: Neither user 10427 nor current process has android.permission.ACCESS_NETWORK_STATE.'), fallback);
      expect(ErrorMapper.friendlyTitle(null), fallback);
    });

    test('الجملة الودّية مافهاش إنجليزي ولا كود خطأ', () {
      const raws = <String?>[
        'ERROR: unable to download video data: HTTP Error 403: Forbidden',
        'Postprocessing: ffmpeg not found',
        'java.io.IOException: Permission denied',
        null,
      ];
      for (final raw in raws) {
        final title = ErrorMapper.friendlyTitle(raw);
        expect(RegExp(r'[A-Za-z]').hasMatch(title), isFalse, reason: 'for: $raw');
        expect(title.contains('403'), isFalse);
      }
    });
  });

  group('تقرير الخطأ', () {
    test('فيه الإصدار والجهاز والخطأ، ومن غير روابط', () {
      final info = ErrorMapper.describe(
        'ERROR: HTTP Error 403: Forbidden for https://vimeo.com/secret123?t=9',
      );
      final report = ErrorMapper.report(
        info: info,
        appVersion: '0.1.0',
        device: 'samsung SM-A125F · أندرويد 13',
      );
      expect(report, contains('Safi 0.1.0'));
      expect(report, contains('samsung SM-A125F'));
      expect(report, contains('الموقع رفض الطلب'));
      expect(report, isNot(contains('youtube.com')));
      expect(report, isNot(contains('secret123')));
      expect(report, contains('[رابط]'));
    });

    test('من غير نص خطأ بيقول كده صريح', () {
      final report = ErrorMapper.report(
        info: ErrorMapper.describe(''),
        appVersion: '0.1.0',
        device: 'جهاز',
      );
      expect(report, contains('(مفيش تفاصيل من المحرك)'));
    });
  });
}
