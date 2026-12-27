import 'app_launcher.dart';

/// طرق التواصل مع مطوّر صافي.
///
/// كل حاجة محلية: الزرار بيفتح تطبيق المحادثة اللي على الجهاز وخلاص — مفيش أي
/// طلب شبكة من التطبيق نفسه، ومفيش تتبّع ولا إحصاء.
class ContactLinks {
  const ContactLinks._();

  /// رقم واتساب المطوّر (بصيغة دولية بدون +).
  static const String whatsapp = 'https://wa.me/201029306603';

  /// يوزر تيليجرام. فاضي = مش متظبّط، والزرار بيرجع لواتساب بدل ما يفتح صفحة
  /// ميتة على t.me.
  static const String telegramUsername = '';

  /// واتساب: الطريق الأسرع.
  static const ContactTarget whatsappTarget = ContactTarget(url: whatsapp);

  /// تيليجرام: لو مفيش يوزر متظبّط بنرجع لواتساب ومعانا سطر بيقول كده.
  static ContactTarget telegramTarget() {
    final username = telegramUsername.trim();
    if (username.isEmpty) {
      return const ContactTarget(
        url: whatsapp,
        notice: 'تيليجرام لسه مش متظبّط، ففتحتلك واتساب.',
        fellBack: true,
      );
    }
    return ContactTarget(url: 'https://t.me/$username');
  }

  /// بيفتح الوجهة، وبيرجّع false لو الجهاز مش قادر يفتحها.
  static Future<bool> open(ContactTarget target) => AppLauncher.open(target.url);
}

/// وجهة واحدة: رابط، وسطر اختياري يوضّح إننا رجعنا لحاجة تانية.
class ContactTarget {
  const ContactTarget({required this.url, this.notice, this.fellBack = false});

  final String url;
  final String? notice;
  final bool fellBack;
}
