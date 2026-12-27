import 'package:flutter/material.dart';

import '../build_flags.dart';
import '../format_utils.dart';
import '../models/models.dart';
import '../services/error_mapper.dart';
import '../theme/app_theme.dart';

/// صف واحد في شاشة التنزيلات، بأسلوب «زجاج»: كارت شفاف، النسبة كبيرة، شريط
/// رفيع، وزرار واحد أساسي للحالة الحالية بدل أربع أزرار متكدسة.
///
/// الحالات: شغّال، في الانتظار، متوقف، تم، فشل، ملغي. وفي كل حالة فيه إجراء
/// أساسي واحد واضح، وأي إجراء تاني بيبقى زرار صغير جنبه.
class DownloadRow extends StatelessWidget {
  const DownloadRow({
    super.key,
    required this.item,
    this.onCancel,
    this.onRemove,
    this.onRetry,
    this.onOpen,
    this.onShare,
    this.onOpenFolder,
    this.onPause,
    this.onResume,
    this.onMoveUp,
    this.onMoveDown,
    this.onDetails,
  });

  final DownloadItem item;
  final VoidCallback? onCancel;
  final VoidCallback? onRemove;
  final VoidCallback? onRetry;
  final VoidCallback? onOpen;
  final VoidCallback? onShare;
  final VoidCallback? onOpenFolder;

  /// إيقاف مؤقت وتكميل. بيظهروا للشغّال والمتوقف بالترتيب.
  final VoidCallback? onPause;
  final VoidCallback? onResume;

  /// تحريك العنصر في الطابور. بيظهر بس للعناصر اللي في الانتظار.
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;

  /// فتح شيت التفاصيل: الضغط على اسم الملف بيفتحه.
  final VoidCallback? onDetails;

  @override
  Widget build(BuildContext context) {
    final phase = item.phase;
    final failed = phase == DownloadPhase.failed;
    final active = phase == DownloadPhase.running;
    final done = phase == DownloadPhase.done;

    final accent = switch (phase) {
      DownloadPhase.running => SafiColors.gold,
      DownloadPhase.paused => SafiColors.gold,
      DownloadPhase.queued => SafiColors.muted,
      DownloadPhase.done => SafiColors.green,
      DownloadPhase.failed => SafiColors.red,
      DownloadPhase.cancelled => SafiColors.muted,
    };

    return Container(
      margin: const EdgeInsets.fromLTRB(18, 10, 18, 0),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: failed
              ? const [Color(0x2AF87171), Color(0x0DF87171)]
              : const [SafiColors.glassStrong, SafiColors.glass],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(SafiRadius.card),
        border: Border.all(
          color: failed
              ? const Color(0x66E0736B)
              : active
                  ? SafiColors.gold.withValues(alpha: 0.34)
                  : SafiColors.edge,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _StateBadge(phase: phase, accent: accent),
              const SizedBox(width: 10),
              Expanded(
                child: GestureDetector(
                  onTap: onDetails,
                  behavior: HitTestBehavior.opaque,
                  child: _headline(failed: failed, active: active, accent: accent),
                ),
              ),
              if (active) ...[
                const SizedBox(width: 8),
                Text('${item.percent.toStringAsFixed(0)}%', style: SafiText.percent),
              ],
            ],
          ),
          if (active || done || item.isPaused) ...[
            const SizedBox(height: 11),
            if (item.merging && item.phase == DownloadPhase.running)
              _indeterminateBar(accent)
            else
              _bar(accent, active || item.isPaused ? item.percent / 100 : 1),
          ],
          if (failed && SafiBuild.developerTools) ...[
            const SizedBox(height: 10),
            _errorBox(context),
          ],
          const SizedBox(height: 11),
          _actions(failed: failed, active: active),
        ],
      ),
    );
  }

  Widget _headline({required bool failed, required bool active, required Color accent}) {
    final (label, color) = switch (item.phase) {
      DownloadPhase.queued => ('في الانتظار', SafiColors.muted),
      DownloadPhase.running => ('بينزل', SafiColors.gold),
      DownloadPhase.paused => ('متوقف', SafiColors.gold),
      DownloadPhase.done => ('تم', SafiColors.green),
      DownloadPhase.failed => ('فشل', SafiColors.red),
      DownloadPhase.cancelled => ('ملغي', SafiColors.muted),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          item.title,
          maxLines: failed ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: SafiText.cardTitle,
        ),
        const SizedBox(height: 5),
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(SafiRadius.chip),
              ),
              child: Text(
                label,
                style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: color),
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                _subtitle(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SafiText.meta.copyWith(color: failed ? const Color(0xFFE8A0A0) : SafiColors.muted),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// شريط بيمشي من غير نسبة: الدمج مش بيبلّغ نسبة، فالشريط الواقف عند
  /// ١٠٠٪ كان بيبان كأنه واقف.
  Widget _indeterminateBar(Color color) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: LinearProgressIndicator(
        minHeight: 4,
        backgroundColor: Colors.white.withValues(alpha: 0.07),
        valueColor: AlwaysStoppedAnimation<Color>(color),
      ),
    );
  }

  Widget _bar(Color color, double value) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: LinearProgressIndicator(
        value: value.clamp(0, 1),
        minHeight: 4,
        backgroundColor: Colors.white.withValues(alpha: 0.07),
        valueColor: AlwaysStoppedAnimation<Color>(color),
      ),
    );
  }

  /// سبب التوقف: جملة عربية قصيرة وخطوة عملية، والنص الإنجليزي مخبّى تحت
  /// «تفاصيل». وفي زرار ينسخ تقرير الخطأ (الإصدار والجهاز والخطأ بس).
  Widget _errorBox(BuildContext context) {
    final info = ErrorMapper.describe(item.message);
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 6),
      decoration: BoxDecoration(
        color: const Color(0x1FF87171),
        borderRadius: BorderRadius.circular(SafiRadius.small),
        border: Border.all(color: const Color(0x40F87171)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.error_outline, size: 17, color: SafiColors.red),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      info.title,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFFCA5A5),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      info.message,
                      style: const TextStyle(fontSize: 11, height: 1.55, color: Color(0xFFFCA5A5)),
                    ),
                    if (info.action != null) ...[
                      const SizedBox(height: 5),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.lightbulb_outline, size: 13, color: SafiColors.gold),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              info.action!,
                              style: const TextStyle(fontSize: 10.5, height: 1.5, color: SafiColors.gold),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (SafiBuild.developerTools && info.raw.isNotEmpty)
            // ExpansionTile بيبني ListTile، والـListTile لازم يكون جوّه Material
            // وإلا إشعار الرش (ink) بيتحسب مش ظاهر وFlutter بيشتكي في وضع
            // التطوير.
            Material(
              color: Colors.transparent,
              child: Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: const EdgeInsets.only(left: 4, right: 22),
                  childrenPadding: const EdgeInsets.only(bottom: 6, right: 4, left: 4),
                  iconColor: const Color(0xFFFCA5A5),
                  collapsedIconColor: const Color(0xFFFCA5A5),
                  dense: true,
                  title: const Text(
                    'تفاصيل',
                    style: TextStyle(fontSize: 10.5, color: Color(0xFFFCA5A5)),
                  ),
                  children: [
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        info.raw,
                        textAlign: TextAlign.left,
                        style: const TextStyle(fontSize: 10, height: 1.5, color: Color(0xFFE8A0A0)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (SafiBuild.developerTools)
            Align(
              alignment: Alignment.centerLeft,
              child: InkWell(
                onTap: () => _copyReport(context, info),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Icon(Icons.copy_all, size: 14, color: Color(0xFFFCA5A5)),
                      SizedBox(width: 5),
                      Text(
                        'نسخ تقرير الخطأ',
                        style: TextStyle(fontSize: 10.5, color: Color(0xFFFCA5A5)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _copyReport(BuildContext context, ErrorInfo info) async {
    await ErrorReport.copy(info);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('اتنسخ تقرير الخطأ. الصقه في أي مكان.', style: TextStyle(fontSize: 12.5)),
          backgroundColor: Color(0xFF1B1C1F),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Widget _actions({required bool failed, required bool active}) {
    if (active) {
      return Row(
        children: [
          Expanded(
            child: _Primary(
              icon: Icons.pause_rounded,
              label: 'إيقاف مؤقت',
              color: SafiColors.gold,
              onTap: onPause,
            ),
          ),
          const SizedBox(width: 8),
          _Small(icon: Icons.stop_rounded, label: 'إلغاء التنزيل', color: SafiColors.muted, onTap: onCancel),
        ],
      );
    }
    if (item.isPaused) {
      return Row(
        children: [
          Expanded(
            child: _Primary(
              icon: Icons.play_arrow_rounded,
              label: 'استكمال',
              color: SafiColors.gold,
              onTap: onResume,
            ),
          ),
          const SizedBox(width: 8),
          _Small(icon: Icons.delete_outline, label: 'حذف من القائمة', color: SafiColors.muted, onTap: onRemove),
        ],
      );
    }
    if (item.isQueued) {
      return Row(
        children: [
          Expanded(
            child: _Primary(
              icon: Icons.arrow_upward_rounded,
              label: 'قدّم',
              color: SafiColors.gold,
              onTap: onMoveUp,
            ),
          ),
          const SizedBox(width: 8),
          _Small(icon: Icons.arrow_downward_rounded, label: 'أخّر', color: SafiColors.muted, onTap: onMoveDown),
          const SizedBox(width: 8),
          _Small(icon: Icons.delete_outline, label: 'حذف', color: SafiColors.muted, onTap: onRemove),
        ],
      );
    }
    if (failed) {
      return Row(
        children: [
          Expanded(
            child: _Primary(
              icon: Icons.refresh_rounded,
              label: 'إعادة المحاولة',
              color: SafiColors.gold,
              onTap: onRetry,
            ),
          ),
          const SizedBox(width: 8),
          _Small(icon: Icons.delete_outline, label: 'حذف من القائمة', color: SafiColors.red, onTap: onRemove),
        ],
      );
    }
    if (item.phase == DownloadPhase.done) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _Primary(
                  icon: Icons.play_arrow_rounded,
                  label: 'فتح',
                  color: SafiColors.gold,
                  onTap: onOpen,
                ),
              ),
              const SizedBox(width: 8),
              _Small(icon: Icons.ios_share_rounded, label: 'مشاركة', color: SafiColors.muted, onTap: onShare),
              const SizedBox(width: 8),
              _Small(icon: Icons.folder_open_rounded, label: 'المجلد', color: SafiColors.muted, onTap: onOpenFolder),
            ],
          ),
          const SizedBox(height: 8),
          _Small(
            icon: Icons.delete_outline,
            label: 'حذف من القائمة',
            color: SafiColors.muted,
            onTap: onRemove,
            wide: true,
          ),
        ],
      );
    }
    return _Primary(
      icon: Icons.delete_outline,
      label: 'حذف',
      color: SafiColors.muted,
      onTap: onRemove,
    );
  }

  /// سطر الترجمة في العنصر اللي خلص: نزلت، ولا تلقائية، ولا مفيش.
  String _subtitleNote() {
    final lang = _subtitleLang();
    if (lang == null) return '';
    return switch (item.subtitleState) {
      'manual' => ' · ترجمة $lang',
      'auto' => ' · ترجمة تلقائية من يوتيوب',
      'embedded' => ' · الترجمة جوّه الفيديو',
      _ => '',
    };
  }

  /// اسم اللغة المطلوبة من الخيارات، أو null لو مفيش ترجمة مطلوبة.
  String? _subtitleLang() {
    for (final option in item.extras) {
      if (option.key != '--sub-langs') continue;
      final value = option.value ?? '';
      if (value.isEmpty) return null;
      return switch (value) {
        'ar.*' => 'عربي',
        'en.*' => 'إنجليزي',
        'ar.*,en.*' => 'عربي أو إنجليزي',
        _ => 'الترجمة',
      };
    }
    return null;
  }

  String _subtitle() {
    switch (item.phase) {
      case DownloadPhase.queued:
        return 'مستني دوره في الطابور.';
      case DownloadPhase.paused:
        return 'متوقف عند ${item.percent.toStringAsFixed(0)}%، والتكميل بيكمّل من نفس النقطة.';
      case DownloadPhase.running:
        if (item.merging) return 'بيدمج الصورة والصوت…';
        final parts = <String>[
          formatSpeed(item.speedBytesPerSecond),
          formatEta(item.etaSeconds),
        ];
        if (item.isDemo) parts.add('عرض');
        return parts.join(' · ');
      case DownloadPhase.done:
        if (item.subtitleState == 'none') {
          final lang = _subtitleLang();
          if (lang != null) return 'مفيش ترجمة $lang للفيديو ده';
        }
        return 'محفوظ في مجلد Safi${_subtitleNote()}';
      case DownloadPhase.failed:
        // سبب الفشل مايتعرضش للمستخدم العادي.
        return SafiBuild.developerTools ? 'التنزيل وقف، والملف ما اتحفظش.' : '';
      case DownloadPhase.cancelled:
        return 'اتلغى، والملف ما اتحفظش.';
    }
  }
}

/// آخر سطر فيه ERROR من رسالة المحرك، من غير تكرار كلمة ERROR، وبحد أقصى
/// ٢٤٠ حرف. لو مفيش ERROR خالص بنعرض آخر سطر.
String readableError(String? message) {
  final raw = (message ?? '').trim();
  if (raw.isEmpty) return 'التنزيل وقف قبل ما يخلص. جرّب تاني.';
  final lines = raw
      .split(RegExp(r'[\r\n]+'))
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList();
  if (lines.isEmpty) return 'التنزيل وقف قبل ما يخلص. جرّب تاني.';
  final errors = lines.where((line) => line.toUpperCase().contains('ERROR')).toList();
  final picked = errors.isNotEmpty ? errors.last : lines.last;
  final cleaned = picked.replaceFirst(RegExp(r'^ERROR:\s*', caseSensitive: false), '');
  return cleaned.length > 240 ? '${cleaned.substring(0, 240)}…' : cleaned;
}

/// دايرة الحالة على يمين الكارت.
class _StateBadge extends StatelessWidget {
  const _StateBadge({required this.phase, required this.accent});

  final DownloadPhase phase;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final icon = switch (phase) {
      DownloadPhase.running => Icons.downloading_rounded,
      DownloadPhase.paused => Icons.pause_rounded,
      DownloadPhase.queued => Icons.schedule_rounded,
      DownloadPhase.done => Icons.check_rounded,
      DownloadPhase.failed => Icons.priority_high_rounded,
      DownloadPhase.cancelled => Icons.remove_rounded,
    };
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(color: accent.withValues(alpha: 0.16), shape: BoxShape.circle),
      child: Icon(icon, size: 18, color: accent),
    );
  }
}

/// الإجراء الأساسي: عرض الكارت، لون الحالة، ولمسة واحدة.
class _Primary extends StatelessWidget {
  const _Primary({
    required this.icon,
    required this.label,
    required this.color,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(SafiRadius.small),
      child: Container(
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(SafiRadius.small),
          border: Border.all(color: color.withValues(alpha: 0.42)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: color),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: color)),
          ],
        ),
      ),
    );
  }
}

/// إجراء ثانوي صغير: نص وأيقونة من غير خلفية، عشان مايزاحمش الأساسي.
class _Small extends StatelessWidget {
  const _Small({
    required this.icon,
    required this.label,
    required this.color,
    this.onTap,
    this.wide = false,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(SafiRadius.small),
      child: Container(
        height: 38,
        width: wide ? double.infinity : null,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(SafiRadius.small),
          border: Border.all(color: color.withValues(alpha: 0.22)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
