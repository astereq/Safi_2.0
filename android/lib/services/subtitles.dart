import 'dart:convert';

/// ترجمة واحدة موجودة للفيديو، من نفس استخراج المحرك اللي جاب الجودات.
class SubtitleTrack {
  const SubtitleTrack({required this.code, required this.name, this.auto = false, this.url});

  final String code;
  final String name;
  final bool auto;
  final String? url;

  String get label => auto ? '$name · تلقائي' : name;

  factory SubtitleTrack.fromMap(Map<String, dynamic> map) => SubtitleTrack(
        code: (map['code'] ?? '').toString(),
        name: (map['name'] ?? map['code'] ?? '').toString(),
        auto: map['auto'] == true,
        url: (map['url'] as String?)?.isEmpty == true ? null : map['url'] as String?,
      );
}

/// سطر ترجمة واحد بوقته.
class Cue {
  const Cue({required this.start, required this.end, required this.text});

  final Duration start;
  final Duration end;
  final String text;
}

/// قراءة WebVTT اللي المحرك بيرجّعه. بسيطة عن قصد: بتفهم التوقيتات والنص
/// ووسوم التنسيق، ومابتتعاملش مع الأنماط والمواضع.
List<Cue> parseVtt(String raw) {
  final cues = <Cue>[];
  final lines = const LineSplitter().convert(raw.replaceAll('\r\n', '\n'));
  var index = 0;
  while (index < lines.length) {
    final line = lines[index].trim();
    if (line.contains('-->')) {
      final parts = line.split('-->');
      final start = _time(parts.first.trim());
      final end = _time(parts.last.trim().split(' ').first);
      final text = <String>[];
      index++;
      while (index < lines.length && lines[index].trim().isNotEmpty) {
        text.add(_clean(lines[index]));
        index++;
      }
      if (start != null && end != null && text.isNotEmpty) {
        cues.add(Cue(start: start, end: end, text: text.join('\n')));
      }
      continue;
    }
    index++;
  }
  return cues;
}

String _clean(String line) => line
    .replaceAll(RegExp(r'<[^>]*>'), '')
    .replaceAll(RegExp(r'\{[^}]*\}'), '')
    .trim();

Duration? _time(String raw) {
  final match = RegExp(r'^(?:(\d+):)?(\d{1,2}):(\d{2})[.,](\d{1,3})$').firstMatch(raw);
  if (match == null) return null;
  final hours = int.tryParse(match.group(1) ?? '0') ?? 0;
  final minutes = int.parse(match.group(2)!);
  final seconds = int.parse(match.group(3)!);
  final millis = int.parse(match.group(4)!.padRight(3, '0'));
  return Duration(hours: hours, minutes: minutes, seconds: seconds, milliseconds: millis);
}

/// النص اللي بيتعرض في اللحظة دي، أو null لو مفيش.
String? cueAt(List<Cue> cues, Duration position) {
  for (final cue in cues) {
    if (position >= cue.start && position <= cue.end) return cue.text;
  }
  return null;
}
