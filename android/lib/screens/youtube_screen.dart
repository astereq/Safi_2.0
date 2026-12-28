import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../format_utils.dart';
import '../models/models.dart';
import '../services/search_window.dart';
import '../services/ytdlp_service.dart';
import '../services/youtube_links.dart';
import '../theme/app_theme.dart';

/// فيديو واحد في نتايج تاب يوتيوب، سواء جاي من قناة أو من بحث.
///
/// القناة والبحث بيرجّعوا نفس الحقول تقريبًا، فبنوحّدهم هنا مرة واحدة عشان
/// الشاشة تتعامل مع نوع واحد.
class YoutubeVideo {
  const YoutubeVideo({
    required this.id,
    required this.title,
    required this.url,
    required this.thumbnailUrl,
    this.durationSeconds,
    this.channel = '',
  });

  final String id;
  final String title;
  final String url;
  final String thumbnailUrl;
  final int? durationSeconds;
  final String channel;

  factory YoutubeVideo.fromPlaylistItem(PlaylistItem item, {String channel = ''}) => YoutubeVideo(
        id: item.id,
        title: item.title,
        url: item.url,
        thumbnailUrl: item.thumbnailUrl,
        durationSeconds: item.durationSeconds,
        channel: channel,
      );

  factory YoutubeVideo.fromSearchResult(SearchResult result) => YoutubeVideo(
        id: result.id,
        title: result.title,
        url: result.url,
        thumbnailUrl: result.thumbnailUrl,
        durationSeconds: result.durationSeconds,
        channel: result.uploader,
      );

  PlaylistItem toPlaylistItem() => PlaylistItem(
        id: id,
        title: title,
        url: url,
        durationSeconds: durationSeconds,
        thumbnailUrl: thumbnailUrl,
      );
}

/// الشاشات اللي التاب بيمر بيها.
enum YoutubeStage { entry, loading, results, batch }

/// تاب يوتيوب: تلزق قناة أو قائمة تشغيل أو تبحث، تختار فيديوهات، وتنزّلهم
/// مع بعض في الطابور.
///
/// الشاشة مابتعرفش حاجة عن المحرك ولا عن الطابور: بتاخد دوال من الأب
/// (`RootShell`) وبترجّعله العناصر المختارة، وده اللي بيخليها تتختبر لوحدها.
class YoutubeScreen extends StatefulWidget {
  const YoutubeScreen({
    super.key,
    required this.fetchPlaylist,
    required this.searchVideos,
    required this.onDownload,
    required this.batch,
    required this.tick,
    this.recent = const <RecentChannel>[],
    this.onRemember,
    this.onOpenQueue,
    this.initialStage = YoutubeStage.entry,
    this.initialVideos = const <YoutubeVideo>[],
    this.initialTitle = '',
  });

  /// سرد قناة أو قائمة تشغيل. بيرمي YtdlpUnavailable برسالة عربية لو فشل.
  final Future<PlaylistInfo> Function(String url, int limit) fetchPlaylist;

  /// بحث يوتيوب من غير أي مفتاح API.
  final Future<List<SearchResult>> Function(String query, int limit) searchVideos;

  /// بيضيف العناصر المختارة للطابور وبيرجّع صفوف التنزيل اللي اتضافت.
  final Future<List<DownloadItem>> Function(List<PlaylistItem> items) onDownload;

  /// صفوف التنزيل اللي طلعت من الشاشة دي، بيتحدّثوا من الأب.
  final List<DownloadItem> batch;

  /// بيتحرّك مع كل تحديث تقدّم، عشان شاشة «بينزلوا الآن» تفضل حيّة.
  final ValueListenable<int> tick;

  final List<RecentChannel> recent;
  final void Function(RecentChannel channel)? onRemember;
  final VoidCallback? onOpenQueue;

  /// للاختبار وللعرض: نبدأ من نتيجة جاهزة بدل ما نضرب الشبكة.
  final YoutubeStage initialStage;
  final List<YoutubeVideo> initialVideos;
  final String initialTitle;

  @override
  State<YoutubeScreen> createState() => _YoutubeScreenState();
}

class _YoutubeScreenState extends State<YoutubeScreen> {
  final TextEditingController _link = TextEditingController();
  final TextEditingController _query = TextEditingController();

  late YoutubeStage _stage = widget.initialStage;
  late List<YoutubeVideo> _videos = List<YoutubeVideo>.of(widget.initialVideos);
  late String _title = widget.initialTitle;
  final Set<String> _selected = <String>{};
  String? _error;
  String? _sourceUrl;
  int _limit = youtubePageSize;
  bool _loadingMore = false;

  @override
  void initState() {
    super.initState();
    if (_stage == YoutubeStage.results) {
      _selected.addAll(_videos.map((video) => video.id));
    }
  }

  @override
  void dispose() {
    _link.dispose();
    _query.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontSize: 12.5)),
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF1B1E23),
      ),
    );
  }

  /// لصق من الحافظة: المستخدم بيفتح الشاشة وعنده اللينك متنسّخ أصلًا.
  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) {
      _snack('الحافظة فاضية.');
      return;
    }
    _link.text = text;
    await _fetch();
  }

  /// سرد القناة أو قائمة التشغيل اللي في خانة اللينك.
  Future<void> _fetch({bool more = false}) async {
    final target = parseYoutubeTarget(_link.text);
    if (!target.ok) {
      setState(() {
        _error = target.problem;
        _stage = YoutubeStage.entry;
      });
      return;
    }
    final url = target.url!;
    final limit = more ? _limit + youtubePageSize : youtubePageSize;
    setState(() {
      _error = null;
      _loadingMore = more;
      if (!more) _stage = YoutubeStage.loading;
    });
    try {
      final playlist = await widget.fetchPlaylist(url, limit);
      if (!mounted) return;
      final videos = playlist.items
          .map((item) => YoutubeVideo.fromPlaylistItem(item, channel: playlist.title))
          .toList();
      setState(() {
        _sourceUrl = url;
        _limit = limit;
        _title = playlist.title;
        _stage = YoutubeStage.results;
        _loadingMore = false;
        if (more) {
          final known = _videos.map((video) => video.id).toSet();
          _videos = [
            ..._videos,
            ...videos.where((video) => !known.contains(video.id)),
          ];
        } else {
          _videos = videos;
          _selected
            ..clear()
            ..addAll(videos.map((video) => video.id));
        }
        if (_videos.isEmpty) {
          _error = 'مفيش فيديوهات في القناة دي أقدر أوصلها.';
          _stage = YoutubeStage.entry;
        }
      });
      if (!more && videos.isNotEmpty) {
        widget.onRemember?.call(RecentChannel(
          title: playlist.title.trim().isEmpty ? 'قناة' : playlist.title.trim(),
          url: url,
        ));
      }
    } on YtdlpUnavailable catch (error) {
      if (!mounted) return;
      setState(() {
        _stage = YoutubeStage.entry;
        _loadingMore = false;
        _error = botChallengeMessage(error.message) ?? error.message;
      });
    } finally {
      if (mounted && _loadingMore) setState(() => _loadingMore = false);
    }
  }

  /// بحث يوتيوب: `ytsearch` من غير أي مفتاح، فالنتايج بتيجي من نفس المحرك.
  Future<void> _search() async {
    final query = _query.text.trim();
    if (query.isEmpty) {
      setState(() => _error = 'اكتب اسم فيديو أو قناة عشان نبحث.');
      return;
    }
    setState(() {
      _error = null;
      _stage = YoutubeStage.loading;
    });
    try {
      final results = await widget.searchVideos(query, searchPageSize);
      if (!mounted) return;
      final videos = results.map(YoutubeVideo.fromSearchResult).toList();
      setState(() {
        _sourceUrl = null;
        _title = 'نتايج «$query»';
        _videos = videos;
        _selected
          ..clear()
          ..addAll(videos.map((video) => video.id));
        _stage = videos.isEmpty ? YoutubeStage.entry : YoutubeStage.results;
        if (videos.isEmpty) _error = 'مفيش نتايج للبحث ده.';
      });
    } on YtdlpUnavailable catch (error) {
      if (!mounted) return;
      setState(() {
        _stage = YoutubeStage.entry;
        _error = botChallengeMessage(error.message) ?? error.message;
      });
    }
  }

  Future<void> _download() async {
    final chosen = _videos
        .where((video) => _selected.contains(video.id))
        .map((video) => video.toPlaylistItem())
        .toList();
    if (chosen.isEmpty) return;
    final added = await widget.onDownload(chosen);
    if (!mounted) return;
    if (added.isEmpty) {
      _snack('مفيش حاجة اتضافت للطابور.');
      return;
    }
    setState(() => _stage = YoutubeStage.batch);
  }

  void _toggle(String id) {
    setState(() {
      if (!_selected.remove(id)) _selected.add(id);
    });
  }

  void _toggleAll() {
    setState(() {
      if (_selected.length == _videos.length) {
        _selected.clear();
      } else {
        _selected
          ..clear()
          ..addAll(_videos.map((video) => video.id));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SafiColors.background,
      body: SafiBackground(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(),
              Expanded(
                child: switch (_stage) {
                  YoutubeStage.entry => _entryBody(),
                  YoutubeStage.loading => _loadingBody(),
                  YoutubeStage.results => _resultsBody(),
                  YoutubeStage.batch => _batchBody(),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header() {
    final subtitle = switch (_stage) {
      YoutubeStage.entry => 'الصق رابط قناة أو قائمة تشغيل، أو ابحث بالاسم.',
      YoutubeStage.loading => 'بنجيب الفيديوهات…',
      YoutubeStage.results => 'اختار اللي انت عايزه ونزّلهم مع بعض.',
      YoutubeStage.batch => 'التنزيل بدأ، وتقدر تكمّل تصفّح.',
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 18, 0),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_forward_rounded, size: 20),
            color: SafiColors.muted,
            tooltip: 'رجوع',
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('يوتيوب', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
                const SizedBox(height: 3),
                Text(subtitle, style: SafiText.meta),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _loadingBody() => const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2, color: SafiColors.gold),
            ),
            SizedBox(height: 12),
            Text('بنجيب الفيديوهات…', style: TextStyle(fontSize: 11.5, color: SafiColors.muted)),
          ],
        ),
      );

  // ── حالة الدخول ──────────────────────────────────────────────────────
  Widget _entryBody() {
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        _FieldShell(
          icon: Icons.link_rounded,
          controller: _link,
          hint: 'https://youtube.com/@channel',
          actionLabel: 'هات',
          onAction: () => _fetch(),
          extra: IconButton(
            onPressed: _paste,
            icon: const Icon(Icons.content_paste_rounded, size: 15),
            color: SafiColors.muted,
            tooltip: 'لصق',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
            padding: EdgeInsets.zero,
          ),
        ),
        _FieldShell(
          icon: Icons.search_rounded,
          controller: _query,
          hint: 'ابحث عن فيديو أو قناة',
          actionLabel: 'بحث',
          onAction: _search,
          onSubmitted: (_) => _search(),
        ),
        if (_error != null)
          Container(
            margin: const EdgeInsets.fromLTRB(18, 12, 18, 0),
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: SafiColors.red.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: SafiColors.red.withValues(alpha: 0.32)),
            ),
            child: Text(
              _error!,
              style: const TextStyle(fontSize: 11, color: SafiColors.red, height: 1.6),
            ),
          ),
        if (widget.recent.isNotEmpty) ...[
          const _SectionLabel('قنوات اتفتحت قريبًا'),
          SizedBox(
            height: 104,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              itemCount: widget.recent.length,
              itemBuilder: (context, index) {
                final channel = widget.recent[index];
                return Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      _link.text = channel.url;
                      _fetch();
                    },
                    child: Container(
                      width: 104,
                      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                      decoration: BoxDecoration(
                        color: SafiColors.glass,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: SafiColors.edge),
                      ),
                      child: Column(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: SafiColors.surfaceAlt,
                              border: Border.all(color: SafiColors.line),
                            ),
                            child: const Icon(Icons.person_outline,
                                size: 16, color: SafiColors.muted),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            channel.title,
                            maxLines: 2,
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, height: 1.4),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
        Container(
          margin: const EdgeInsets.fromLTRB(18, 18, 18, 0),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: SafiColors.glass,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: SafiColors.edge),
          ),
          child: Row(
            children: [
              const Icon(Icons.info_outline_rounded, size: 15, color: SafiColors.muted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'بنجيب أول $youtubePageSize فيديو من القناة، وتقدر تجيب اللي بعدهم بزرار واحد. '
                  'القناة اللي فيها فيديوهات مخفية بنجيبها من قائمة الرفع بتاعتها عشان ماتضيعش.',
                  style: SafiText.meta.copyWith(fontSize: 10, height: 1.7),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── النتائج ─────────────────────────────────────────────────────────
  Widget _resultsBody() {
    final allSelected = _videos.isNotEmpty && _selected.length == _videos.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _title.isEmpty ? 'الفيديوهات' : _title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${fetchedCountLabel(_videos.length)} · اللي جبناه · '
                      '${_selected.length} محدد',
                      style: const TextStyle(fontSize: 10.5, color: SafiColors.gold),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: _videos.isEmpty ? null : _toggleAll,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 30),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: Icon(
                  allSelected ? Icons.check_box : Icons.check_box_outline_blank,
                  size: 15,
                  color: SafiColors.gold,
                ),
                label: Text(
                  allSelected ? 'إلغاء الكل' : 'حدد الكل',
                  style: const TextStyle(fontSize: 10.5, color: SafiColors.gold),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(top: 2, bottom: 8),
            itemCount: _videos.length,
            itemBuilder: (context, index) {
              final video = _videos[index];
              return _VideoRow(
                video: video,
                selected: _selected.contains(video.id),
                onTap: () => _toggle(video.id),
              );
            },
          ),
        ),
        if (_sourceUrl != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 0),
            child: TextButton(
              onPressed: _loadingMore ? null : () => _fetch(more: true),
              child: Text(
                _loadingMore ? 'بنجيب…' : 'هات $youtubePageSize كمان',
                style: const TextStyle(fontSize: 11.5, color: SafiColors.muted),
              ),
            ),
          ),
        Container(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
          decoration: const BoxDecoration(
            color: Color(0xF20C0E0D),
            border: Border(top: BorderSide(color: SafiColors.line)),
          ),
          child: _GoldButton(
            label: selectedButtonLabel(_selected.length),
            icon: Icons.file_download_outlined,
            onTap: _selected.isEmpty ? null : _download,
          ),
        ),
      ],
    );
  }

  // ── الدفعة اللي بتشتغل ──────────────────────────────────────────────
  Widget _batchBody() {
    return ValueListenableBuilder<int>(
      valueListenable: widget.tick,
      builder: (context, _, _) {
        final items = widget.batch;
        final done = items.where((item) => item.phase == DownloadPhase.done).length;
        final failed = items.where((item) => item.phase == DownloadPhase.failed).length;
        final total = items.isEmpty
            ? 0.0
            : items.fold<double>(
                    0,
                    (sum, item) =>
                        sum +
                        switch (item.phase) {
                          DownloadPhase.done => 100.0,
                          DownloadPhase.failed || DownloadPhase.cancelled => 100.0,
                          _ => item.percent,
                        },
                  ) /
                items.length;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('بينزلوا الآن',
                            style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Text(
                          '${items.length} فيديو في الطابور · $done خلص'
                          '${failed > 0 ? ' · $failed فشل' : ''}',
                          style: SafiText.meta,
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${total.round()}٪',
                    style: const TextStyle(
                        fontSize: 19, fontWeight: FontWeight.w800, color: SafiColors.gold),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: total / 100,
                  minHeight: 6,
                  backgroundColor: SafiColors.surfaceAlt,
                  valueColor: const AlwaysStoppedAnimation<Color>(SafiColors.gold),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.only(top: 4, bottom: 8),
                itemCount: items.length,
                itemBuilder: (context, index) => _BatchRow(item: items[index]),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
              decoration: const BoxDecoration(
                color: Color(0xF20C0E0D),
                border: Border(top: BorderSide(color: SafiColors.line)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => setState(() => _stage = YoutubeStage.entry),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: SafiColors.muted,
                        side: const BorderSide(color: SafiColors.line),
                        minimumSize: const Size.fromHeight(46),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text('فيديوهات تانية',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _GoldButton(
                      label: 'افتح الطابور',
                      icon: Icons.list_alt_rounded,
                      onTap: widget.onOpenQueue,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// خانة نص بشكل زجاجي، ومعاها زرار ذهبي صغير على الشمال.
class _FieldShell extends StatelessWidget {
  const _FieldShell({
    required this.icon,
    required this.controller,
    required this.hint,
    required this.actionLabel,
    required this.onAction,
    this.onSubmitted,
    this.extra,
  });

  final IconData icon;
  final TextEditingController controller;
  final String hint;
  final String actionLabel;
  final VoidCallback onAction;
  final ValueChanged<String>? onSubmitted;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 12, 18, 0),
      padding: const EdgeInsets.fromLTRB(10, 4, 12, 4),
      decoration: BoxDecoration(
        color: SafiColors.glass,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: SafiColors.edge),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: SafiColors.muted),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: controller,
              onSubmitted: onSubmitted,
              textInputAction: TextInputAction.go,
              keyboardType: TextInputType.url,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 12, color: SafiColors.text),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: hint,
                hintTextDirection: TextDirection.ltr,
                hintStyle: const TextStyle(fontSize: 11.5, color: Color(0xFF6B7078)),
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ),
          ?extra,
          const SizedBox(width: 4),
          InkWell(
            onTap: onAction,
            borderRadius: BorderRadius.circular(99),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(
                color: SafiColors.goldDim,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: const Color(0x55E4B65C)),
              ),
              child: Text(
                actionLabel,
                style: const TextStyle(
                    fontSize: 10.5, fontWeight: FontWeight.w700, color: SafiColors.gold),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
        child: Text(text, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
      );
}

/// صف فيديو في النتائج: صورة ومدتها، العنوان، القناة، ومربع التحديد.
class _VideoRow extends StatelessWidget {
  const _VideoRow({required this.video, required this.selected, required this.onTap});

  final YoutubeVideo video;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 5, 18, 5),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: selected ? SafiColors.gold.withValues(alpha: 0.08) : SafiColors.glass,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? SafiColors.gold.withValues(alpha: 0.35) : SafiColors.edge,
            ),
          ),
          child: Row(
            children: [
              _Thumb(url: video.thumbnailUrl, durationSeconds: video.durationSeconds),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      video.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, height: 1.45),
                    ),
                    if (video.channel.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        video.channel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 9.5, color: SafiColors.muted),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: selected ? SafiColors.gold : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: selected ? SafiColors.gold : SafiColors.line,
                    width: 1.4,
                  ),
                ),
                child: selected
                    ? const Icon(Icons.check_rounded, size: 14, color: Color(0xFF151008))
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// صورة مصغّرة بمدة الفيديو. لو الصورة مش راضية تحمّل بنعرض مربع داكن.
class _Thumb extends StatelessWidget {
  const _Thumb({required this.url, this.durationSeconds});

  final String url;
  final int? durationSeconds;

  static const double width = 92;
  static const double height = 52;

  @override
  Widget build(BuildContext context) {
    final duration = formatDuration(durationSeconds ?? 0);
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: SizedBox(
              width: width,
              height: height,
              child: url.isEmpty
                  ? const _ThumbPlaceholder()
                  : Image.network(
                      url,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stack) => const _ThumbPlaceholder(),
                    ),
            ),
          ),
          if (duration.isNotEmpty)
            Positioned(
              left: 4,
              bottom: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
                decoration: BoxDecoration(
                  color: const Color(0xCC000000),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  duration,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(fontSize: 8, color: Color(0xFFEFEAE1)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// اللي بيظهر مكان الصورة وهي مش موجودة: مربع داكن وأيقونة تشغيل خفيفة.
class _ThumbPlaceholder extends StatelessWidget {
  const _ThumbPlaceholder();

  @override
  Widget build(BuildContext context) => const ColoredBox(
        color: Color(0xFF23262B),
        child: Center(
          child: Icon(Icons.play_arrow_rounded, size: 18, color: Color(0x66F4F0E8)),
        ),
      );
}

/// صف فيديو في شاشة الدفعة: شريط تقدّم لوحده لكل واحد.
class _BatchRow extends StatelessWidget {
  const _BatchRow({required this.item});

  final DownloadItem item;

  @override
  Widget build(BuildContext context) {
    final (stateText, color) = switch (item.phase) {
      DownloadPhase.queued => ('في الانتظار', SafiColors.muted),
      DownloadPhase.running => ('بينزل', SafiColors.gold),
      DownloadPhase.paused => ('متوقف', SafiColors.gold),
      DownloadPhase.done => ('خلص واتحفظ في المكتبة', SafiColors.green),
      DownloadPhase.failed => ('فشل', SafiColors.red),
      DownloadPhase.cancelled => ('ملغي', SafiColors.muted),
    };
    final detail = switch (item.phase) {
      DownloadPhase.running => [
          if (item.expectedBytes != null && item.expectedBytes! > 0)
            'من ${formatBytes(item.expectedBytes)}',
          if (item.speedBytesPerSecond != null) formatSpeed(item.speedBytesPerSecond),
        ].join(' · '),
      DownloadPhase.done => formatBytes(item.expectedBytes),
      DownloadPhase.failed => item.message ?? 'التنزيل وقف قبل ما يخلص.',
      _ => 'بعد اللي قبله',
    };
    final progress = item.phase == DownloadPhase.done || item.phase == DownloadPhase.failed
        ? 1.0
        : (item.percent / 100).clamp(0.0, 1.0);

    return Container(
      margin: const EdgeInsets.fromLTRB(18, 5, 18, 5),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: SafiColors.glass,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: SafiColors.edge),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(
                switch (item.phase) {
                  DownloadPhase.done => Icons.check_circle_rounded,
                  DownloadPhase.failed => Icons.error_outline_rounded,
                  DownloadPhase.queued => Icons.schedule_rounded,
                  _ => Icons.file_download_outlined,
                },
                size: 15,
                color: color,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
              ),
              if (item.phase == DownloadPhase.running)
                Text(
                  '${item.percent.round()}٪',
                  style: const TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w800, color: SafiColors.gold),
                ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 4,
              backgroundColor: SafiColors.surfaceAlt,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              '$stateText${detail.isEmpty ? '' : ' · $detail'}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 9.5, color: SafiColors.muted, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

/// الزرار الذهبي الأساسي في الشاشة.
class _GoldButton extends StatelessWidget {
  const _GoldButton({required this.label, required this.onTap, this.icon});

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: 46,
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFFF0CB86), SafiColors.gold]),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 17, color: const Color(0xFF151008)),
                const SizedBox(width: 7),
              ],
              Text(
                label,
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF151008)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
