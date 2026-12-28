import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/contact_links.dart';
import 'package:safi_app/widgets/contact_sheet.dart';

/// نقطة التواصل: رقم واحد على واتساب، وشيت فيه سطر واحد بس.
///
/// المهم هنا إن الرقم يفضل صح، وإن الشيت مايعرضش طريق تاني مابقاش موجود.
void main() {
  test('whatsapp targets are the two developer numbers', () {
    expect(ContactLinks.whatsapp, 'https://wa.me/201029306603');
    expect(ContactLinks.whatsappTarget.url, 'https://wa.me/201029306603');
    expect(ContactLinks.ownerWhatsapp, 'https://wa.me/201276005851');
    expect(ContactLinks.ownerWhatsappTarget.url, 'https://wa.me/201276005851');
  });

  testWidgets('the sheet offers whatsapp only', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ContactSheet())),
    );
    await tester.pumpAndSettle();
    expect(find.text('Gamal Nasser Gamal'), findsOneWidget);
    expect(find.text('Saeed Ebrahim'), findsOneWidget);
    expect(find.text('تيليجرام'), findsNothing);
    expect(find.textContaining('t.me'), findsNothing);
  });
}
