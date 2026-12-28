import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// مفتاح صغير بألوان التطبيق: مقفول رمادي، مفتوح دهب.
class SafiToggle extends StatelessWidget {
  const SafiToggle({
    super.key,
    required this.on,
    required this.onChanged,
    this.semanticKey,
  });

  final bool on;
  final ValueChanged<bool> onChanged;

  /// مفتاح للاختبارات، بدل ما ندوّر على الشكل.
  final Key? semanticKey;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: on,
      child: InkWell(
        key: semanticKey,
        onTap: () => onChanged(!on),
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          width: 42,
          height: 24,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: on ? SafiColors.gold : Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(999),
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            alignment: on ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
            child: Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: on ? const Color(0xFF14100A) : Colors.white.withValues(alpha: 0.55),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
