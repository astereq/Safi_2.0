import 'dart:convert';

/// ترجمة واحدة موجودة للفيديو، من نفس استخراج المحرك اللي جاب الجودات.
class SubtitleTrack {
  const SubtitleTrack({required this.code, required this.name, this.auto = false, this.url});

  final String code;
  final String name;
  final bool auto;
  final String? url;

  String get label {
    final base = subtitleLanguageName(code, name);
    return auto ? '$base · تلقائي' : base;
  }

  factory SubtitleTrack.fromMap(Map<String, dynamic> map) => SubtitleTrack(
        code: (map['code'] ?? '').toString(),
        name: (map['name'] ?? map['code'] ?? '').toString(),
        auto: map['auto'] == true,
        url: (map['url'] as String?)?.isEmpty == true ? null : map['url'] as String?,
      );
}

/// اللغات اللي الفيديو عنده فعلًا:
/// * من غير لينك = مش متاحة أصلًا، فمش بتتعرض.
/// * نفس اللغة مرفوعة ومتلقائية = المرفوعة بس (مفيش لغة مرتين).
List<SubtitleTrack> usableSubtitleTracks(List<SubtitleTrack> all) {
  final out = <SubtitleTrack>[];
  final langs = <String>{};
  for (final track in all) {
    if ((track.url ?? '').isEmpty) continue;
    final base = track.code.toLowerCase().split(RegExp(r'[-_]')).first;
    if (track.auto && langs.contains(base)) continue;
    if (!langs.add(base)) continue;
    out.add(track);
  }
  return out;
}

/// أسماء اللغات اللي المحرك بيرجّعها إنجليزي («Arabic»، «German (Germany)»)،
/// والواجهة عربية، فبنكتب اسم اللغة بالعربي ونرجّع اسم المحرك لو اللغة مش
/// معروفة. المفتاح هو أول جزء من الكود: `ar`، `pt-BR`، `zh-Hans`.
const Map<String, String> _languageNames = <String, String>{
  'ar': 'العربية',
  'en': 'الإنجليزية',
  'de': 'الألمانية',
  'fr': 'الفرنسية',
  'es': 'الإسبانية',
  'pt': 'البرتغالية',
  'it': 'الإيطالية',
  'tr': 'التركية',
  'ru': 'الروسية',
  'uk': 'الأوكرانية',
  'nl': 'الهولندية',
  'pl': 'البولندية',
  'ro': 'الرومانية',
  'el': 'اليونانية',
  'cs': 'التشيكية',
  'hu': 'المجرية',
  'sv': 'السويدية',
  'da': 'الدنماركية',
  'fi': 'الفنلندية',
  'no': 'النرويجية',
  'he': 'العبرية',
  'fa': 'الفارسية',
  'ur': 'الأردية',
  'hi': 'الهندية',
  'bn': 'البنغالية',
  'ta': 'التاميلية',
  'ml': 'المالايالامية',
  'id': 'الإندونيسية',
  'ms': 'الماليزية',
  'vi': 'الفيتنامية',
  'th': 'التايلاندية',
  'ja': 'اليابانية',
  'ko': 'الكورية',
  'zh': 'الصينية',
  'sw': 'السواحيلية',
  'am': 'الأمهرية',
  'so': 'الصومالية',
  'ha': 'الهوسا',
};

String subtitleLanguageName(String code, String fallback) {
  final key = code.toLowerCase().split(RegExp(r'[-_]')).first;
  final known = _languageNames[key];
  if (known != null) return known;
  final cleaned = fallback.trim();
  return cleaned.isEmpty ? code : cleaned;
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

/// الترجمة اللي جاية من المحرك مش دايماً WebVTT: الصيغة اللي بتيجي مع
/// الفيديو ممكن تكون json3، وممكن كمان SRT بفواصل عشريّة بفاصلة. الدالة دي
/// بتقرأ الشكلين، وأي شكل تاني بترجّع قايمة فاضية بدل ما ترمي.
List<Cue> parseCues(String raw) {
  final text = raw.trimLeft();
  if (text.startsWith('{')) return parseJson3(text);
  return parseVtt(text);
}

/// صيغة json3 من يوتيوب: كل حدث ليه `tStartMs` و`dDurationMs` وكلام في
/// `segs[].utf8`، وبيكون فيها أحداث فاضية وأحداث بتبدأ من نفس اللحظة.
List<Cue> parseJson3(String raw) {
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } catch (_) {
    return const <Cue>[];
  }
  if (decoded is! Map) return const <Cue>[];
  final events = decoded['events'];
  if (events is! List) return const <Cue>[];
  final cues = <Cue>[];
  for (final event in events) {
    if (event is! Map) continue;
    final startMs = event['tStartMs'];
    if (startMs is! num) continue;
    final segs = event['segs'];
    final buffer = StringBuffer();
    if (segs is List) {
      for (final seg in segs) {
        if (seg is Map) buffer.write((seg['utf8'] ?? '').toString());
      }
    }
    final text = _clean(buffer.toString());
    if (text.isEmpty) continue;
    final durationMs = event['dDurationMs'] is num ? (event['dDurationMs'] as num).toInt() : 0;
    cues.add(Cue(
      start: Duration(milliseconds: startMs.toInt()),
      end: Duration(milliseconds: startMs.toInt() + durationMs),
      text: text,
    ));
  }
  return cues;
}

/// بتحوّل أي ترجمة اتقرت لملف WebVTT حقيقي، عشان اللي بيتحفظ جنب الفيديو
/// يكون vtt فعلًا مهما كانت صيغة اللي جاي من المحرك.
String cuesToVtt(List<Cue> cues) {
  final buffer = StringBuffer('WEBVTT\n\n');
  for (final cue in cues) {
    buffer
      ..write(_stamp(cue.start))
      ..write(' --> ')
      ..write(_stamp(cue.end))
      ..write('\n')
      ..write(cue.text)
      ..write('\n\n');
  }
  return buffer.toString();
}

String _stamp(Duration value) {
  String two(int n) => n.toString().padLeft(2, '0');
  String three(int n) => n.toString().padLeft(3, '0');
  return '${two(value.inHours)}:${two(value.inMinutes % 60)}:${two(value.inSeconds % 60)}'
      '.${three(value.inMilliseconds % 1000)}';
}

/// النص اللي بيتعرض في اللحظة دي، أو null لو مفيش.
String? cueAt(List<Cue> cues, Duration position) {
  for (final cue in cues) {
    if (position >= cue.start && position <= cue.end) return cue.text;
  }
  return null;
}

/// قراءة قايمة ترجمات جاية من المحرك، من أي شكل (رد الفحص أو حدث تحديث).
///
/// بترجّع null لو الحقل مش موجود أصلًا (مش نفس حاجة قايمة فاضية): الفرق
/// مهم، لأن «مفيش حقل» معناه إن الحدث مش بيتكلم عن الترجمات، و«قايمة
/// فاضية» معناه إن الفيديو مفيهوش ترجمة.
List<SubtitleTrack>? subtitleTracksFromPayload(Object? raw) {
  if (raw is! List) return null;
  final tracks = <SubtitleTrack>[];
  for (final entry in raw) {
    if (entry is! Map) continue;
    final track = SubtitleTrack.fromMap(Map<String, dynamic>.from(entry));
    if (track.code.isEmpty) continue;
    tracks.add(track);
  }
  return tracks;
}
