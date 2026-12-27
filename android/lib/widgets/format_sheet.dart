import 'package:flutter/material.dart';

import '../format_utils.dart';
import '../models/models.dart';
import '../services/download_options.dart';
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
  required void Function(FormatOption option, List<DownloadOption> extras) onStart,
  SubtitleChoice subtitleChoice = SubtitleChoice.none,
  bool preferAudio = false,
  String? url,
  Future<List<SubtitleLanguage>> Function(String url)? subtitleProbe,
}) {
  final audio = media.formats.where((f) => f.kind == FormatKind.audio).toList();
  final video = media.formats.where((f) => f.kind == FormatKind.video).toList();
  // تبويب «الموسيقى» بيفتح الشيت على الصوت جاهز، بدل ما يفتح على الفيديو.
  FormatOption? selected = preferAudio && audio.isNotEmpty
      ? audio.first
      : video.isNotEmpty
          ? video.first
          : (audio.isNotEmpty ? audio.first : null);

  // الخيار اللي التاب بيعرضه دلوقتي.
  FormatKind tab = selected?.kind ?? (video.isNotEmpty ? FormatKind.video : FormatKind.audio);
  final hasBoth = video.isNotEmpty && audio.isNotEmpty;

  // خيارات إضافية بتتبني في دوال نقية في download_options.dart.
  // الترجمة بقت اختيار جوّه الشيت: بنسأل المحرك عن لغات الرابط ده وقت ما
  // المستخدم يفتحها، فمفيش قايمة ثابتة بلغات مش موجودة.
  bool embedSubs = true;
  bool subsOpen = false;
  bool subsLoading = false;
  bool closed = false;
  List<SubtitleLanguage>? subs;
  String? subsError;
  String? pickedCode;
  bool trimOpen = false;
  final fromController = TextEditingController();
  final toController = TextEditingController();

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
          // لغات الترجمة بتتقرا هنا، وقت ما هو يفتحها. لو فشلت، الشيت بيقول
          // كده بصراحة والتنزيل بيكمل عادي من غير ترجمة.
          Future<void> loadSubs(StateSetter setSheetState) async {
            final link = (url ?? '').trim();
            if (link.isEmpty) {
              setSheetState(() => subsError = 'مش عارف أقرا لغات الترجمة للرابط ده. تقدر تنزّل من غير ترجمة.');
              return;
            }
            setSheetState(() {
              subsLoading = true;
              subsError = null;
            });
            try {
              final found = await (subtitleProbe ?? YtdlpService().subtitleLanguages)(link);
              if (closed) return;
              setSheetState(() {
                subs = found;
                subsLoading = false;
              });
            } catch (error) {
              if (closed) return;
              setSheetState(() {
                subsLoading = false;
                subsError = error is YtdlpUnavailable
                    ? '${error.message} تقدر تنزّل من غير ترجمة.'
                    : 'مش عارف أقرا لغات الترجمة للرابط ده. تقدر تنزّل من غير ترجمة.';
              });
            }
          }

          final trimError = trimProblem(
            fromController.text,
            toController.text,
            durationSeconds: media.durationSeconds,
          );
          final fromSeconds = parseMmSs(fromController.text);
          final toSeconds = parseMmSs(toController.text);
          void startWith(String code) {
            final option = selected;
            if (option == null) return;
            final extras = <DownloadOption>[
              ...subtitleOptionsForCode(code, embed: embedSubs),
              if (fromSeconds != null && toSeconds != null && trimError == null)
                ...trimOptions(fromSeconds, toSeconds),
            ];
            closed = true;
            Navigator.of(context).pop();
            onStart(option, extras);
          }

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
                            const _Divider(),
                            _ExpandRow(
                              open: subsOpen,
                              title: 'ترجمة',
                              value: pickedCode == null ? 'بدون' : (subs ?? const <SubtitleLanguage>[])
                                  .where((l) => l.code == pickedCode)
                                  .map((l) => l.label)
                                  .firstOrNull ?? 'بدون',
                              onTap: () {
                                setSheetState(() => subsOpen = !subsOpen);
                                if (subsOpen && subs == null && !subsLoading) {
                                  loadSubs(setSheetState);
                                }
                              },
                            ),
                            if (subsOpen) ...[
                              if (subsLoading)
                                Row(
                                  children: [
                                    const SizedBox(
                                      width: 12,
                                      height: 12,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 1.6,
                                        color: SafiColors.gold,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text('بيدوّر على لغات الترجمة…', style: SafiText.meta),
                                  ],
                                )
                              else if (subsError != null) ...[
                                Text(subsError!, style: SafiText.meta),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton(
                                    onPressed: () => loadSubs(setSheetState),
                                    child: const Text('إعادة المحاولة'),
                                  ),
                                ),
                              ] else if ((subs ?? const <SubtitleLanguage>[]).isEmpty)
                                Text('مفيش لغات ترجمة للرابط ده.', style: SafiText.meta)
                              else ...[
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    for (final lang in subs!)
                                      _LangChip(
                                        label: lang.label,
                                        onTap: () {
                                          setSheetState(() => pickedCode = lang.code);
                                          startWith(lang.code);
                                        },
                                      ),
                                  ],
                                ),
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    'تختار لغة والتنزيل يبدأ على طول.',
                                    style: SafiText.meta,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'الترجمة جوّه الفيديو',
                                      style: SafiText.meta.copyWith(
                                        fontSize: 11.5,
                                        color: SafiColors.text,
                                      ),
                                    ),
                                  ),
                                  Switch(
                                    value: embedSubs,
                                    onChanged: (value) =>
                                        setSheetState(() => embedSubs = value),
                                    activeThumbColor: const Color(0xFF14100A),
                                    activeTrackColor: SafiColors.gold,
                                    inactiveThumbColor: Colors.white,
                                    inactiveTrackColor:
                                        Colors.white.withValues(alpha: 0.14),
                                  ),
                                ],
                              ),
                              Text(
                                embedSubs
                                    ? 'الترجمة بتتحط جوّه الفيديو، فبتشتغل معاه في أي مشغّل.'
                                    : 'ملف الترجمة بينزل جنب الفيديو، وبيشتغل في VLC وMX Player.',
                                style: SafiText.meta,
                              ),
                            ],
                            const _Divider(),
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
                                  ...subtitleOptionsForCode(pickedCode ?? '', embed: embedSubs),
                                  if (fromSeconds != null && toSeconds != null && trimError == null)
                                    ...trimOptions(fromSeconds, toSeconds),
                                ];
                                Navigator.of(context).pop();
                                onStart(option, extras);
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
    closed = true;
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

/// لغة ترجمة واحدة موجودة للرابط.
class _LangChip extends StatelessWidget {
  const _LangChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
        ),
        child: Text(
          label,
          style: SafiText.meta.copyWith(fontSize: 12, color: SafiColors.text),
        ),
      ),
    );
  }
}
