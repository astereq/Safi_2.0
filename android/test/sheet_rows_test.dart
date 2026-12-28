import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/ytdlp_service.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/format_sheet.dart';

/// فيديو بست جودات، زي اللي في لقطة المستخدم: القايمة أطول من الشاشة، فكان
/// بيدوس تنزيل والزرار بيقول 1080p والصفوف اللي قدامه 360p و240p و144p.
MediaInfo _sixQualities() => const MediaInfo(
      title: 'A1 English Listening Practice - Language Learning',
      uploader: 'قناة',
      source: 'youtube',
      durationSeconds: 223,
      formats: [
        FormatOption(
          id: 'v1080',
          label: '1080p',
          sub: '1080p · 90 م.ب',
          kind: FormatKind.video,
          height: 1080,
          sizeBytes: 90000000,
          formatId: 'v1080',
        ),
        FormatOption(
          id: 'v720',
          label: '720p',
          sub: '720p · 45 م.ب',
          kind: FormatKind.video,
          height: 720,
          sizeBytes: 45000000,
          formatId: 'v720',
        ),
        FormatOption(
          id: 'v480',
          label: '480p',
          sub: '480p · 22 م.ب',
          kind: FormatKind.video,
          height: 480,
          sizeBytes: 22000000,
          formatId: 'v480',
        ),
        FormatOption(
          id: 'v360',
          label: '360p',
          sub: '360p · 12 م.ب',
          kind: FormatKind.video,
          height: 360,
          sizeBytes: 12000000,
          formatId: 'v360',
        ),
        FormatOption(
          id: 'v240',
          label: '240p',
          sub: '240p · 7 م.ب',
          kind: FormatKind.video,
          height: 240,
          sizeBytes: 7000000,
          formatId: 'v240',
        ),
        FormatOption(
          id: 'v144',
          label: '144p',
          sub: '144p · 3 م.ب',
          kind: FormatKind.video,
          height: 144,
          sizeBytes: 3000000,
          formatId: 'v144',
        ),
        FormatOption(
          id: 'm4a',
          label: 'M4A',
          sub: 'بدون تحويل · 3.5 م.ب',
          kind: FormatKind.audio,
          sizeBytes: 3500000,
          audioFormat: 'm4a',
        ),
      ],
    );

Future<void> _open(WidgetTester tester, MediaInfo media, {bool watch = true}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showFormatSheet(
              context: context,
              media: media,
              folder: 'Movies/Safi',
              folders: SaveFolders.fallback,
              onStart: (option, extras, subtitle, {embedSubtitle = false}) {},
              onPrepareWatch: watch ? (option, onProgress) async => '/tmp/x.mp4' : null,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  // مفتاح الترجمة مقفول افتراضيًا، فمفيش أي حاجة عن الترجمة في الشيت.
  expect(find.text('عاوز الفيديو مترجم؟'), findsOneWidget);
  expect(find.byKey(const ValueKey<String>('subtitle-switch')), findsOneWidget);
}

void main() {
  testWidgets('الزرار والخيار اللي قدامه بيتفقوا: الأعلى جودة فوق والقايمة قصيرة',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _open(tester, _sixQualities());

    // الزرار بيقول 1080p، وأول صف في القايمة 1080p برضه.
    expect(find.textContaining('تنزيل · 1080p'), findsOneWidget);
    expect(find.text('1080p'), findsOneWidget);
    // الجودات الواطية مش مربوطة فوق بعض: ورا «جودات أقل».
    expect(find.text('144p'), findsNothing);
    expect(find.textContaining('جودات أقل'), findsOneWidget);
  });

  testWidgets('«جودات أقل» بتفتح الباقي، والمختار بيفضل ظاهر بعد ما تتقفل',
      (tester) async {
    // شاشة طويلة: الاختبار بيلف على القايمة المفتوحة كلها من غير سكرول،
    // والخط في الاختبار مش خط التطبيق فالصفوف أطول.
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _open(tester, _sixQualities());
    await tester.tap(find.textContaining('جودات أقل'));
    await tester.pumpAndSettle();
    expect(find.text('144p'), findsOneWidget);

    // نختار 144p وبعدين نقفل القايمة: الاختيار مايختفيش والزرار بيقول عليه.
    await tester.tap(find.text('144p'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('جودات أقل'));
    await tester.pumpAndSettle();
    expect(find.text('144p'), findsOneWidget, reason: 'المختار بيفضل ظاهر');
    expect(find.textContaining('تنزيل · 144p'), findsOneWidget);
  });

  testWidgets('لو اختار جودة بنفسه، صف المشاهدة بيمشي على اختياره', (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _open(tester, _sixQualities());
    await tester.tap(find.text('720p'));
    await tester.pumpAndSettle();
    expect(find.text('شاهد دلوقتي'), findsOneWidget);
    expect(find.text('720p · بدون تنزيل'), findsOneWidget);
    expect(find.text('144p · بدون تنزيل'), findsNothing);
  });

  testWidgets('صف المشاهدة بيسمّي الجودة اللي هيشغّلها', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _open(tester, _sixQualities());
    // العنوان كلام: مفيش رقم تاني جنب رقم الزرار.
    expect(find.text('شاهد دلوقتي (أسرع جودة)'), findsOneWidget);
    expect(find.textContaining('شاهد دلوقتي · '), findsNothing);
    // والجودة اللي هتشتغل مكتوبة خفيفة في آخر الصف.
    expect(find.text('144p · بدون تنزيل'), findsOneWidget);
  });
}
