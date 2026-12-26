import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/ytdlp_service.dart';
import '../theme/app_theme.dart';
import '../widgets/download_row.dart';

class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({
    super.key,
    required this.folders,
    required this.items,
    required this.onCancel,
    required this.onRemove,
    required this.onRetry,
    required this.onOpen,
    required this.onShare,
    required this.onOpenFolder,
    required this.onPause,
    required this.onResume,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.canMoveUp,
    required this.canMoveDown,
  });

  final SaveFolders folders;
  final List<DownloadItem> items;
  final ValueChanged<DownloadItem> onCancel;
  final ValueChanged<DownloadItem> onRemove;
  final ValueChanged<DownloadItem> onRetry;
  final ValueChanged<DownloadItem> onOpen;
  final ValueChanged<DownloadItem> onShare;
  final ValueChanged<DownloadItem> onOpenFolder;
  final ValueChanged<DownloadItem> onPause;
  final ValueChanged<DownloadItem> onResume;
  final ValueChanged<DownloadItem> onMoveUp;
  final ValueChanged<DownloadItem> onMoveDown;
  final bool Function(DownloadItem item) canMoveUp;
  final bool Function(DownloadItem item) canMoveDown;

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  int _filter = 0;

  @override
  Widget build(BuildContext context) {
    final items = switch (_filter) {
      1 => widget.items.where((item) => item.isLive).toList(),
      2 => widget.items.where((item) => item.phase == DownloadPhase.done).toList(),
      _ => widget.items,
    };

    final live = widget.items.where((item) => item.isActive).length;
    final waiting = widget.items.where((item) => item.isQueued).length;

    return SafiBackground(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                const Text('التنزيلات', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text('${widget.items.length}', style: SafiText.label.copyWith(color: SafiColors.gold)),
                ),
                const Spacer(),
                if (live > 0 || waiting > 0)
                  Text(
                    '$live شغّال · $waiting مستني',
                    style: SafiText.label,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 34,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              children: [
                for (var i = 0; i < 3; i++)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: InkWell(
                      onTap: () => setState(() => _filter = i),
                      borderRadius: BorderRadius.circular(SafiRadius.chip),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 13),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _filter == i
                              ? SafiColors.gold.withValues(alpha: 0.16)
                              : Colors.white.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(SafiRadius.chip),
                          border: Border.all(
                            color: _filter == i
                                ? SafiColors.gold.withValues(alpha: 0.5)
                                : SafiColors.edge,
                          ),
                        ),
                        child: Text(
                          ['الكل', 'قيد التنزيل', 'مكتمل'][i],
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: _filter == i ? SafiColors.gold : SafiColors.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: _EmptyState(
                      icon: _filter == 2
                          ? Icons.download_done_rounded
                          : Icons.download_rounded,
                      title: _filter == 0
                          ? 'مفيش تنزيلات لسه'
                          : _filter == 1
                              ? 'مفيش حاجة شغالة دلوقتي'
                              : 'مفيش ملفات خلصت لسه',
                      body: 'الصق رابط في الرئيسية، اختار الجودة، وهتلاقيه هنا.',
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.only(bottom: 18),
                    children: [
                      for (final item in items)
                        DownloadRow(
                          item: item,
                          onCancel: () => widget.onCancel(item),
                          onRemove: () => widget.onRemove(item),
                          onRetry: () => widget.onRetry(item),
                          onOpen: () => widget.onOpen(item),
                          onShare: () => widget.onShare(item),
                          onOpenFolder: () => widget.onOpenFolder(item),
                          onPause: () => widget.onPause(item),
                          onResume: () => widget.onResume(item),
                          onMoveUp: widget.canMoveUp(item) ? () => widget.onMoveUp(item) : null,
                          onMoveDown: widget.canMoveDown(item) ? () => widget.onMoveDown(item) : null,
                        ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
                        child: Text(
                          'الملفات اللي خلصت: الفيديو في ${widget.folders.video} وبيظهر في الجاليري، '
                          'والصوت في ${widget.folders.audio} وبيظهر في تطبيق الموسيقى وفي الملفات. '
                          '«إلغاء» بيوقف التنزيل الشغّال، و«حذف» بيشيل العنصر من القائمة بس. '
                          'مفيش أي حاجة بتترفع لأي سيرفر.',
                          style: SafiText.meta.copyWith(fontSize: 10.5, height: 1.7),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}


/// شاشة فاضية: أيقونة، سطر يشرح الحالة، وجملة تقول الخطوة الجاية.
class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.title, required this.body});

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(26, 40, 26, 30),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: SafiColors.gold.withValues(alpha: 0.10),
              shape: BoxShape.circle,
              border: Border.all(color: SafiColors.gold.withValues(alpha: 0.22)),
            ),
            child: Icon(icon, size: 26, color: SafiColors.gold),
          ),
          const SizedBox(height: 16),
          Text(title, textAlign: TextAlign.center, style: SafiText.section),
          const SizedBox(height: 8),
          Text(body, textAlign: TextAlign.center, style: SafiText.meta.copyWith(height: 1.7)),
        ],
      ),
    );
  }
}
