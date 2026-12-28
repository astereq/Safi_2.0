import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../format_utils.dart';
import '../models/models.dart';
import '../screens/player_screen.dart';
import '../services/download_options.dart';
import '../services/subtitles.dart';
import '../services/watch_prepare.dart';
import '../services/ytdlp_service.dart';
import '../theme/app_theme.dart';

/// شيت اختيار الجودة، بأسلوب «زجاج».
///
/// العرض بس اللي اتغيّر: مفتاح فيديو/صوت فوق، كل خيار في صف بيقول هو إيه وحجمه
/// المتوقع، والخيار المختار معلّم بوضوح، وزرار تأكيد واحد تحت.
/// القيم اللي بتتبعت للمحرك (`formatId` والأرقام) زي ما هي بالظبط.
Future<void> showFormatSheet({
  required BuildContext context,
  required MediaInfo media,
  required String folder,
  required SaveFolders folders,
  required void Function(FormatOption option, List<DownloadOption> extras, SubtitleTrack? subtitle) onStart,
  bool preferAudio = false,
  /// تجهيز نسخة للمشاهدة جوّه التطبيق. بيتبعت الـoption وبيرجع مسار الملف.
  Future<String> Function(FormatOption option, void Function(double percent) onProgress)?
      onPrepareWatch,
  ValueListenable<MediaInfo?>? mediaNotifier,
}) {
  // القوايم بتتحسب جوّه الباني كل مرة، عشان تحديث الجودات اللي بيوصل من
  // المحرك يغيّر اللي معروض على طول والشيت مفتوح.
  List<FormatOption> audio = const <FormatOption>[];
  List<FormatOption> video = const <FormatOption>[];
  FormatOption? selected;
  FormatKind tab = FormatKind.video;
  bool hasBoth = false;
  bool seeded = false;
  StateSetter? refresh;

  // خيارات إضافية بتتبني في دوال نقية في download_options.dart.
  bool trimOpen = false;
  // الترجمة اللي المستخدم اختارها مع التنزيل. null = بدون.
  bool subtitleOpen = false;
  SubtitleTrack? subtitleChoice;
  // فيديوهات يوتيوب بترجّع أحيانًا ١٦٠ لغة تلقائية. بنعرض أول ١٢ بس
  // وورا زرار «كل اللغات»، عشان الشيت مايبقاش لستة مالهاش آخر.
  bool subtitleAll = false;
  const int subtitleShown = 12;
  // حالة التجهيز للمشاهدة: بيتجهّز دلوقتي، نسبته، وخطأه لو فشل.
  bool preparing = false;
  double? preparePercent;
  String? prepareError;
  final fromController = TextEditingController();
  final toController = TextEditingController();

  void onMediaChanged() => refresh?.call(() {});
  mediaNotifier?.addListener(onMediaChanged);

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    // فتح وقفل أسرع من الافتراضي، عشان الإحساس يبقى فوري.
    sheetAnimationStyle: const AnimationStyle(
      duration: Duration(milliseconds: 200),
      reverseDuration: Duration(milliseconds: 150),
    ),
    builder: (context) {
      return StatefulBuilder(
        builder: (context, setSheetState) {
          refresh = setSheetState;
          final live = mediaNotifier?.value ?? media;
          audio = live.formats.where((f) => f.kind == FormatKind.audio).toList();
          video = live.formats.where((f) => f.kind == FormatKind.video).toList();
          hasBoth = video.isNotEmpty && audio.isNotEmpty;
          if (!seeded) {
            seeded = true;
            tab = preferAudio && audio.isNotEmpty
                ? FormatKind.audio
                : (video.isNotEmpty ? FormatKind.video : FormatKind.audio);
            selected = preferAudio && audio.isNotEmpty
                ? audio.first
                : (video.isNotEmpty ? video.first : (audio.isNotEmpty ? audio.first : null));
          } else if (selected != null &&
              !live.formats.any((f) => f.formatId == selected!.formatId && f.kind == selected!.kind)) {
            // القايمة اتغيّرت: الاختيار القديم مش موجود، فبنختار أول واحد.
            selected = video.isNotEmpty ? video.first : (audio.isNotEmpty ? audio.first : null);
          }
          final limitedNow = live.limited;
          // الستريم اللي جواه صوت هو الوحيد اللي يتشغّل لوحده. لو مفيش،
          // الصف مايظهرش خالص بدل ما يظهر زرار مايعملش حاجة.
          final playable = video.where((f) => f.hasAudio && (f.playUrl ?? '').isNotEmpty).firstOrNull;
          final trimError = trimProblem(
            fromController.text,
            toController.text,
            durationSeconds: media.durationSeconds,
          );
          final fromSeconds = parseMmSs(fromController.text);
          final toSeconds = parseMmSs(toController.text);
          final trimSummary = fromController.text.trim().isEmpty && toController.text.trim().isEmpty
              ? 'الفيديو كله'
              : (trimError == null && fromSeconds != null && toSeconds != null
                  ? '${fromController.text.trim()} إلى ${toController.text.trim()}'
                  : 'ناقص');
          final shown = tab == FormatKind.audio ? audio : video;

          return Container(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF17140E), Color(0xFF0B0C0E)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
              border: Border.all(color: SafiColors.edge),
            ),
            child: SafeArea(
              top: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.86,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 8),
                    Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 12, 12),
                      child: Row(
                        children: [
                          Container(
                            width: 64,
                            height: 42,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(SafiRadius.small),
                              gradient: const RadialGradient(
                                center: Alignment(-0.6, -0.6),
                                radius: 1.3,
                                colors: [Color(0xFF2B3A5C), Color(0xFF101521)],
                              ),
                            ),
                            child: const Icon(Icons.play_arrow_rounded,
                                size: 22, color: Colors.white70),
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  media.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: SafiText.cardTitle,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  [formatDuration(media.durationSeconds), media.source]
                                      .where((part) => part.isNotEmpty)
                                      .join(' · '),
                                  style: SafiText.meta,
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(Icons.close_rounded, size: 18, color: SafiColors.muted),
                          ),
                        ],
                      ),
                    ),
                    if (hasBoth)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                        child: _ModeSwitch(
                          audio: tab == FormatKind.audio,
                          onChanged: (isAudio) => setSheetState(() {
                            tab = isAudio ? FormatKind.audio : FormatKind.video;
                            final list = isAudio ? audio : video;
                            // اختيار افتراضي لأول خيار في التاب اللي اتفتح،
                            // عشان زرار التأكيد مايبقاش فاضي.
                            if (list.isNotEmpty &&
                                (selected == null || selected!.kind != (isAudio ? FormatKind.audio : FormatKind.video))) {
                              selected = list.first;
                            }
                          }),
                        ),
                      ),
                    if (playable == null && onPrepareWatch != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: preparing
                                  ? null
                                  : () async {
                                      // أقصى جودة من غير صوت هي اللي بتتدمج
                                      // مع الصوت، عشان التجهيز يبقى أسرع.
                                      final videoOnly = video.where((f) => !f.hasAudio).toList()
                                        ..sort((a, b) => (a.height ?? 0).compareTo(b.height ?? 0));
                                      final source = videoOnly.isNotEmpty
                                          ? videoOnly.first
                                          : (video.isNotEmpty ? video.first : null);
                                      if (source == null) return;
                                      setSheetState(() {
                                        preparing = true;
                                        preparePercent = null;
                                        prepareError = null;
                                      });
                                      try {
                                        final path = await onPrepareWatch(source, (percent) {
                                          if (!context.mounted) return;
                                          setSheetState(() => preparePercent = percent);
                                        });
                                        if (!context.mounted) return;
                                        final nav = Navigator.of(context);
                                        nav.pop();
                                        nav.push(
                                          MaterialPageRoute<void>(
                                            builder: (_) => PlayerScreen(
                                              title: live.title,
                                              url: path,
                                              quality: source.label,
                                              subtitles: live.subtitles,
                                              isLocal: true,
                                            ),
                                          ),
                                        );
                                      } on WatchPrepareError catch (error) {
                                        if (!context.mounted) return;
                                        setSheetState(() {
                                          preparing = false;
                                          preparePercent = null;
                                          prepareError = error.message;
                                        });
                                      } catch (_) {
                                        if (!context.mounted) return;
                                        setSheetState(() {
                                          preparing = false;
                                          preparePercent = null;
                                          prepareError = watchPrepareFailure;
                                        });
                                      }
                                    },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                                decoration: BoxDecoration(
                                  color: SafiColors.gold.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: SafiColors.gold),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.play_circle_outline, size: 18, color: SafiColors.gold),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        preparing
                                            ? watchPrepareLabel(preparePercent)
                                            : watchRowLabel('جودة أقل', needsPrepare: true),
                                        style: SafiText.label.copyWith(color: SafiColors.gold),
                                      ),
                                    ),
                                    Text(
                                      preparing ? 'بيتجهّز' : 'بدون تنزيل',
                                      style: SafiText.meta,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (preparing) ...[
                              const SizedBox(height: 6),
                              LinearProgressIndicator(
                                minHeight: 3,
                                value: preparePercent == null ? null : (preparePercent! / 100).clamp(0, 1),
                                backgroundColor: SafiColors.surfaceAlt,
                                valueColor: const AlwaysStoppedAnimation<Color>(SafiColors.gold),
                              ),
                            ],
                            if (prepareError != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                prepareError!,
                                style: SafiText.meta.copyWith(color: SafiColors.red),
                              ),
                            ],
                          ],
                        ),
                      ),
                    if (playable != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            final nav = Navigator.of(context);
                            nav.pop();
                            nav.push(
                              MaterialPageRoute<void>(
                                builder: (_) => PlayerScreen(
                                  title: live.title,
                                  url: playable.playUrl!,
                                  quality: playable.label,
                                  subtitles: live.subtitles,
                                ),
                              ),
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                            decoration: BoxDecoration(
                              color: SafiColors.gold.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: SafiColors.gold),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.play_circle_outline, size: 18, color: SafiColors.gold),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'شاهد دلوقتي · ${playable.label}',
                                    style: SafiText.label.copyWith(color: SafiColors.gold),
                                  ),
                                ),
                                Text('بدون تنزيل', style: SafiText.meta),
                              ],
                            ),
                          ),
                        ),
                      ),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final option in shown)
                              _OptionRow(
                                option: option,
                                selected: option.id == selected?.id,
                                onTap: () => setSheetState(() => selected = option),
                              ),
                            if (shown.isEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 18),
                                child: Text(
                                  tab == FormatKind.audio
                                      ? 'مفيش صوت منفصل للرابط ده، جرّب تبويب الفيديو.'
                                      : 'مفيش فيديو للرابط ده، جرّب تبويب الصوت.',
                                  textAlign: TextAlign.center,
                                  style: SafiText.meta,
                                ),
                              ),
                            const SizedBox(height: 6),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 2),
                              child: Row(
                                children: [
                                  const Icon(Icons.folder_outlined, size: 13, color: SafiColors.muted),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'الفيديو: ${shortenFolder(folders.video)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: SafiText.meta.copyWith(fontSize: 10.5),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                children: [
                                  const Icon(Icons.folder_outlined, size: 13, color: SafiColors.muted),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'الصوت: ${shortenFolder(folders.audio)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: SafiText.meta.copyWith(fontSize: 10.5),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (limitedNow) ...[
                              Text(
                                'يوتيوب بيدّي جودات محدودة للفيديو ده دلوقتي. التنزيل شغال عادي، بس القايمة أقصر من المعتاد.',
                                style: SafiText.meta.copyWith(color: const Color(0xFFE7C87A)),
                              ),
                              const SizedBox(height: 6),
                            ],
                            const _Divider(),
                            const _Divider(),
                            _ExpandRow(
                              open: subtitleOpen,
                              title: 'الترجمة',
                              value: subtitleChoice?.label ?? 'بدون',
                              onTap: () => setSheetState(() => subtitleOpen = !subtitleOpen),
                            ),
                            if (subtitleOpen) ...[
                              if (live.subtitles.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  child: Text(
                                    'الفيديو ده مفيهوش ترجمة.',
                                    style: SafiText.meta,
                                  ),
                                )
                              else ...[
                                _SubtitleChoice(
                                  label: 'بدون',
                                  selected: subtitleChoice == null,
                                  onTap: () => setSheetState(() {
                                    subtitleChoice = null;
                                    subtitleOpen = false;
                                  }),
                                ),
                                for (final track in _visibleTracks(
                                  live.subtitles,
                                  all: subtitleAll,
                                  limit: subtitleShown,
                                  chosen: subtitleChoice,
                                ))
                                  _SubtitleChoice(
                                    label: track.label,
                                    selected: subtitleChoice?.code == track.code,
                                    onTap: () => setSheetState(() {
                                      subtitleChoice = track;
                                      subtitleOpen = false;
                                    }),
                                  ),
                                if (!subtitleAll && live.subtitles.length > subtitleShown)
                                  _SubtitleChoice(
                                    label: 'كل اللغات (${live.subtitles.length})',
                                    selected: false,
                                    onTap: () => setSheetState(() => subtitleAll = true),
                                  ),
                              ],
                              const SizedBox(height: 4),
                            ],
                            _ExpandRow(
                              open: trimOpen,
                              title: 'جزء محدد من الفيديو',
                              value: trimSummary,
                              onTap: () => setSheetState(() => trimOpen = !trimOpen),
                            ),
                            if (trimOpen) ...[
                              Row(
                                children: [
                                  Expanded(
                                    child: _TimeField(
                                      label: 'من',
                                      controller: fromController,
                                      onChanged: (_) => setSheetState(() {}),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: _TimeField(
                                      label: 'إلى',
                                      controller: toController,
                                      onChanged: (_) => setSheetState(() {}),
                                    ),
                                  ),
                                ],
                              ),
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  trimError ?? _trimHint(fromSeconds, toSeconds),
                                  style: SafiText.meta.copyWith(
                                    color: trimError == null ? SafiColors.muted : const Color(0xFFFCA5A5),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                      child: _ConfirmButton(
                        option: selected,
                        onTap: selected == null || trimError != null
                            ? null
                            : () {
                                final option = selected!;
                                final extras = <DownloadOption>[
                                  if (fromSeconds != null && toSeconds != null && trimError == null)
                                    ...trimOptions(fromSeconds, toSeconds),
                                ];
                                Navigator.of(context).pop();
                                onStart(option, extras, subtitleChoice);
                              },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  ).whenComplete(() {
    mediaNotifier?.removeListener(onMediaChanged);
    fromController.dispose();
    toController.dispose();
  });
}

/// مفتاح فيديو / صوت.
class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.audio, required this.onChanged});

  final bool audio;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(SafiRadius.chip),
        border: Border.all(color: SafiColors.edge),
      ),
      child: Row(
        children: [
          Expanded(
            child: _ModeTab(
              label: 'فيديو',
              icon: Icons.movie_outlined,
              active: !audio,
              onTap: () => onChanged(false),
            ),
          ),
          Expanded(
            child: _ModeTab(
              label: 'صوت',
              icon: Icons.music_note_rounded,
              active: audio,
              onTap: () => onChanged(true),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  const _ModeTab({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? SafiColors.gold.withValues(alpha: 0.18) : Colors.transparent,
          borderRadius: BorderRadius.circular(SafiRadius.chip),
          border: active ? Border.all(color: SafiColors.gold.withValues(alpha: 0.5)) : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: active ? SafiColors.gold : SafiColors.muted),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: active ? SafiColors.gold : SafiColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// صف خيار واحد: هو إيه، وحجمه المتوقع، والخيار المختار معلّم بدايرة ذهب.
class _OptionRow extends StatelessWidget {
  const _OptionRow({required this.option, required this.selected, required this.onTap});

  final FormatOption option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final size = option.sizeBytes;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(SafiRadius.small),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
        decoration: BoxDecoration(
          color: selected ? SafiColors.gold.withValues(alpha: 0.12) : Colors.white.withValues(alpha: 0.045),
          borderRadius: BorderRadius.circular(SafiRadius.small),
          border: Border.all(
            color: selected ? SafiColors.gold.withValues(alpha: 0.55) : SafiColors.edge,
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? SafiColors.gold : Colors.transparent,
                border: Border.all(
                  color: selected ? SafiColors.gold : SafiColors.muted.withValues(alpha: 0.6),
                  width: 1.5,
                ),
              ),
              child: selected
                  ? const Icon(Icons.check_rounded, size: 13, color: Color(0xFF14100A))
                  : null,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    option.label,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: selected ? SafiColors.gold : SafiColors.text,
                    ),
                  ),
                  if (option.sub.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(option.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: SafiText.meta),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              size != null && size > 0 ? formatBytes(size) : 'الحجم غير معروف',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: selected ? SafiColors.gold : SafiColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// زرار التأكيد: بيقول الخيار والحجم قبل ما تنزّل.
class _ConfirmButton extends StatelessWidget {
  const _ConfirmButton({required this.option, required this.onTap});

  final FormatOption? option;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final label = option == null
        ? 'تنزيل'
        : 'تنزيل · ${option!.label}${option!.sizeBytes != null && option!.sizeBytes! > 0 ? ' · ${formatBytes(option!.sizeBytes)}' : ''}';
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(SafiRadius.small),
      child: Container(
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: enabled ? SafiColors.gold : SafiColors.gold.withValues(alpha: 0.28),
          borderRadius: BorderRadius.circular(SafiRadius.small),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.file_download_outlined,
                size: 19, color: enabled ? const Color(0xFF14100A) : const Color(0x9914100A)),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: enabled ? const Color(0xFF14100A) : const Color(0x9914100A),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Container(height: 1, color: Colors.white.withValues(alpha: 0.06)),
      );
}

class _ExpandRow extends StatelessWidget {
  const _ExpandRow({
    required this.open,
    required this.title,
    required this.value,
    required this.onTap,
  });

  final bool open;
  final String title;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(SafiRadius.small),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
        child: Row(
          children: [
            Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                size: 18, color: SafiColors.muted),
            const SizedBox(width: 6),
            Expanded(
              child: Text(title, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            ),
            Text(value, style: SafiText.meta),
          ],
        ),
      ),
    );
  }
}


/// حقل وقت بصيغة mm:ss.
/// السطر اللي تحت خانتي «من» و«إلى»: مثال للصيغة، أو ملخص اللي فهمناه.
String _trimHint(int? from, int? to) {
  if (from == null || to == null || to <= from) {
    return 'اكتب زي 1:20 أو 80 (ثواني). سيبهم فاضيين للفيديو كله.';
  }
  return 'من ${formatTrimInput(from)} إلى ${formatTrimInput(to)}'
      ' · المدة ${formatTrimInput(to - from)}';
}

class _TimeField extends StatelessWidget {
  const _TimeField({
    required this.label,
    required this.controller,
    required this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      keyboardType: TextInputType.datetime,
      textDirection: TextDirection.ltr,
      style: const TextStyle(fontSize: 12.5, color: SafiColors.text),
      decoration: InputDecoration(
        isDense: true,
        labelText: label,
        hintText: '1:20',
        labelStyle: const TextStyle(fontSize: 11, color: SafiColors.muted),
        hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF5A5F66)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SafiRadius.small),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.10)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SafiRadius.small),
          borderSide: const BorderSide(color: SafiColors.gold),
        ),
      ),
    );
  }
}

/// اختيار ترجمة واحدة في شيت الجودة: نفس شكل صفوف الخيارات.
class _SubtitleChoice extends StatelessWidget {
  const _SubtitleChoice({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(SafiRadius.small),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
        child: Row(
          children: [
            Icon(
              selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
              size: 17,
              color: selected ? SafiColors.gold : SafiColors.muted,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? SafiColors.text : SafiColors.muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// اللغات اللي بتتعرض في الشيت: أول `limit`، ومعاها الاختيار الحالي لو كان
/// برّه الأول، عشان اللي اختار لغة مايلاقيهاش ضاعت.
List<SubtitleTrack> _visibleTracks(
  List<SubtitleTrack> tracks, {
  required bool all,
  required int limit,
  SubtitleTrack? chosen,
}) {
  if (all || tracks.length <= limit) return tracks;
  final head = tracks.take(limit).toList();
  if (chosen != null && !head.any((track) => track.code == chosen.code)) head.add(chosen);
  return head;
}
