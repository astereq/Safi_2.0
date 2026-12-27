/// تجهيز فيديو للمشاهدة جوّه التطبيق: لما يوتيوب مايديش نسخة واحدة فيها
/// صورة وصوت، بننزّل الصورة والصوت وندمجهم في الكاش ونشغّل الناتج.
library;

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

/// عنوان الصف اللي بيتداس عليه للمشاهدة.
String watchRowLabel(String qualityLabel, {required bool needsPrepare}) =>
    needsPrepare ? 'شاهد دلوقتي · $qualityLabel · بيتجهّز الأول' : 'شاهد دلوقتي · $qualityLabel';
