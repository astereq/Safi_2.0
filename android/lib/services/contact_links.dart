import 'app_launcher.dart';

/// طرق التواصل مع مطوّر صافي.
///
/// كل حاجة محلية: الزرار بيفتح تطبيق المحادثة اللي على الجهاز وخلاص — مفيش أي
/// طلب شبكة من التطبيق نفسه، ومفيش تتبّع ولا إحصاء.
class ContactLinks {
  const ContactLinks._();

  /// رقم واتساب صاحب المشروع (بصيغة دولية بدون +).
  static const String whatsapp = 'https://wa.me/201029306603';

  /// نفس الرقم مكتوب للعرض، عشان اللي مش قادر يفتح واتساب يقدر ينسخه.
  static const String whatsappDisplay = '+20 102 930 6603';

  /// واتساب صاحب المشروع.
  static const ContactTarget whatsappTarget = ContactTarget(url: whatsapp);

  /// رقم واتساب صاحب النسخة دي.
  static const String ownerWhatsapp = 'https://wa.me/201276005851';

  /// رقم صاحب النسخة مكتوب للعرض.
  static const String ownerWhatsappDisplay = '+20 127 600 5851';

  /// واتساب صاحب النسخة دي.
  static const ContactTarget ownerWhatsappTarget = ContactTarget(url: ownerWhatsapp);

  /// بيفتح الوجهة، وبيرجّع false لو الجهاز مش قادر يفتحها.
  static Future<bool> open(ContactTarget target) => AppLauncher.open(target.url);
}

/// وجهة واحدة: رابط بيتفتح في تطبيق المحادثة اللي على الجهاز.
class ContactTarget {
  const ContactTarget({required this.url});

  final String url;
}
