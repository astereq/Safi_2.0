import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../services/browser_policy.dart';
import '../theme/app_theme.dart';
import '../widgets/browser_chrome.dart';

/// يوتيوب نفسه جوّه التطبيق.
///
/// اللي بيشغّل الفيديو هنا هو يوتيوب في الويب، مش محرك التنزيل: مفيش أي
/// حاجة في المسار ده بتعدّي على المحرك ولا على فحص رابط. لو الصفحة بتفتح
/// في متصفح الجهاز، بتفتح هنا بنفس الشكل، وبالشريط السفلي بتاع التطبيق
/// ظاهر تحتها.
class YoutubeBrowserScreen extends StatefulWidget {
  const YoutubeBrowserScreen({
    super.key,
    required this.onOpenExternal,
    required this.onClose,
    this.initialUrl = youtubeBrowserHome,
    this.title = 'يوتيوب',
  });

  /// بيفتح نفس الصفحة في متصفح الجهاز (كروم): مسار بديل، مش بديل للصفحة.
  final ValueChanged<String> onOpenExternal;

  /// إغلاق المتصفح والرجوع للتطبيق.
  final VoidCallback onClose;

  final String initialUrl;

  /// اسم الموقع اللي بيظهر في الشريط العلوي.
  final String title;

  @override
  State<YoutubeBrowserScreen> createState() => _YoutubeBrowserScreenState();
}

class _YoutubeBrowserScreenState extends State<YoutubeBrowserScreen> {
  WebViewController? _controller;
  bool _loading = true;
  bool _failed = false;
  bool _canGoBack = false;
  String? _currentUrl;

  /// أول صفحة اترسمت خلاص: بعدها التحميل بيتعرض كسطر رفيع مش دوّارة.
  bool _painted = false;

  @override
  void initState() {
    super.initState();
    // على الويب مفيش WebView: بنقول السطر ونسيب زرار المتصفح.
    if (!kIsWeb) _create();
  }

  void _create() {
    final controller = WebViewController.fromPlatformCreationParams(
      const PlatformWebViewControllerCreationParams(),
    );
    controller
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(SafiColors.background)
      ..setUserAgent(browserUserAgent)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) {
            if (!mounted) return;
            setState(() {
              _loading = true;
              _failed = false;
              _currentUrl = url;
            });
            _syncCanGoBack();
          },
          onPageFinished: (url) {
            if (!mounted) return;
            setState(() {
              _loading = false;
              _painted = true;
              _currentUrl = url;
            });
            _syncCanGoBack();
          },
          onNavigationRequest: (request) =>
              BrowserPolicy.decide(request.url) == BrowserNavDecision.follow
                  ? NavigationDecision.navigate
                  : NavigationDecision.prevent,
          onWebResourceError: (error) {
            if (!BrowserPolicy.isFatalLoadError(
              errorCode: error.errorCode,
              isForMainFrame: error.isForMainFrame,
            )) {
              return;
            }
            if (!mounted) return;
            setState(() {
              _loading = false;
              _failed = true;
            });
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.initialUrl));
    _controller = controller;
  }

  Future<void> _syncCanGoBack() async {
    final controller = _controller;
    if (controller == null) return;
    final value = await controller.canGoBack();
    if (!mounted || value == _canGoBack) return;
    setState(() => _canGoBack = value);
  }

  /// زر الرجوع بتاع أندرويد: بيرجع صفحة جوّه المتصفح، وبعد آخر صفحة
  /// بيقفل المتصفح نفسه.
  Future<void> _handleBack() async {
    final controller = _controller;
    if (controller != null && await controller.canGoBack()) {
      await controller.goBack();
      await _syncCanGoBack();
      return;
    }
    widget.onClose();
  }

  void _reload() {
    if (_failed) {
      setState(() {
        _failed = false;
        _loading = true;
      });
    }
    _controller?.reload();
  }

  void _openExternal() => widget.onOpenExternal(_currentUrl ?? widget.initialUrl);

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: BrowserChrome(
        title: widget.title,
        surface: controller == null
            ? const ColoredBox(color: SafiColors.background)
            : WebViewWidget(controller: controller),
        loading: _loading && !_failed,
        firstLoad: !_painted,
        failed: _failed || kIsWeb,
        canGoBack: _canGoBack,
        onBack: _handleBack,
        onReload: _reload,
        onOpenExternal: _openExternal,
        onClose: widget.onClose,
      ),
    );
  }
}
