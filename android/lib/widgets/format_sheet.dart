import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../format_utils.dart';
import '../models/models.dart';
import '../screens/player_screen.dart';
import '../services/download_options.dart';
import '../services/subtitles.dart';
import '../services/title_clean.dart';
import '../services/watch_prepare.dart';
import '../services/ytdlp_service.dart';
import '../theme/app_theme.dart';
import 'safi_toggle.dart';
import 'sheet_skeleton.dart';
import 'subtitle_check_overlay.dart';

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
  /// الاستخراج لسه شغّال: بنعرض هيكل متحرك بدل ما الشيت يبقى فاضي.
  bool loading = false,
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
  // الترجمة: مفتاح في الشيت، مقفول افتراضيًا. القايمة بتتبني من اللي الفيديو
  // عنده فعلًا، وبتوصل مع الفحص نفسه أو مع حدث التحديث بعده.
  bool subtitleOn = false;
  SubtitleTrack? subtitleChoice;
  // لسه بندوّر على ترجمة؟ البلوك المموّه ظاهر في نص الشاشة لحد ما الإجابة
  // توصل، وبعدها بيقفل لوحده.
  bool checkingSubtitles = false;
  OverlayEntry? checkEntry;
  // استنينا الترجمات ووصلت متأخرة: بنقول للمستخدم بدل ما نفضل بندور.
  bool captionsTimedOut = false;
  Timer? captionsTimer;
  // مفتاح الترجمة: لما يتفتح بنزوّد الشيت لمكانه، فاللغات تبان تحته على طول
  // بدل ما يفضل المستخدم يدوّر عليها بسكرول.
  final switchKey = GlobalKey();
  // القايمة أطول من الشيت، والسكرول بيسيب صف مقصوص على الحد. عشان مايبقاش
  // شكل قايمة مكسورة، بنخفّف الحد بحجاب ناعم أول ما يبقى فيه حاجة مستخبية.
  final scrollController = ScrollController();
  bool fadeTop = false;
  bool fadeBottom = false;
  bool scrollHooked = false;
  // فيديوهات يوتيوب بترجّع أحيانًا ١٦٠ لغة تلقائية. بنعرض أول ١٢ بس
  // وورا زرار «كل اللغات»، عشان الشيت مايبقاش لستة مالهاش آخر.
  bool subtitleAll = false;
  const int subtitleShown = 12;
  // جودات الفيديو: الأعلى بس في الأول، والباقي ورا «جودات أقل». السبب إن
  // قايمة طويلة بتخلي الخيار المختار (اللي الزرار بيقول عليه) برّه الشاشة،
  // فيبان كأن الصفوف بتقول حاجة والزرار بيقول حاجة تانية.
  bool videoAll = false;
  const int videoShown = 4;
  // المستخدم اختار جودة بنفسه (دوس على صف)؟ ساعتها صف المشاهدة بيمشي على
  // اختياره، بدل ما يختار هو أسرع جودة لوحده.
  bool picked = false;
  // حالة التجهيز للمشاهدة: بيتجهّز دلوقتي، نسبته، وخطأه لو فشل.
  bool preparing = false;
  double? preparePercent;
  String? prepareError;
  final fromController = TextEditingController();
  final toController = TextEditingController();

  /// بلوك البحث عن ترجمة: مموّه في نص الشاشة فوق الشيت، وبيتقفل لوحده.
  void _showCheck(BuildContext host) {
    if (checkEntry != null) return;
    checkEntry = OverlayEntry(builder: (_) => const SubtitleCheckOverlay());
    Overlay.of(host, rootOverlay: true).insert(checkEntry!);
  }

  void _hideCheck() {
    final entry = checkEntry;
    checkEntry = null;
    entry?.remove();
  }

  /// بنزوّد الشيت لمكان المفتاح، فاللغات تبان تحته على طول.
  void _scrollToSwitch() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final anchor = switchKey.currentContext;
      if (anchor == null) return;
      Scrollable.ensureVisible(
        anchor,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  /// فتح/قفل الترجمة. اللغات لو معروفة بتظهر على طول؛ ولو لسه بندوّر بيفتح
  /// بلوك مموّه ويقفل لوحده أول ما الإجابة توصل.
  void _setSubtitles(bool value, BuildContext sheetContext) {
    final live = mediaNotifier?.value ?? media;
    final known = usableSubtitleTracks(live.subtitles);
    captionsTimer?.cancel();
    captionsTimer = null;
    if (!value) {
      _hideCheck();
      refresh?.call(() {
        subtitleOn = false;
        checkingSubtitles = false;
        captionsTimedOut = false;
        subtitleChoice = null;
      });
      return;
    }
    // الفحص خلص ومارجّعش حاجة: مفيش استنظار، الشيت بيقولها على طول.
    final needCheck = known.isEmpty && !live.captionsChecked;
    refresh?.call(() {
      subtitleOn = true;
      captionsTimedOut = false;
      checkingSubtitles = needCheck;
      subtitleChoice = known.isNotEmpty ? known.first : null;
    });
    if (needCheck) {
      _showCheck(sheetContext);
      captionsTimer = Timer(const Duration(seconds: 25), () {
        _hideCheck();
        refresh?.call(() {
          checkingSubtitles = false;
          captionsTimedOut = true;
        });
      });
    }
    _scrollToSwitch();
  }

  void onMediaChanged() {
    final live = mediaNotifier?.value;
    if (checkingSubtitles && live != null) {
      final known = usableSubtitleTracks(live.subtitles);
      if (known.isNotEmpty || live.captionsChecked) {
        captionsTimer?.cancel();
        captionsTimer = null;
        _hideCheck();
        refresh?.call(() {
          checkingSubtitles = false;
          if (known.isNotEmpty && subtitleChoice == null) subtitleChoice = known.first;
        });
        return;
      }
    }
    refresh?.call(() {});
  }
  mediaNotifier?.addListener(onMediaChanged);

  /// بيحدّث حجاب الحدود: فوق لو فيه حاجة فوق، وتحت لو فيه حاجة تحت.
  void _syncFades() {
    if (!scrollController.hasClients) return;
    final position = scrollController.position;
    final top = position.pixels > 2;
    final bottom = position.pixels < position.maxScrollExtent - 2;
    if (top == fadeTop && bottom == fadeBottom) return;
    refresh?.call(() {
      fadeTop = top;
      fadeBottom = bottom;
    });
  }

  /// حجاب ناعم على حدود القايمة: الصف اللي على الحرف بيتلاشى بدل ما يبان
  /// مقصوص نصّه.
  Widget _fadedScroll(Widget child) {
    // دايمًا بنلفّ القايمة بنفس الشكل، حتى لو مفيش حجاب دلوقتي: تغيير شكل
    // الشجرة بيخلق SingleChildScrollView جديد، والسكرول بيرجع لأول القايمة.
    return ShaderMask(
      shaderCallback: (rect) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          Colors.white.withValues(alpha: fadeTop ? 0.0 : 1.0),
          Colors.white,
          Colors.white,
          Colors.white.withValues(alpha: fadeBottom ? 0.0 : 1.0),
          Colors.white.withValues(alpha: fadeBottom ? 0.0 : 1.0),
        ],
        stops: const <double>[0.0, 0.08, 0.80, 0.88, 1.0],
      ).createShader(rect),
      blendMode: BlendMode.dstIn,
      child: child,
    );
  }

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
          if (!scrollHooked) {
            scrollHooked = true;
            scrollController.addListener(_syncFades);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (scrollController.hasClients) _syncFades();
            });
          }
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
          // نفس المصدر اللي هيشتغل فعلًا لما يدوس الصف: بنسمّي جودته في
          // الصف نفسه بدل «جودة أقل» المبهمة.
          final watchSource = watchSourceFor(video);
          final watchTarget = picked && selected != null && selected!.kind == FormatKind.video
              ? selected
              : watchSource;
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
          // المختار لازم يبقى ظاهر دايمًا، حتى لو برّه أول كام صف.
          final head = videoAll ? shown : shown.take(videoShown).toList();
          final visible = <FormatOption>[
            ...head,
            if (selected != null && !head.any((option) => option.id == selected!.id)) selected!,
          ];
          final moreCount = shown.length - head.length;
          final pending = loading && live.formats.isEmpty;
          // اللغات الحقيقية للفيديو ده بس.
          final tracks = usableSubtitleTracks(live.subtitles);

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
                  maxHeight: MediaQuery.of(context).size.height * 0.94,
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
                            width: 56,
                            height: 36,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              gradient: const RadialGradient(
                                center: Alignment(-0.6, -0.6),
                                radius: 1.3,
                                colors: [Color(0xFF2B3A5C), Color(0xFF101521)],
                              ),
                            ),
                            child: const Icon(Icons.play_arrow_rounded,
                                size: 20, color: Colors.white70),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  media.title,
                                  // عنوان لاتيني في واجهة عربية: من غير
                                  // الاتجاه الصح النقط بتبان في أول السطر.
                                  textDirection: directionForTitle(media.title),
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
                    // لسه بنجهّز: هيكل متحرك بدل شيت فاضي، وبنفس مقاسات
                    // الصفوف الحقيقية عشان مفيش قفزة لما البيانات توصل.
                    if (pending) const SheetSkeleton(),
                    if (!pending) ...[
                    if (hasBoth)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                        child: _ModeSwitch(
                          audio: tab == FormatKind.audio,
                          onChanged: (isAudio) => setSheetState(() {
                            tab = isAudio ? FormatKind.audio : FormatKind.video;
                            // تغيير التاب مش اختيار جودة، فصف المشاهدة بيرجع
                            // لأسرع جودة بدل ما يورث اختيار قديم.
                            picked = false;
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
                    if (playable == null && onPrepareWatch != null && watchTarget != null)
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
                                      // نفس قاعدة كارت الفيديو: أصغر جودة من
                                      // غير صوت = أسرع تجهيز.
                                      final source = watchTarget;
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
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                                decoration: BoxDecoration(
                                  color: SafiColors.gold.withValues(alpha: 0.09),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.play_circle_outline, size: 19, color: SafiColors.gold),
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: Text(
                                        preparing
                                            ? watchPrepareLabel(preparePercent)
                                            : watchRowTitle(picked: picked),
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: SafiColors.gold,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      watchRowMeta(watchTarget.label, preparing: preparing),
                                      style: SafiText.meta.copyWith(fontSize: 11),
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
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                            decoration: BoxDecoration(
                              color: SafiColors.gold.withValues(alpha: 0.09),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.play_circle_outline, size: 19, color: SafiColors.gold),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Text(
                                    'شاهد دلوقتي',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: SafiColors.gold,
                                    ),
                                  ),
                                ),
                                Text(
                                  watchRowMeta(playable.label),
                                  style: SafiText.meta.copyWith(fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    Flexible(
                      child: _fadedScroll(
                        SingleChildScrollView(
                        controller: scrollController,
                        padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final option in visible)
                              _OptionRow(
                                option: option,
                                selected: option.id == selected?.id,
                                onTap: () => setSheetState(() {
                                  selected = option;
                                  picked = option.kind == FormatKind.video;
                                }),
                              ),
                            if (shown.length > videoShown)
                              _ExpandRow(
                                open: videoAll,
                                title: 'جودات أقل',
                                value: videoAll ? 'أقل' : '$moreCount جودة',
                                onTap: () => setSheetState(() => videoAll = !videoAll),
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
                            const SizedBox(height: 10),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 3, right: 2),
                              child: Row(
                                children: [
                                  Icon(Icons.folder_outlined,
                                      size: 12, color: SafiColors.muted.withValues(alpha: 0.7)),
                                  const SizedBox(width: 7),
                                  Expanded(
                                    child: Text(
                                      'الفيديو: ${shortenFolder(folders.video)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: SafiText.meta.copyWith(
                                        fontSize: 10.5,
                                        color: SafiColors.muted.withValues(alpha: 0.75),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8, right: 2),
                              child: Row(
                                children: [
                                  Icon(Icons.folder_outlined,
                                      size: 12, color: SafiColors.muted.withValues(alpha: 0.7)),
                                  const SizedBox(width: 7),
                                  Expanded(
                                    child: Text(
                                      'الصوت: ${shortenFolder(folders.audio)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: SafiText.meta.copyWith(
                                        fontSize: 10.5,
                                        color: SafiColors.muted.withValues(alpha: 0.75),
                                      ),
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
                            const _Hairline(),
                            _SubtitleSwitchRow(
                              key: switchKey,
                              on: subtitleOn,
                              onChanged: (value) => _setSubtitles(value, context),
                            ),
                            if (subtitleOn && !checkingSubtitles)
                              if (tracks.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(2, 2, 2, 10),
                                  child: Text(
                                    captionsTimedOut
                                        ? 'ماعرفتش أجيب الترجمات دلوقتي. اقفل الشيت وافتحه تاني.'
                                        : 'مفيش ترجمة في الفيديو ده.',
                                    style: SafiText.meta.copyWith(fontSize: 11.5),
                                  ),
                                )
                              else ...[
                                for (final track in _visibleTracks(
                                  tracks,
                                  all: subtitleAll,
                                  limit: subtitleShown,
                                  chosen: subtitleChoice,
                                ))
                                  _SubtitleChoice(
                                    label: track.label,
                                    selected: subtitleChoice?.code == track.code,
                                    onTap: () => setSheetState(() => subtitleChoice = track),
                                  ),
                                if (!subtitleAll && tracks.length > subtitleShown)
                                  _SubtitleChoice(
                                    label: 'كل اللغات (${tracks.length})',
                                    selected: false,
                                    onTap: () => setSheetState(() => subtitleAll = true),
                                  ),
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
                    ),
                    ],
                    if (!pending)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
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
    captionsTimer?.cancel();
    _hideCheck();
    scrollController.dispose();
    mediaNotifier?.removeListener(onMediaChanged);
    fromController.dispose();
    toController.dispose();
  });
}

/// مفتاح فيديو / صوت.
/// مفتاح فيديو / صوت: حاجة واحدة ناعمة في النص، من غير برواز.
class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.audio, required this.onChanged});

  final bool audio;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.035),
        borderRadius: BorderRadius.circular(14),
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
          color: active ? SafiColors.gold.withValues(alpha: 0.14) : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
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
                fontWeight: active ? FontWeight.w800 : FontWeight.w600,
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
/// صف خيار واحد: الاسم واضح، والتفاصيل (الحجم والكوديك) خفيفة تحته.
///
/// المختار بيتعرف من غير صندوق دهب مليان: شريط دهب رفيع على حرف الصف،
/// والاسم نفسه دهب، وعلامة صح صغيرة في الآخر. الباقي بيسيب الشيت مفتوح
/// ونضيف.
class _OptionRow extends StatelessWidget {
  const _OptionRow({required this.option, required this.selected, required this.onTap});

  final FormatOption option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // التفاصيل من غير اسم الجودة في أولها (الاسم مكتوب فوقها أصلًا).
    final detail = option.sub.startsWith(option.label)
        ? option.sub.substring(option.label.length).replaceFirst(RegExp(r'^\s*·\s*'), '')
        : option.sub;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        margin: const EdgeInsets.only(bottom: 2),
        padding: const EdgeInsets.fromLTRB(10, 13, 12, 13),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: BorderDirectional(
            start: BorderSide(
              color: selected ? SafiColors.gold : Colors.transparent,
              width: 3,
            ),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    option.label,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: selected ? SafiColors.gold : SafiColors.text,
                    ),
                  ),
                  if (detail.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: SafiColors.muted.withValues(alpha: selected ? 0.95 : 0.8),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (selected) ...[
              const SizedBox(width: 8),
              const Icon(Icons.check_rounded, size: 17, color: SafiColors.gold),
            ],
          ],
        ),
      ),
    );
  }
}


/// زرار التأكيد: بيقول الخيار والحجم قبل ما تنزّل.
/// زرار التأكيد: الخيار والحجم قبل ما تنزّل. أقوى عنصر في الشيت، لوحده.
class _ConfirmButton extends StatelessWidget {
  const _ConfirmButton({required this.option, required this.onTap});

  final FormatOption? option;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final label = option == null
        ? 'تنزيل'
        : 'تنزيل · ${option!.label}${option!.sizeBytes != null && option!.sizeBytes! > 0 ? ' · ${formatBytes(option!.sizeBytes!)}' : ''}';
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        height: 52,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: enabled ? SafiColors.gold : SafiColors.gold.withValues(alpha: 0.26),
          borderRadius: BorderRadius.circular(16),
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
                  fontSize: 14,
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


/// خط شعرة واحد بين الجودات وإعدادات الشيت.
class _Hairline extends StatelessWidget {
  const _Hairline();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Container(height: 1, color: Colors.white.withValues(alpha: 0.05)),
      );
}


/// سطر قابل للفتح (الترجمة، الجزء المحدد): عنوان هادي وقيمة على الشمال.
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
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: SafiColors.text.withValues(alpha: 0.92),
                ),
              ),
            ),
            Text(value, style: SafiText.meta.copyWith(fontSize: 11.5)),
            const SizedBox(width: 6),
            Icon(
              open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
              size: 17,
              color: SafiColors.muted.withValues(alpha: 0.8),
            ),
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
/// بلوك الانتظار: المحرك بيسأل عن الترجمات، وبنقول للمستخدم إننا شغالين.
/// صف الترجمة في الشيت: سؤال، ومفتاح، ومقفول افتراضيًا.
class _SubtitleSwitchRow extends StatelessWidget {
  const _SubtitleSwitchRow({super.key, required this.on, required this.onChanged});

  final bool on;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 8, 2, 8),
      child: Row(
        children: <Widget>[
          Icon(
            Icons.subtitles_outlined,
            size: 16,
            color: on ? SafiColors.gold : SafiColors.muted,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              'عاوز الفيديو مترجم؟',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: on ? SafiColors.text : SafiColors.muted,
              ),
            ),
          ),
          SafiToggle(
            on: on,
            onChanged: onChanged,
            semanticKey: const ValueKey<String>('subtitle-switch'),
          ),
        ],
      ),
    );
  }
}

/// اختيار ترجمة واحدة: صف هادي، المختار بس هو اللي دهب.
class _SubtitleChoice extends StatelessWidget {
  const _SubtitleChoice({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            Icon(
              selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
              size: 16,
              color: selected ? SafiColors.gold : SafiColors.muted.withValues(alpha: 0.7),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? SafiColors.gold : SafiColors.text.withValues(alpha: 0.85),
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
