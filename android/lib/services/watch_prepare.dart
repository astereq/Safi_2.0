/// تجهيز فيديو للمشاهدة جوّه التطبيق: لما يوتيوب مايديش نسخة واحدة فيها
/// صورة وصوت، بننزّل الصورة والصوت وندمجهم في الكاش ونشغّل الناتج.
library;

import '../models/models.dart';

/// خطأ التجهيز، بجملة واحدة تتعرض للمستخدم.
class WatchPrepareError implements Exception {
  const WatchPrepareError(this.message);

  final String message;

  @override
  String toString() => message;
}

/// نص الصف وهو بيجهّز: النسبة لو موجودة، وإلا كلمة بسيطة.
String watchPrepareLabel(double? percent) {
  if (percent == null) return 'بنجهّز الفيديو…';
  final value = percent.isFinite ? percent.clamp(0, 100).round() : 0;
  return 'بنجهّز الفيديو… $value٪';
}

/// جملة الفشل: بتقول إن التجهيز ماحصلش، وبترجّع المستخدم للتنزيل.
const String watchPrepareFailure = 'مش عارف أجهّز نسخة تتشاف. نزّله من القايمة تحت وشوفه من المكتبة.';

/// الجودة اللي بنشغّل بيها على طول لما المستخدم يدوس على علامة التشغيل.
///
/// أصغر جودة من غير صوت هي أسرع حاجة تتجهّز وتتدمج، فالمستخدم يشوف الفيديو
/// بسرعة؛ ولو مفيش غير ستريم فيه صوت بنستخدمه زي ما هو. لو مفيش أي فيديو
/// خالص بنرجّع null والواجهة تقول كده بدل ما تعلّق.
FormatOption? watchSourceFor(List<FormatOption> formats) {
  final video = formats.where((option) => option.kind == FormatKind.video).toList();
  if (video.isEmpty) return null;
  final videoOnly = video.where((option) => !option.hasAudio).toList()
    ..sort((a, b) => (a.height ?? 0).compareTo(b.height ?? 0));
  if (videoOnly.isNotEmpty) return videoOnly.first;
  video.sort((a, b) => (a.height ?? 0).compareTo(b.height ?? 0));
  return video.first;
}

/// عنوان صف المشاهدة: كلام، مش رقم.
///
/// رقم الزرار بيخص التنزيل، فلو حطينا رقم تاني بنفس الحجم هنا المستخدم بيقرا
/// رقمين لنفس الفيديو ويحسبها غلطة. فالعنوان بيقول الصف ده إيه، والجودة
/// بتتكتب خفيفة على الجنب في [watchRowMeta].
String watchRowTitle({required bool picked}) =>
    picked ? 'شاهد دلوقتي' : 'شاهد دلوقتي (أسرع جودة)';

/// الجزء الهادي في آخر صف المشاهدة: الجودة اللي هتتجهّز، ومن غير تنزيل.
String watchRowMeta(String qualityLabel, {bool preparing = false}) =>
    preparing ? 'بيتجهّز' : '$qualityLabel · بدون تنزيل';
