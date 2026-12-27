/// قواعد المتصفح الداخلي: كل قرار بيتاخد هنا، من غير أي بلوجن، عشان
/// يتختبر لوحده ويتشرح في مكان واحد.
library;

/// عنوان يوتيوب اللي المتصفح بيفتحه أول مرة.
const String youtubeBrowserHome = 'https://m.youtube.com/';

/// وصف المتصفح اللي بنقدّمه للصفحة.
///
/// الـWebView بيحط "wv" في وصفه، ويوتيوب بيعرض نسخة محدودة لما يشوفه.
/// الوصف ده هو نفس محرك الجهاز، بس معرّف كروم على أندرويد: الصفحة بتفتح
/// زي ما بتفتح في المتصفح.
const String browserUserAgent =
    'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36';

/// قرار واحد في أي تنقّل جوّه المتصفح.
enum BrowserNavDecision {
  /// بنكمّل للصفحة الجديدة.
  follow,

  /// بنرفض التنقّل في صمت، والصفحة بتفضل زي ما هي.
  ignore,
}

class BrowserPolicy {
  const BrowserPolicy._();

  /// الجملة الوحيدة اللي بتظهر لو الصفحة نفسها مفتحتش.
  static const String failureLine = 'الصفحة مفتحتش. تقدر تفتحها في المتصفح.';

  /// http و https بس.
  ///
  /// أي مخطط تاني (intent:// و market:// و tel: و mailto: و blob: و data:)
  /// بيحاول يفتح تطبيق تاني أو يعمل ملف، والاتنين مش مكان المتصفح ده:
  /// بيترفضوا في صمت من غير أي رسالة، والصفحة بتفضل مكانها.
  static BrowserNavDecision decide(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return BrowserNavDecision.ignore;
    if (uri.scheme != 'http' && uri.scheme != 'https') return BrowserNavDecision.ignore;
    if (isDownloadAttempt(uri)) return BrowserNavDecision.ignore;
    return BrowserNavDecision.follow;
  }

  /// يوتيوب بيحاول يبدأ تنزيل من روابط الميديا الخام.
  ///
  /// المتصفح مابينزّلش حاجة بنفسه، فلو سبنا الطلب بيفضل معلّق والصفحة
  /// مستنية تنزيل مش هيحصل. بنرفضه في صمت: الصفحة مابتتغيّرش والصف
  /// مابيقعش.
  static bool isDownloadAttempt(Uri uri) {
    final host = uri.host.toLowerCase();
    if (host == 'googlevideo.com' || host.endsWith('.googlevideo.com')) return true;
    final path = uri.path.toLowerCase();
    if (path.contains('videoplayback')) return true;
    return _downloadExtensions.any(path.endsWith);
  }

  static const _downloadExtensions = <String>['.mp4', '.m4a', '.webm', '.apk', '.zip'];

  /// الخطأ ده معناه إن الصفحة نفسها مفتحتش؟
  ///
  /// مورد فرعي فشل (صورة أو إعلان) مش معناه إن الصفحة واقعة، والطلب
  /// الملغي (-999، بيحصل مع كل تنقّل جديد) مش خطأ أصلًا.
  static bool isFatalLoadError({required int errorCode, required bool? isForMainFrame}) {
    if (isForMainFrame == false) return false;
    if (errorCode == -999) return false;
    return true;
  }
}
