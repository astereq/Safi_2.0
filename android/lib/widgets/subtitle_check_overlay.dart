import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// بلوك البحث عن ترجمة: مموّه في نص الشاشة، من نفس عيلة «بنجهّز الفيديو».
///
/// ده انتظار مش سؤال: بيفضل ظاهر لحد ما الإجابة توصل (لغات، أو «مفيش
/// ترجمة»)، وبعدها بيقفل لوحده. مفيش أي زرار هنا.
class SubtitleCheckOverlay extends StatelessWidget {
  const SubtitleCheckOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    // Material عشان النص ياخد خط التطبيق من الثيم: البلوك مش جوّه Material
    // افتراضيًا، فبدون كده الحروف العربية بتطلع مربعات.
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: <Widget>[
        // الستارة: الشيت وراها بيفضل باين بس مموّه، والدوسة مش بتعدّي.
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {},
            child: const ColoredBox(color: Color(0x99000000)),
          ),
        ),
        Center(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 46),
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
            decoration: BoxDecoration(
              color: const Color(0xF214161A),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: SafiColors.gold.withValues(alpha: 0.38)),
              boxShadow: const <BoxShadow>[BoxShadow(color: SafiColors.glow, blurRadius: 28)],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.2, color: SafiColors.gold),
                ),
                const SizedBox(width: 14),
                Flexible(
                  child: Text(
                    'استنى شوية… بندوّر على ترجمة ولا لا',
                    style: TextStyle(fontSize: 12.5, height: 1.5, color: SafiColors.text),
                  ),
                ),
              ],
            ),
          ),
        ),
        ],
      ),
    );
  }
}
