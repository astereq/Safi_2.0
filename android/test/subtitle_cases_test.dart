import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/subtitles.dart';
import 'package:safi_app/services/ytdlp_service.dart';
import 'package:safi_app/widgets/format_sheet.dart';

/// تلات فيديوهات، تلات حالات ترجمة. كل واحد لازم يقول حقيقته، ومفيش رسالة
/// عامة واحدة تغطي التلاتة.
MediaInfo _media(List<SubtitleTrack> tracks) => MediaInfo(
      title: 'فيديو',
      uploader: 'قناة',
      source: 'youtube',
      durationSeconds: 120,
      formats: const <FormatOption>[
        FormatOption(id: '22', label: '720p', sub: 'MP4', kind: FormatKind.video, height: 720, formatId: '22'),
      ],
      subtitles: tracks,
    );

Future<void> _openSheet(WidgetTester tester, MediaInfo media) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () => showFormatSheet(
                  context: context,
                  media: media,
                  folder: 'Safi',
                  folders: SaveFolders.fallback,
                  onStart: (option, extras, subtitle) {},
                ),
                child: const Text('افتح'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('افتح'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('الترجمة'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('فيديو بترجمة منشورة: بتظهر بلغاتها من غير «تلقائي»', (tester) async {
    await _openSheet(
      tester,
      _media(const <SubtitleTrack>[
        SubtitleTrack(code: 'ar', name: 'Arabic', url: 'https://example.com/ar.vtt'),
        SubtitleTrack(code: 'en', name: 'English', url: 'https://example.com/en.vtt'),
      ]),
    );

    expect(find.text('العربية'), findsOneWidget);
    expect(find.text('الإنجليزية'), findsOneWidget);
    expect(find.textContaining('تلقائي'), findsNothing);
    expect(find.text('الفيديو ده مفيهوش ترجمة.'), findsNothing);
    // «بدون» مرة في قيمة الصف ومرة كأول اختيار لما فيه لغات.
    expect(find.text('بدون'), findsNWidgets(2));
  });

  testWidgets('فيديو بترجمة تلقائية بس: بتظهر ومعلّمة تلقائي', (tester) async {
    await _openSheet(
      tester,
      _media(const <SubtitleTrack>[
        SubtitleTrack(code: 'ar', name: 'Arabic', auto: true, url: 'https://example.com/ar.json3'),
      ]),
    );

    expect(find.text('العربية · تلقائي'), findsOneWidget);
    expect(find.text('العربية'), findsNothing);
    expect(find.text('الفيديو ده مفيهوش ترجمة.'), findsNothing);
  });

  testWidgets('فيديو من غير ترجمة أصلًا: بيقول كده بصراحة ومفيش اختيارات', (tester) async {
    await _openSheet(tester, _media(const <SubtitleTrack>[]));

    expect(find.text('الفيديو ده مفيهوش ترجمة.'), findsOneWidget);
    // قيمة الصف بتفضل «بدون»، ومفيش لغات تختارها تحتها.
    expect(find.text('بدون'), findsOneWidget);
    expect(find.textContaining('· تلقائي'), findsNothing);
  });

  testWidgets('اللغات اللي بتوصل متأخرة بتظهر والشيت مفتوح', (tester) async {
    final notifier = ValueNotifier<MediaInfo?>(_media(const <SubtitleTrack>[]));
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showFormatSheet(
                    context: context,
                    media: _media(const <SubtitleTrack>[]),
                    folder: 'Safi',
                    folders: SaveFolders.fallback,
                    mediaNotifier: notifier,
                    onStart: (option, extras, subtitle) {},
                  ),
                  child: const Text('افتح'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الترجمة'));
    await tester.pumpAndSettle();
    expect(find.text('الفيديو ده مفيهوش ترجمة.'), findsOneWidget);

    // الترجمة بتوصل بعد كده من المحرك، زي ما بيحصل على الجهاز.
    notifier.value = _media(const <SubtitleTrack>[
      SubtitleTrack(code: 'ar', name: 'Arabic', auto: true, url: 'https://example.com/ar.json3'),
    ]);
    await tester.pumpAndSettle();

    expect(find.text('العربية · تلقائي'), findsOneWidget);
    expect(find.text('الفيديو ده مفيهوش ترجمة.'), findsNothing);
  });

  test('اختيار اللغة بيمشي مع العنصر ويترجع بعد إعادة التشغيل', () {
    final item = DownloadItem(
      id: 'x',
      title: 'فيديو',
      label: '720p',
      phase: DownloadPhase.done,
      subtitle: const SubtitleTrack(code: 'ar', name: 'Arabic', url: 'https://example.com/ar.vtt'),
      subtitlePath: 'Movies/Safi/فيديو.ar.vtt',
    );
    final again = DownloadItem.fromJson(item.toJson());
    expect(again.subtitle?.code, 'ar');
    expect(again.subtitlePath, 'Movies/Safi/فيديو.ar.vtt');
    expect(again.subtitleTracks, isEmpty);
  });

  testWidgets('١٦٠ لغة: بيعرض ١٢ وزرار «كل اللغات»، والاختيار البعيد بيفضل ظاهر', (tester) async {
    final tracks = <SubtitleTrack>[
      const SubtitleTrack(code: 'ar', name: 'Arabic', auto: true, url: 'https://example.com/ar'),
      const SubtitleTrack(code: 'en', name: 'English', url: 'https://example.com/en'),
      for (var i = 0; i < 158; i++)
        SubtitleTrack(code: 'x$i', name: 'Language $i', auto: true, url: 'https://example.com/$i'),
    ];
    await _openSheet(tester, _media(tracks));

    // العربي والإنجليزي ظاهرين في الأول، والباقي مقصوص على ١٢.
    expect(find.text('العربية · تلقائي'), findsOneWidget);
    expect(find.text('الإنجليزية'), findsOneWidget);
    expect(find.text('كل اللغات (160)'), findsOneWidget);

    await tester.ensureVisible(find.text('كل اللغات (160)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('كل اللغات (160)'));
    await tester.pumpAndSettle();
    expect(find.text('كل اللغات (160)'), findsNothing);
    expect(find.text('Language 157 · تلقائي'), findsOneWidget);
  });
}
