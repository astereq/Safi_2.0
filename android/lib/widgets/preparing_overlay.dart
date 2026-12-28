import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// بلوك مموّه في وسط الشاشة وهو بيجهّز الفيديو.
///
/// مش سبينر: حركة صغيرة هادية بتلف في نفسها (إيد بتستنى) في لون التطبيق
/// الذهبي، وسطر بيقول إيه اللي بيحصل. بيقفل لوحده أول ما البيانات توصل، أو
/// بعد ١٠ ثواني والشيت بيكمّل بهيكل متحرك.
class PreparingOverlay extends StatefulWidget {
  const PreparingOverlay({super.key, this.label = 'بنجهّز الفيديو… اصبر شوية'});

  final String label;

  @override
  State<PreparingOverlay> createState() => _PreparingOverlayState();
}

class _PreparingOverlayState extends State<PreparingOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Material عشان النص ياخد خط التطبيق من الثيم: الحوار مش جوّه Material
    // افتراضيًا، فبدون كده الحروف العربية بتطلع مربعات.
    return Material(
      type: MaterialType.transparency,
      child: Center(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 46),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
        decoration: BoxDecoration(
          color: const Color(0xF214161A),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: SafiColors.gold.withValues(alpha: 0.38)),
          boxShadow: const <BoxShadow>[BoxShadow(color: SafiColors.glow, blurRadius: 28)],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SizedBox(width: 64, height: 64, child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) => CustomPaint(
                painter: _WaitingPainter(progress: _controller.value),
                child: const Center(
                  child: Icon(Icons.pan_tool_alt_rounded, size: 20, color: SafiColors.gold),
                ),
              ),
            )),
            const SizedBox(height: 12),
            Text(
              widget.label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: SafiColors.text),
            ),
            const SizedBox(height: 4),
            const Text(
              'ثواني ويكون جاهز',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10.5, color: SafiColors.muted),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

/// حلقة ذهبية ناقصة بتلف بهدوء، وفيها نقطة صغيرة بتتنفّس — حركة استنى، مش
/// مؤشر تحميل.
class _WaitingPainter extends CustomPainter {
  const _WaitingPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 3;
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = SafiColors.gold.withValues(alpha: 0.16);
    canvas.drawCircle(center, radius, track);

    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..color = SafiColors.gold.withValues(alpha: 0.85);
    // قوس واحد بيلف دورة كاملة في ٢.٢ ثانية.
    final start = progress * 2 * math.pi - 1.2;
    canvas.drawArc(Rect.fromCircle(center: center, radius: radius), start, 1.5, false, arc);

    // نقطة صغيرة بتلف في اتجاه معاكس، بتدي إحساس إن فيه حاجة بتتنفّس.
    final dotAngle = -progress * 2 * math.pi;
    final dotCenter = Offset(
      center.dx + radius * 0.62 * math.cos(dotAngle),
      center.dy + radius * 0.62 * math.sin(dotAngle),
    );
    canvas.drawCircle(
      dotCenter,
      2.2,
      Paint()..color = SafiColors.gold.withValues(alpha: 0.55),
    );
  }

  @override
  bool shouldRepaint(covariant _WaitingPainter oldDelegate) => oldDelegate.progress != progress;
}
