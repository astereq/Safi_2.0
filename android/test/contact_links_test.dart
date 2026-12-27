import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/contact_links.dart';

/// نقطة التواصل: رقم واحد، وطريق تيليجرام بيرجع لواتساب لو مفيش يوزر متظبّط.
///
/// المهم هنا إن الزرار مايفتحش صفحة ميتة على t.me، وإن الرقم يفضل صح.
void main() {
  test('whatsapp target is the developer number', () {
    expect(ContactLinks.whatsappTarget.url, 'https://wa.me/201029306603');
    expect(ContactLinks.whatsappTarget.fellBack, isFalse);
    expect(ContactLinks.whatsappTarget.notice, isNull);
  });

  test('telegram falls back to whatsapp while no username is set', () {
    final target = ContactLinks.telegramTarget();
    expect(target.fellBack, isTrue);
    expect(target.url, ContactLinks.whatsapp);
    expect(target.notice, isNotNull);
    expect(target.notice!.contains('واتساب'), isTrue);
  });

  test('the fallback never opens an empty t.me page', () {
    final target = ContactLinks.telegramTarget();
    expect(target.url, isNot('https://t.me/'));
    expect(target.url, isNot(contains('t.me/')));
  });
}
