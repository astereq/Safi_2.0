import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/download_options.dart';
import 'package:safi_app/services/ytdlp_service.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/format_sheet.dart';

MediaInfo _media() => const MediaInfo(
      title: 'فيديو',
      uploader: 'قناة',
      source: 'https://youtu.be/demo',
      durationSeconds: 300,
      formats: [
        FormatOption(
          id: 'v1',
          label: '720p',
          sub: 'MP4',
          kind: FormatKind.video,
          height: 720,
          sizeBytes: 20 * 1024 * 1024,
        ),
      ],
    );

Future<void> _open(
  WidgetTester tester, {
  required Future<List<SubtitleLanguage>> Function(String) probe,
  required void Function(FormatOption, List<DownloadOption>) onStart,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showFormatSheet(
              context: context,
              media: _media(),
              folder: 'Movies/Safi',
              folders: SaveFolders.fallback,
              url: 'https://youtu.be/demo',
              subtitleProbe: probe,
              onStart: onStart,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('ترجمة'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('اللغات اللي المحرك رجّعها بس هي اللي بتظهر', (tester) async {
    tester.view.physicalSize = const Size(390, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _open(
      tester,
      probe: (link) async => const [
        SubtitleLanguage(code: 'ar', name: 'العربية'),
        SubtitleLanguage(code: 'en', name: 'English'),
      ],
      onStart: (option, extras) {},
    );

    expect(find.text('العربية'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    expect(find.text('فرنسي'), findsNothing);
    expect(find.text('تختار لغة والتنزيل يبدأ على طول.'), findsOneWidget);
  });

  test('اللغة المختارة بتتحول لفلاجز الترجمة الصح', () {
    final extras = subtitleOptionsForCode('ar', embed: true);
    expect(extras.firstWhere((o) => o.key == '--sub-langs').value, 'ar');
    expect(extras.any((o) => o.key == '--write-subs'), isTrue);
    expect(extras.any((o) => o.key == '--write-auto-subs'), isTrue);
    expect(extras.any((o) => o.key == '--embed-subs'), isTrue);
    // جوّه الفيديو مقفول: مفيش --embed-subs، والملف بينزل جنبه.
    expect(
      subtitleOptionsForCode('en', embed: false).any((o) => o.key == '--embed-subs'),
      isFalse,
    );
    // بدون لغة: مفيش أي فلاج ترجمة خالص.
    expect(subtitleOptionsForCode(''), isEmpty);
    expect(subtitleOptionsForCode('   '), isEmpty);
  });

  testWidgets('فحص الترجمة لو فشل بيقول كده والتنزيل بيكمل من غيره', (tester) async {
    tester.view.physicalSize = const Size(390, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    List<DownloadOption>? got;
    await _open(
      tester,
      probe: (link) async => throw const YtdlpUnavailable('الرابط مش متاح.'),
      onStart: (option, extras) => got = extras,
    );

    expect(find.text('الرابط مش متاح. تقدر تنزّل من غير ترجمة.'), findsOneWidget);
    expect(find.text('إعادة المحاولة'), findsOneWidget);

    // الزرار الأساسي لسه بيبدأ التنزيل، ومن غير أي فلاج ترجمة.
    await tester.ensureVisible(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('تنزيل').last);
    await tester.pumpAndSettle();
    expect(got, isNotNull);
    expect(got!.any((o) => o.key == '--sub-langs'), isFalse);
  });
}
