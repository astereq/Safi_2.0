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
    this.initialUrl,
    this.title = 'يوتيوب',
    this.startMode = BrowserStartMode.address,
  });

  /// بيفتح نفس الصفحة في متصفح الجهاز (كروم): مسار بديل، مش بديل للصفحة.
  final ValueChanged<String> onOpenExternal;

  /// إغلاق المتصفح والرجوع للتطبيق.
  final VoidCallback onClose;

  /// العنوان اللي المتصفح بيفتحه على طول. null يعني صفحة بداية فيها مكان
  /// تكتب فيه أي موقع (مسار «المزيد»).
  final String? initialUrl;

  /// اسم الموقع اللي بيظهر في الشريط العلوي.
  final String title;

  /// صفحة البداية: عنوان أي موقع، أو بحث يوتيوب (من غير صفحة رئيسية).
  final BrowserStartMode startMode;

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
    // من غير عنوان مفيش تحميل: صفحة البداية هي اللي بتبدأ.
    final url = widget.initialUrl;
    if (!kIsWeb && url != null) _create(url);
  }

  void _create(String url) {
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
      ..loadRequest(Uri.parse(url));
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
    if (controller != null) {
      try {
        // صفحة جوّه المتصفح: بنرجع لها. أي فشل من المتصفح نفسه (صفحة
        // فيديو ماسكة التاريخ، أو استدعاء بيرمي) مايمنعش الخروج.
        if (await controller.canGoBack()) {
          await controller.goBack();
          await _syncCanGoBack();
          return;
        }
      } catch (_) {
        // بنكمّل للخروج تحت.
      }
    }
    // آخر صفحة: الرجوع بيقفل المتصفح ويرجّع المستخدم للتطبيق على طول.
    widget.onClose();
  }

  Widget _startPanel() {
    if (widget.startMode == BrowserStartMode.youtubeSearch) {
      return BrowserStartPanel(
        onSubmit: _startFrom,
        heading: youtubeStartHeading,
        explanation: youtubeStartExplanation,
        hint: youtubeStartHint,
        buttonLabel: 'ابحث',
        transform: BrowserStartPanelState.youtubeTarget,
      );
    }
    return BrowserStartPanel(
      onSubmit: _startFrom,
      fieldDirection: TextDirection.ltr,
    );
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

  void _openExternal() {
    final url = _currentUrl ?? widget.initialUrl;
    if (url == null) return;
    widget.onOpenExternal(url);
  }

  /// من صفحة البداية: بننشئ المتصفح على العنوان اللي المستخدم كتبه.
  void _startFrom(String url) {
    if (kIsWeb) {
      widget.onOpenExternal(url);
      return;
    }
    setState(() {
      _loading = true;
      _failed = false;
      _currentUrl = url;
    });
    if (_controller == null) {
      _create(url);
    } else {
      _controller!.loadRequest(Uri.parse(url));
    }
  }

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
        startPanel: controller == null ? _startPanel() : null,
        surface: controller == null
            ? const ColoredBox(color: SafiColors.background)
            : WebViewWidget(controller: controller),
        loading: _loading && !_failed,
        firstLoad: !_painted,
        failed: _failed,
        canGoBack: _canGoBack,
        onBack: _handleBack,
        onReload: _reload,
        onOpenExternal: _openExternal,
        onClose: widget.onClose,
      ),
    );
  }
}

/// وضع بداية المتصفح.
enum BrowserStartMode {
  /// «المزيد»: عنوان أي موقع.
  address,

  /// يوتيوب: بحث بس، من غير صفحة رئيسية.
  youtubeSearch,
}
