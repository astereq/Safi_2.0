import 'package:flutter/material.dart';

import '../services/download_options.dart';
import '../theme/app_theme.dart';

/// سؤال المستخدم قبل التنزيل لما الترجمة المطلوبة مش موجودة زي ما طلبها.
///
/// مش بنبدّل ترجمة تلقائية ولا بنكمّل من غير ترجمة من غير ما نقول: بنوقف
/// ونسأل، والزرار اللي بيقول «أكمّل» هو اللي بيمشي.
Future<bool> confirmSubtitleFallback(
  BuildContext context, {
  required SubtitleDecision decision,
  required String language,
}) async {
  final automatic = decision == SubtitleDecision.automatic;
  final answer = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: const Color(0xFF14110A),
      title: Text(
        automatic ? 'فيه ترجمة تلقائية بس' : 'مفيش ترجمة $language',
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
      ),
      content: Text(
        automatic
            ? 'مفيش ترجمة $language منشورة للفيديو ده. يوتيوب عنده ترجمة تلقائية، '
                'وممكن يكون فيها أخطاء. أنزّلها مع الفيديو؟'
            : 'الفيديو ده مفيهوش ترجمة $language. أكمّل تنزيل الفيديو من غير ترجمة؟',
        style: const TextStyle(fontSize: 12.5, height: 1.7),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('إلغاء'),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(
            'أكمّل',
            style: const TextStyle(color: SafiColors.gold, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    ),
  );
  return answer == true;
}
