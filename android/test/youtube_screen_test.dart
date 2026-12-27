import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/screens/youtube_screen.dart';
import 'package:safi_app/services/ytdlp_service.dart';

Widget host(Widget child) => MaterialApp(
      home: Directionality(textDirection: TextDirection.rtl, child: child),
    );

const List<YoutubeVideo> sample = <YoutubeVideo>[
  YoutubeVideo(
    id: 'a1',
    title: 'الدرس الأول — المونتاج من الصفر',
    url: 'https://www.youtube.com/watch?v=a1',
    thumbnailUrl: '',
    durationSeconds: 2521,
    channel: 'مدرسة المونتاج',
  ),
  YoutubeVideo(
    id: 'a2',
    title: 'الدرس الثاني — القص والانتقالات',
    url: 'https://www.youtube.com/watch?v=a2',
    thumbnailUrl: '',
    durationSeconds: 2330,
    channel: 'مدرسة المونتاج',
  ),
  YoutubeVideo(
    id: 'a3',
    title: 'أفضل إعدادات التصدير',
    url: 'https://www.youtube.com/watch?v=a3',
    thumbnailUrl: '',
    durationSeconds: 972,
    channel: 'مدرسة المونتاج',
  ),
];

void main() {
  group('شاشة يوتيوب — النتائج والتحديد', () {
    testWidgets('كل الفيديوهات متحددة من الأول والزرار بيعدّهم', (tester) async {
      await tester.pumpWidget(host(YoutubeScreen(
        fetchPlaylist: (url, limit) async => const PlaylistInfo(title: '', items: []),
        searchVideos: (query, limit) async => const <SearchResult>[],
        onDownload: (items) async => const <DownloadItem>[],
        batch: const <DownloadItem>[],
        tick: ValueNotifier<int>(0),
        initialStage: YoutubeStage.results,
        initialVideos: sample,
        initialTitle: 'مدرسة المونتاج',
      )));
      await tester.pump();

      expect(find.text('نزّل المحدد (3)'), findsOneWidget);
      expect(find.textContaining('3 محدد'), findsOneWidget);

      await tester.tap(find.text('أفضل إعدادات التصدير'));
      await tester.pump();
      expect(find.text('نزّل المحدد (2)'), findsOneWidget);

      await tester.tap(find.text('حدد الكل'));
      await tester.pump();
      expect(find.text('نزّل المحدد (3)'), findsOneWidget);

      await tester.tap(find.text('إلغاء الكل'));
      await tester.pump();
      expect(find.text('اختار فيديو الأول'), findsOneWidget);
    });

    testWidgets('الزرار بيبعت المختار بس للطابور', (tester) async {
      List<PlaylistItem> sent = const <PlaylistItem>[];
      await tester.pumpWidget(host(YoutubeScreen(
        fetchPlaylist: (url, limit) async => const PlaylistInfo(title: '', items: []),
        searchVideos: (query, limit) async => const <SearchResult>[],
        onDownload: (items) async {
          sent = items;
          return <DownloadItem>[
            DownloadItem(
              id: 'x1',
              title: items.first.title,
              label: '1080p · MP4',
              phase: DownloadPhase.queued,
            ),
          ];
        },
        batch: <DownloadItem>[],
        tick: ValueNotifier<int>(0),
        initialStage: YoutubeStage.results,
        initialVideos: sample,
        initialTitle: 'مدرسة المونتاج',
      )));
      await tester.pump();

      await tester.tap(find.text('الدرس الأول — المونتاج من الصفر'));
      await tester.pump();
      await tester.tap(find.text('نزّل المحدد (2)'));
      await tester.pumpAndSettle();

      expect(sent.length, 2);
      expect(sent.map((item) => item.id), containsAll(<String>['a2', 'a3']));
      // بعد الإضافة بنروح لشاشة الدفعة.
      expect(find.text('بيتنزّلوا الآن'), findsOneWidget);
    });
  });

  group('شاشة يوتيوب — الدخول', () {
    testWidgets('لينك قناة بيتحوّل ويتبعت للمحرك صح', (tester) async {
      String? requested;
      final remembered = <RecentChannel>[];
      await tester.pumpWidget(host(YoutubeScreen(
        fetchPlaylist: (url, limit) async {
          requested = url;
          return const PlaylistInfo(title: 'مدرسة المونتاج', items: <PlaylistItem>[
            PlaylistItem(id: 'b1', title: 'فيديو', url: 'https://www.youtube.com/watch?v=b1'),
          ]);
        },
        searchVideos: (query, limit) async => const <SearchResult>[],
        onDownload: (items) async => const <DownloadItem>[],
        batch: const <DownloadItem>[],
        tick: ValueNotifier<int>(0),
        onRemember: remembered.add,
      )));
      await tester.pump();

      await tester.enterText(find.byType(TextField).first, 'https://www.youtube.com/@montage');
      await tester.tap(find.text('هات'));
      await tester.pumpAndSettle();

      expect(requested, 'https://www.youtube.com/@montage/videos');
      expect(remembered.single.title, 'مدرسة المونتاج');
      expect(find.text('نزّل المحدد (1)'), findsOneWidget);
    });

    testWidgets('لينك فيديو واحد بيطلع رسالة عربية بدل ما يفضل يستنى', (tester) async {
      var calls = 0;
      await tester.pumpWidget(host(YoutubeScreen(
        fetchPlaylist: (url, limit) async {
          calls++;
          return const PlaylistInfo(title: '', items: []);
        },
        searchVideos: (query, limit) async => const <SearchResult>[],
        onDownload: (items) async => const <DownloadItem>[],
        batch: const <DownloadItem>[],
        tick: ValueNotifier<int>(0),
      )));
      await tester.pump();

      await tester.enterText(find.byType(TextField).first, 'https://youtu.be/abcdefghijk');
      await tester.tap(find.text('هات'));
      await tester.pumpAndSettle();

      expect(calls, 0);
      expect(find.textContaining('فيديو واحد'), findsOneWidget);
    });

    testWidgets('فشل المحرك بيظهر بالعربي في الشاشة', (tester) async {
      await tester.pumpWidget(host(YoutubeScreen(
        fetchPlaylist: (url, limit) async => throw const YtdlpUnavailable(
          'Sign in to confirm you are not a bot',
        ),
        searchVideos: (query, limit) async => const <SearchResult>[],
        onDownload: (items) async => const <DownloadItem>[],
        batch: const <DownloadItem>[],
        tick: ValueNotifier<int>(0),
      )));
      await tester.pump();

      await tester.enterText(find.byType(TextField).first, 'https://www.youtube.com/@x');
      await tester.tap(find.text('هات'));
      await tester.pumpAndSettle();

      expect(find.textContaining('مش بوت'), findsOneWidget);
    });

    testWidgets('البحث بيبعت الكلمة وبيعرض النتايج', (tester) async {
      String? query;
      await tester.pumpWidget(host(YoutubeScreen(
        fetchPlaylist: (url, limit) async => const PlaylistInfo(title: '', items: []),
        searchVideos: (q, limit) async {
          query = q;
          return const <SearchResult>[
            SearchResult(
              id: 's1',
              title: 'نتيجة بحث',
              url: 'https://www.youtube.com/watch?v=s1',
              thumbnailUrl: '',
              uploader: 'قناة',
            ),
          ];
        },
        onDownload: (items) async => const <DownloadItem>[],
        batch: const <DownloadItem>[],
        tick: ValueNotifier<int>(0),
      )));
      await tester.pump();

      await tester.enterText(find.byType(TextField).last, 'مونتاج');
      await tester.tap(find.text('بحث'));
      await tester.pumpAndSettle();

      expect(query, 'مونتاج');
      expect(find.text('نتايج «مونتاج»'), findsOneWidget);
      expect(find.text('نزّل المحدد (1)'), findsOneWidget);
    });

    testWidgets('قناة فاضية بتقول مفيش فيديوهات', (tester) async {
      await tester.pumpWidget(host(YoutubeScreen(
        fetchPlaylist: (url, limit) async => const PlaylistInfo(title: 'قناة', items: []),
        searchVideos: (query, limit) async => const <SearchResult>[],
        onDownload: (items) async => const <DownloadItem>[],
        batch: const <DownloadItem>[],
        tick: ValueNotifier<int>(0),
      )));
      await tester.pump();

      await tester.enterText(find.byType(TextField).first, 'https://www.youtube.com/@empty');
      await tester.tap(find.text('هات'));
      await tester.pumpAndSettle();

      expect(find.textContaining('مفيش فيديوهات'), findsOneWidget);
    });
  });

  group('شاشة يوتيوب — الدفعة', () {
    testWidgets('بينعرض تقدّم كل فيديو لوحده والنسبة الإجمالية', (tester) async {
      final batch = <DownloadItem>[
        DownloadItem(
          id: 'q1',
          title: 'الدرس الأول',
          label: '1080p · MP4',
          phase: DownloadPhase.done,
          percent: 100,
          expectedBytes: 50541363,
        ),
        DownloadItem(
          id: 'q2',
          title: 'الدرس الثاني',
          label: '1080p · MP4',
          phase: DownloadPhase.running,
          percent: 62,
          expectedBytes: 41733324,
        ),
        DownloadItem(
          id: 'q3',
          title: 'الدرس الثالث',
          label: '1080p · MP4',
          phase: DownloadPhase.queued,
        ),
      ];
      await tester.pumpWidget(host(YoutubeScreen(
        fetchPlaylist: (url, limit) async => const PlaylistInfo(title: '', items: []),
        searchVideos: (query, limit) async => const <SearchResult>[],
        onDownload: (items) async => const <DownloadItem>[],
        batch: batch,
        tick: ValueNotifier<int>(0),
        initialStage: YoutubeStage.batch,
      )));
      await tester.pump();

      expect(find.text('بيتنزّلوا الآن'), findsOneWidget);
      expect(find.textContaining('1 خلص'), findsOneWidget);
      expect(find.text('62٪'), findsOneWidget);
      expect(find.textContaining('بيتنزّل'), findsWidgets);
      expect(find.textContaining('في الانتظار'), findsWidgets);
      expect(find.text('افتح الطابور'), findsOneWidget);
    });
  });
}
