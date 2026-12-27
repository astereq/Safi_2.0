import 'package:flutter/material.dart';

import '../services/browser_policy.dart';
import '../theme/app_theme.dart';

/// هيكل المتصفح الداخلي اللي بيبان للمستخدم.
///
/// الصفحة نفسها (الـWebView) بتوصل جوّه [surface]، والباقي هنا: شريط فوق
/// فيه إغلاق واسم الصفحة ورجوع وتحديث وفتح في المتصفح، وسطر تحميل رفيع،
/// وسطر الفشل الوحيد. الفصل ده مقصود: الشكل كله بيتشاف ويتختبر من غير
/// جهاز أندرويد، والصفحة بس هي اللي محتاجة جهاز.
class BrowserChrome extends StatelessWidget {
  const BrowserChrome({
    super.key,
    required this.surface,
    required this.loading,
    required this.failed,
    required this.canGoBack,
    required this.onBack,
    required this.onReload,
    required this.onOpenExternal,
    required this.onClose,
    this.title = 'يوتيوب',
    this.firstLoad = false,
    this.startPanel,
  });

  /// الـWebView نفسه، أو أي حاجة بتتحط مكانه.
  final Widget surface;

  /// الصفحة لسه بتفتح.
  final bool loading;

  /// لسه مفيش صفحة اترسمت خالص: هنا بس بنعرض دوّارة في النص،
  /// بعد كده سطر رفيع فوق بيكفي.
  final bool firstLoad;

  /// الصفحة نفسها مفتحتش: بنعرض سطر واحد وزرار المتصفح.
  final bool failed;

  /// فيه صفحة قبل دي جوّه المتصفح.
  final bool canGoBack;

  final VoidCallback onBack;
  final VoidCallback onReload;
  final VoidCallback onOpenExternal;
  final VoidCallback onClose;

  /// اسم الموقع اللي مفتوح، من نفس جدول الشرائح.
  final String title;

  /// صفحة البداية بدل الصفحة نفسها: بتظهر لما المتصفح يتفتح من غير عنوان
  /// («المزيد»)، والمستخدم بيكتب أو بيلصق أي موقع.
  final Widget? startPanel;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: SafiColors.background,
      child: Column(
        children: [
          _BrowserTopBar(
            title: title,
            canGoBack: canGoBack,
            onBack: onBack,
            onReload: onReload,
            onOpenExternal: onOpenExternal,
            onClose: onClose,
          ),
          SizedBox(
            height: 2,
            child: loading
                ? const LinearProgressIndicator(
                    minHeight: 2,
                    backgroundColor: SafiColors.surfaceAlt,
                    valueColor: AlwaysStoppedAnimation<Color>(SafiColors.gold),
                  )
                : null,
          ),
          Expanded(
            child: startPanel != null && !failed
                ? startPanel!
                : failed
                ? _FailurePanel(onOpenExternal: onOpenExternal)
                : Stack(
                    fit: StackFit.expand,
                    children: [
                      surface,
                      if (loading && firstLoad) const _OpeningLine(),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _BrowserTopBar extends StatelessWidget {
  const _BrowserTopBar({
    required this.title,
    required this.canGoBack,
    required this.onBack,
    required this.onReload,
    required this.onOpenExternal,
    required this.onClose,
  });

  final String title;
  final bool canGoBack;
  final VoidCallback onBack;
  final VoidCallback onReload;
  final VoidCallback onOpenExternal;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: const BoxDecoration(
        color: Color(0xF20C0E0D),
        border: Border(bottom: BorderSide(color: SafiColors.line)),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.close_rounded, size: 20),
            color: SafiColors.muted,
            tooltip: 'إغلاق',
            onPressed: onClose,
          ),
          Flexible(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: SafiColors.text,
              ),
            ),
          ),
          const Spacer(),
          if (canGoBack)
            IconButton(
              icon: const Icon(Icons.arrow_back, size: 20),
              color: SafiColors.muted,
              tooltip: 'رجوع',
              onPressed: onBack,
            ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded, size: 20),
            color: SafiColors.muted,
            tooltip: 'تحديث',
            onPressed: onReload,
          ),
          IconButton(
            icon: const Icon(Icons.open_in_browser_rounded, size: 20),
            color: SafiColors.gold,
            tooltip: 'افتح في المتصفح',
            onPressed: onOpenExternal,
          ),
        ],
      ),
    );
  }
}

/// أول فتح: الصفحة لسه سودة، فبنقول إن فيه حاجة بتحصل بدل شاشة فاضية.
class _OpeningLine extends StatelessWidget {
  const _OpeningLine();

  @override
  Widget build(BuildContext context) {
    return const IgnorePointer(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4, color: SafiColors.gold),
            ),
            SizedBox(height: 12),
            Text(
              'بيفتح…',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: SafiColors.text),
            ),
          ],
        ),
      ),
    );
  }
}

/// سطر الفشل الوحيد: جملة واحدة وزرار واحد.
class _FailurePanel extends StatelessWidget {
  const _FailurePanel({required this.onOpenExternal});

  final VoidCallback onOpenExternal;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.wifi_off_rounded, size: 24, color: SafiColors.muted),
            const SizedBox(height: 10),
            const Text(
              BrowserPolicy.failureLine,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, height: 1.6, color: SafiColors.text),
            ),
            const SizedBox(height: 14),
            InkWell(
              onTap: onOpenExternal,
              borderRadius: BorderRadius.circular(SafiRadius.small),
              child: Container(
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: SafiColors.gold,
                  borderRadius: BorderRadius.circular(SafiRadius.small),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.open_in_browser_rounded, size: 16, color: Color(0xFF14100A)),
                    SizedBox(width: 6),
                    Text(
                      'افتح في المتصفح',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF14100A),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// صفحة بداية المتصفح لما يتفتح من غير عنوان: مكان تكتب أو تلصق فيه أي موقع.
///
/// مش قايمة مواقع ولا اختصار ليوتيوب: المستخدم بيكتب اللي هو عايزه، والصفحة
/// بتروح له في نفس المتصفح. أي حاجة مش http/https بتترفض في صمت.
class BrowserStartPanel extends StatefulWidget {
  const BrowserStartPanel({super.key, required this.onSubmit});

  /// بيتنده بالعنوان بعد التحقق منه.
  final ValueChanged<String> onSubmit;

  @override
  State<BrowserStartPanel> createState() => BrowserStartPanelState();
}

class BrowserStartPanelState extends State<BrowserStartPanel> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// بيحوّل اللي اتكتب لعنوان كامل: «example.com» بتتحوّل لـhttps، واليوزر
  /// اللي بيلصق عنوان كامل بيتسيب زي ما هو.
  static String? normalize(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;
    final withScheme = text.contains('://') ? text : 'https://$text';
    final uri = Uri.tryParse(withScheme);
    if (uri == null || uri.host.isEmpty) return null;
    if (BrowserPolicy.decide(withScheme) != BrowserNavDecision.follow) return null;
    return withScheme;
  }

  void _submit() {
    final url = normalize(_controller.text);
    if (url == null) return;
    widget.onSubmit(url);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'افتح أي موقع',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: SafiColors.text),
          ),
          const SizedBox(height: 6),
          const Text(
            'اكتب أو الصق عنوان الموقع، وهيفتح هنا في نفس المتصفح.',
            style: TextStyle(fontSize: 11.5, height: 1.6, color: SafiColors.muted),
          ),
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(SafiRadius.small),
              border: Border.all(color: SafiColors.edge),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: TextField(
              controller: _controller,
              textDirection: TextDirection.ltr,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.go,
              onSubmitted: (_) => _submit(),
              style: const TextStyle(fontSize: 13, color: SafiColors.text),
              decoration: const InputDecoration(
                hintText: 'example.com',
                hintStyle: TextStyle(fontSize: 13, color: SafiColors.muted),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 13),
              ),
            ),
          ),
          const SizedBox(height: 10),
          InkWell(
            onTap: _submit,
            borderRadius: BorderRadius.circular(SafiRadius.small),
            child: Container(
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: SafiColors.gold,
                borderRadius: BorderRadius.circular(SafiRadius.small),
              ),
              child: const Text(
                'افتح',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF14100A),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
