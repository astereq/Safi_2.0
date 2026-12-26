import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// صف المواقع: كل واحد بيفتح تطبيقه (أو المتصفح)، وآخر واحد بيفتح الإعدادات.
///
/// الشكل الجديد: شرائح زجاجية بنقطة لون الموقع بدل دواير كبيرة.
class SiteRow extends StatelessWidget {
  const SiteRow({super.key, required this.onOpen, required this.onMore});

  final ValueChanged<String> onOpen;
  final VoidCallback onMore;

  static const _sites = <({String name, Color color, String glyph, String url})>[
    (name: 'YouTube', color: Color(0xFFFF2D2D), glyph: '\u25B6', url: 'https://www.youtube.com'),
    (name: 'Facebook', color: Color(0xFF1877F2), glyph: 'f', url: 'https://www.facebook.com'),
    (name: 'TikTok', color: Color(0xFF16181A), glyph: '\u266A', url: 'https://www.tiktok.com'),
    (name: 'Instagram', color: Color(0xFFE1306C), glyph: '\u25CE', url: 'https://www.instagram.com'),
    (name: 'X', color: Color(0xFF16181A), glyph: 'X', url: 'https://x.com'),
    (name: 'Vimeo', color: Color(0xFF1AB7EA), glyph: 'V', url: 'https://vimeo.com'),
    (name: 'SoundCloud', color: Color(0xFFFF5500), glyph: '\u2601', url: 'https://soundcloud.com'),
    (name: 'Twitch', color: Color(0xFF9146FF), glyph: '\u25B7', url: 'https://www.twitch.tv'),
    (name: 'المزيد', color: SafiColors.gold, glyph: '\u2022\u2022\u2022', url: ''),
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        itemCount: _sites.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final site = _sites[index];
          final isMore = index == _sites.length - 1;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => isMore ? onMore() : onOpen(site.url),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isMore ? SafiColors.gold.withValues(alpha: 0.12) : Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(SafiRadius.chip),
                border: Border.all(
                  color: isMore ? SafiColors.gold.withValues(alpha: 0.42) : SafiColors.edge,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: isMore ? SafiColors.gold : site.color,
                      shape: BoxShape.circle,
                      border: isMore ? null : Border.all(color: const Color(0x33FFFFFF)),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    site.name,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: isMore ? SafiColors.gold : SafiColors.text,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
