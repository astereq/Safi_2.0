import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../format_utils.dart';
import '../models/models.dart';
import 'subtitles.dart';

/// نداء InnerTube جاهز: المسار، والجسم، والهيدرز اللي بتخص العميل اللي بيبعته.
class InnerTubeCall {
  const InnerTubeCall({
    required this.path,
    required this.body,
    required this.client,
    this.headers = const <String, String>{},
  });

  final String path;
  final String body;

  /// اسم العميل: WEB أو ANDROID أو ANDROID_VR.
  final String client;
  final Map<String, String> headers;

  /// المسار ممكن يبقى جواه استعلام بنفسه (`player?key=...`)، فلازم `&` مش
  /// `?` تانية. قبل كده المفتاح كان بيتبلع جوّه `prettyPrint=false`، والطلب
  /// بيرجع مرفوض — وده اللي خلّى المسار السريع يرجّع صفر جودات.
  Uri get uri => Uri.parse(
        'https://www.youtube.com/youtubei/v1/$path${path.contains('?') ? '&' : '?'}prettyPrint=false',
      );
}

/// نداء خام لـInnerTube: بيرجّع الرد كنص، أو بيرمي استثناء.
typedef InnerTubeTransport = Future<String> Function(InnerTubeCall call);

class InnerTubeSearch {
  const InnerTubeSearch({required this.results, this.continuation});

  final List<SearchResult> results;
  final String? continuation;
}

class InnerTubePlayer {
  const InnerTubePlayer({
    required this.title,
    required this.channel,
    required this.durationSeconds,
    required this.thumbnailUrl,
    required this.subtitles,
    this.formats = const <FormatOption>[],
    this.client = '',
  });

  final String title;
  final String channel;
  final int durationSeconds;
  final String thumbnailUrl;
  final List<SubtitleTrack> subtitles;

  /// الجودات من نفس الرد: الارتفاع، والحجم الحقيقي بالبايت، والكوديك،
  /// والرابط المباشر. القايمة دي هي اللي بتخلي الشيت يفتح مليان على طول
  /// بدل ما يستنى المحرك.
  final List<FormatOption> formats;

  /// العميل اللي رد فعلًا (ANDROID أو ANDROID_VR): بيتسجل في التشخيص بس.
  final String client;
}

/// InnerTube: نفس نقاط النهاية اللي يوتيوب نفسه بيستخدمها، من غير مفتاح.
///
/// البحث بيرجّع القايمة على طول (بدون تشغيل بايثون)، والـplayer بيرجّع هوية
/// الفيديو وقايمة الترجمات من نفس الرد اللي يوتيوب بيستخدمه.
///
/// ملاحظات مقصودة في التصميم:
/// * البحث WEB عادي، لأن البحث مش محتاج توكن PO.
/// * الفحص (`/player`) بيبدأ بعميل ANDROID وبعده ANDROID_VR. WEB من غير
///   توكن PO بيرجّع LOGIN_REQUIRED في أغلب الأحيان، ولما بيرجّع ترجمات
///   بيبقى رابطها بـexp=xpe وبيرد فاضي.
/// * مفيش توكن PO هنا خالص: توليده محتاج JS من يوتيوب، وده مش شغل التطبيق.
/// * كل ده خارجي وغير رسمي: بيرجّع null عند أي فشل، واللي بينادي عليه بيرجع
///   للمحرك. مفيش استثناء بيطلع من هنا.
class InnerTube {
  InnerTube({
    InnerTubeTransport? transport,
    // رد الـplayer حجمه حوالي ٩٠ كيلوبايت. على نت بطيء (٥ ك.ب/ث) ده لوحده
    // ١٦ ثانية، فمهلة ٥ ثواني كانت بتفشل المسار السريع على أي شبكة ضعيفة
    // وترجّع المستخدم للمحرك البطيء.
    this.timeout = const Duration(seconds: 20),
    this.ttl = const Duration(minutes: 10),
  }) : _transportOverride = transport;

  final InnerTubeTransport? _transportOverride;

  InnerTubeTransport get _transport => _transportOverride ?? _httpTransport;
  final Duration timeout;
  final Duration ttl;

  final Map<String, (DateTime, Object)> _cache = <String, (DateTime, Object)>{};

  /// visitorData: يوتيوب بيربطه بالجلسة، وبيرفض /player من غيره أحيانًا.
  /// بناخده من أول رد بحث، ولو مفيش بحث قبله بنجيبه مرة واحدة من
  /// `/visitor_id`.
  String? _visitorData;
  Future<String?>? _visitorPending;

  /// عميل HTTP واحد للجلسة كلها: TLS handshake جديد مع كل نداء على 4G
  /// بيعمل تأخير بيلخبط فكرة «المسار السريع».
  HttpClient? _client;

  static const String _searchPath = 'search';
  static const String _playerPath = 'player';
  static const String _visitorPath = 'visitor_id';

  /// آخر محاولة فحص: كل عميل وحالته وعدد الجودات اللي رجّعها. بيتحط في
  /// تقرير التشخيص، عشان أي فشل في المسار السريع يبقى معروف السبب.
  String lastPlayerTrace = '';

  /// مفتاح عميل VR. العميل ده هو الوحيد اللي بيرجّع روابط مباشرة من غير
  /// تسجيل دخول، وبيتقبل بمفتاحه العام بس.
  static const String _vrKey = 'AIzaSyA8eiZmM1FaDVjRy-df2KTyQ_vz_yYM39w';

  String? get visitorData => _visitorData;

  void close() {
    _client?.close(force: true);
    _client = null;
  }

  HttpClient _http() => _client ??= HttpClient()
    ..connectionTimeout = const Duration(seconds: 10)
    ..idleTimeout = const Duration(seconds: 20);

  /// رقم العميل في هيدر X-YouTube-Client-Name.
  static const Map<String, String> _clientNumber = <String, String>{
    'WEB': '1',
    'ANDROID': '3',
    'ANDROID_VR': '28',
  };

  /// سياق العميل. كل عميل ليه نسخته وuser agent بتاعه؛ خلطهم بيرجّع
  /// LOGIN_REQUIRED.
  static Map<String, Object?> clientContext(String name, {String? visitorData}) {
    // عميل VR بيترفض لو اتبعتله لغة/بلد غير اللي بيعرفهم، فبياخد en/US.
    final base = name == 'ANDROID_VR'
        ? <String, Object?>{'hl': 'en', 'gl': 'US'}
        : <String, Object?>{'hl': 'ar', 'gl': 'EG'};
    final client = switch (name) {
      'ANDROID' => <String, Object?>{
          'clientName': 'ANDROID',
          'clientVersion': '19.44.38',
          'androidSdkVersion': 30,
          'osName': 'Android',
          'osVersion': '11',
          'userAgent': 'com.google.android.youtube/19.44.38 (Linux; U; Android 11) gzip',
        },
      'ANDROID_VR' => <String, Object?>{
          'clientName': 'ANDROID_VR',
          'clientVersion': '1.60.19',
          'androidSdkVersion': 32,
          'deviceMake': 'Oculus',
          'deviceModel': 'Quest 3',
          'osName': 'Android',
          'osVersion': '12',
          'userAgent': 'com.google.android.apps.youtube.vr.oculus/1.60.19 (Linux; U; Android 12; en_US)',
        },
      _ => <String, Object?>{
          'clientName': 'WEB',
          'clientVersion': '2.20241201.01.00',
          'userAgent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 '
              '(KHTML, like Gecko) Chrome/120 Mobile Safari/537.36',
        },
    };
    base.addAll(client);
    if (visitorData != null && visitorData.isNotEmpty) base['visitorData'] = visitorData;
    return base;
  }

  static Map<String, Object?> _context(String client, {String? visitorData}) =>
      <String, Object?>{'client': clientContext(client, visitorData: visitorData)};

  Future<String> _httpTransport(InnerTubeCall call) async {
    final client = _http();
    final request = await client.postUrl(call.uri);
    request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
    request.headers.set(HttpHeaders.acceptLanguageHeader, 'ar,en;q=0.8');
    final userAgent = clientContext(call.client)['userAgent'];
    request.headers.set(
      HttpHeaders.userAgentHeader,
      userAgent is String && userAgent.isNotEmpty
          ? userAgent
          : 'Mozilla/5.0 (Linux; Android 13) Chrome/120 Mobile Safari/537.36',
    );
    request.headers.set('X-YouTube-Client-Name', _clientNumber[call.client] ?? '1');
    final version = clientContext(call.client)['clientVersion'];
    if (version is String) request.headers.set('X-YouTube-Client-Version', version);
    final visitor = _visitorData;
    // عميل VR بيرفض visitorData بتاع الويب: الطلب بيترفض لو اتبعت.
    if (call.client != 'ANDROID_VR' && visitor != null && visitor.isNotEmpty) {
      request.headers.set('X-Goog-Visitor-Id', visitor);
    }
    for (final entry in call.headers.entries) {
      request.headers.set(entry.key, entry.value);
    }
    request.write(call.body);
    final response = await request.close();
    final text = await response.transform(utf8.decoder).join();
    if (response.statusCode != 200) {
      throw HttpException('status ${response.statusCode}');
    }
    return text;
  }

  Object? _cached(String key) {
    final hit = _cache[key];
    if (hit == null) return null;
    if (DateTime.now().difference(hit.$1) > ttl) {
      _cache.remove(key);
      return null;
    }
    return hit.$2;
  }

  void _remember(String key, Object value) {
    if (_cache.length > 40) _cache.clear();
    _cache[key] = (DateTime.now(), value);
  }

  /// visitorData مرة واحدة للجلسة.
  Future<String?> ensureVisitorData() async {
    final known = _visitorData;
    if (known != null && known.isNotEmpty) return known;
    final running = _visitorPending;
    if (running != null) return running;
    final future = _fetchVisitorData();
    _visitorPending = future;
    try {
      return await future;
    } finally {
      _visitorPending = null;
    }
  }

  Future<String?> _fetchVisitorData() async {
    try {
      final text = await _transport(InnerTubeCall(
        path: _visitorPath,
        client: 'WEB',
        body: jsonEncode(<String, Object?>{'context': _context('WEB')}),
      )).timeout(timeout);
      final root = _decode(text);
      final context = root?['responseContext'];
      if (context is Map) {
        final visitor = (context['visitorData'] ?? '').toString();
        if (visitor.isNotEmpty) {
          _visitorData = visitor;
          return visitor;
        }
      }
    } catch (_) {
      // الفشل هنا مش مشكلة: بنكمل من غير visitor.
    }
    return null;
  }

  Future<InnerTubeSearch?> search(String query, {String? continuation}) async {
    final key = 'search:$query:${continuation ?? ''}';
    final hit = _cached(key);
    if (hit is InnerTubeSearch) return hit;
    final body = jsonEncode(<String, Object?>{
      'context': _context('WEB', visitorData: _visitorData),
      'query': query,
      // فلتر «فيديو» بس: بيشيل القنوات وقوايم التشغيل من النتيجة.
      'params': 'EgIQAQ%3D%3D',
      if (continuation != null) 'continuation': continuation,
    });
    try {
      final text = await _transport(InnerTubeCall(
        path: _searchPath,
        client: 'WEB',
        body: body,
      )).timeout(timeout);
      final parsed = parseSearch(text);
      // visitorData بييجي مع أول رد بحث: بنحفظه للنداءات اللي بعده.
      final root = _decode(text);
      final context = root?['responseContext'];
      if (context is Map) {
        final visitor = (context['visitorData'] ?? '').toString();
        if (visitor.isNotEmpty) _visitorData = visitor;
      }
      if (parsed == null) return null;
      _remember(key, parsed);
      return parsed;
    } catch (_) {
      return null;
    }
  }

  /// الفحص: ANDROID_VR الأول، وبعده ANDROID.
  ///
  /// الترتيب ده مش تفصيلة: عميل ANDROID القديم بيرجّع هوية الفيديو من غير
  /// روابط مباشرة، والكود القديم كان بيكاش الرد ده ويرجع على طول، فالمسار
  /// السريع كله كان بيقف عند قايمة جودات فاضية. دلوقتي الرد من غير جودات
  /// بيتساب احتياطي، وبندوّر على واحد فيه روابط فعلية.
  Future<InnerTubePlayer?> player(String videoId) async {
    if (videoId.trim().isEmpty) return null;
    final key = 'player:$videoId';
    final hit = _cached(key);
    if (hit is InnerTubePlayer) return hit;
    InnerTubePlayer? partial;
    final trace = StringBuffer();
    for (final client in const <String>['ANDROID_VR', 'ANDROID']) {
      final isVr = client == 'ANDROID_VR';
      // عميل VR مابياخدش visitorData: بيتولد من الويب ومابيتقبلش هنا.
      final visitor = isVr ? null : await ensureVisitorData();
      final body = jsonEncode(<String, Object?>{
        'context': _context(client, visitorData: visitor),
        'videoId': videoId,
        'contentCheckOk': true,
        'racyCheckOk': true,
      });
      try {
        final text = await _transport(InnerTubeCall(
          path: isVr ? '$_playerPath?key=$_vrKey' : _playerPath,
          client: client,
          body: body,
        )).timeout(timeout);
        final parsed = parsePlayer(text, client: client);
        if (parsed == null) {
          trace.write(client + '=rejected ');
          continue;
        }
        final withClient = InnerTubePlayer(
          title: parsed.title,
          channel: parsed.channel,
          durationSeconds: parsed.durationSeconds,
          thumbnailUrl: parsed.thumbnailUrl,
          subtitles: parsed.subtitles,
          formats: parsed.formats,
          client: client,
        );
        trace.write(client + '=ok:' + withClient.formats.length.toString() + ' ');
        if (withClient.formats.isEmpty) {
          // هوية بس، من غير روابط: بنسيبها احتياطي ونكمّل على العميل اللي بعده.
          partial ??= withClient;
          continue;
        }
        _remember(key, withClient);
        return withClient;
      } catch (error) {
        // العميل ده ماردّش: بنجرب اللي بعده.
        final message = error.toString();
        trace.write(
          client + '=error:' + (message.length > 60 ? message.substring(0, 60) : message) + ' ',
        );
      }
    }
    lastPlayerTrace = trace.toString().trim();
    return partial;
  }

  /// الجودات من رد الـplayer نفسه. نفس قواعد المحرك: أعلى جودة لكل ارتفاع،
  /// والستريم اللي جواه صوت بيتفضل لو موجود (بيوفّر خطوة الدمج)، والصوت
  /// منفصل بحجمه الحقيقي، وMP3 بحجم تقديري من المدة.
  ///
  /// بيرجّع قايمة فاضية لو الرد مفيهوش روابط مباشرة، وساعتها الشيت بيفضل
  /// على الهيكل المتحرك لحد ما المحرك يرد.
  static List<FormatOption> _formats(Object? streamingData, int duration, String client) {
    if (streamingData is! Map) return const <FormatOption>[];
    final raw = <Map>[];
    for (final key in const <String>['formats', 'adaptiveFormats']) {
      final list = streamingData[key];
      if (list is! List) continue;
      for (final entry in list) {
        if (entry is Map) raw.add(entry);
      }
    }
    if (raw.isEmpty) return const <FormatOption>[];

    // الصوت المنفصل بيتحسب الأول، لأن كل جودة صورة محتاجة رابطه معاها.
    Map? bestAudio;
    for (final format in raw) {
      final mime = '${format['mimeType'] ?? ''}';
      if (!mime.startsWith('audio/')) continue;
      if ('${format['url'] ?? ''}'.trim().isEmpty) continue;
      // audio/mp4 الأول: الخيار متسمّي «M4A بدون تحويل»، ولازم يبقى فعلاً
      // mp4a مش أوبس. أي audio تاني بيتاخد بس لو مفيش mp4 خالص.
      final isMp4 = mime.startsWith('audio/mp4');
      final bestMp4 = bestAudio != null &&
          '${bestAudio['mimeType'] ?? ''}'.startsWith('audio/mp4');
      if (bestAudio == null ||
          (isMp4 && !bestMp4) ||
          (isMp4 == bestMp4 && _bitrate(format) > _bitrate(bestAudio))) {
        bestAudio = format;
      }
    }
    final audioUrl = bestAudio == null ? '' : '${bestAudio['url'] ?? ''}'.trim();
    final userAgent = clientContext(client)['userAgent'];
    final ua = userAgent is String ? userAgent : null;

    final best = <int, Map>{};
    for (final format in raw) {
      final url = '${format['url'] ?? ''}'.trim();
      if (url.isEmpty) continue;
      final height = int.tryParse('${format['height'] ?? ''}') ?? 0;
      if (height <= 0) continue;
      final codecs = _codecs('${format['mimeType'] ?? ''}');
      if (codecs.$1.isEmpty || codecs.$1 == 'none') continue;
      final current = best[height];
      if (current == null || _score(format) > _score(current)) best[height] = format;
    }
    if (best.isEmpty) return const <FormatOption>[];

    final out = <FormatOption>[];
    final heights = best.keys.toList()..sort((a, b) => b.compareTo(a));
    for (final height in heights.take(8)) {
      final format = best[height]!;
      final codecs = _codecs('${format['mimeType'] ?? ''}');
      final size = _sizeBytes(format);
      final parts = <String>['${height}p'];
      if (size != null) parts.add(formatBytes(size));
      final fps = int.tryParse('${format['fps'] ?? ''}') ?? 0;
      if (fps > 0) parts.add('$fps إطار/ث');
      if (codecs.$1.isNotEmpty && codecs.$1 != 'none') parts.add(codecs.$1);
      final withAudio = codecs.$2.isNotEmpty && codecs.$2 != 'none';
      out.add(FormatOption(
        id: '${format['itag'] ?? height}',
        label: '${height}p',
        sub: parts.join(' · '),
        kind: FormatKind.video,
        sizeBytes: size,
        height: height,
        formatId: '${format['itag'] ?? ''}',
        hasAudio: withAudio,
        playUrl: withAudio ? '${format['url']}' : null,
        // الرابط المباشر للصورة: ده اللي بيخلّي التنزيل مايحتاجش المحرك.
        streamUrl: '${format['url']}',
        // الجودة دي من غير صوت: بناخد رابط الصوت المنفصل معاها.
        audioUrl: withAudio || audioUrl.isEmpty ? null : audioUrl,
        userAgent: ua,
      ));
    }

    final audioSize = bestAudio == null ? null : _sizeBytes(bestAudio);
    out.add(FormatOption(
      id: 'm4a',
      label: 'M4A',
      sub: audioSize == null ? 'بدون تحويل' : 'بدون تحويل · ${formatBytes(audioSize)}',
      kind: FormatKind.audio,
      sizeBytes: audioSize,
      audioFormat: 'm4a',
      audioQuality: '0',
      streamUrl: audioUrl.isEmpty ? null : audioUrl,
      userAgent: ua,
    ));
    for (final mp3 in const <List<Object>>[
      <Object>['MP3 320', '320', 320000],
      <Object>['MP3 192', '192', 192000],
      <Object>['MP3 128', '128', 128000],
    ]) {
      final kbps = mp3[2] as int;
      final estimated = duration > 0 ? ((kbps / 8) * duration).round() : null;
      out.add(FormatOption(
        id: 'mp3-${mp3[1]}',
        label: mp3[0] as String,
        sub: estimated == null ? 'تحويل' : 'تقديري · ${formatBytes(estimated)}',
        kind: FormatKind.audio,
        sizeBytes: estimated,
        audioFormat: 'mp3',
        audioQuality: mp3[1] as String,
        streamUrl: audioUrl.isEmpty ? null : audioUrl,
        userAgent: ua,
      ));
    }
    return out;
  }

  /// (فيديو، صوت) من نص الـmimeType. "none" معناها مش موجود.
  static (String, String) _codecs(String mime) {
    final isAudio = mime.startsWith('audio/');
    final start = mime.indexOf('codecs="');
    final raw = start < 0 ? '' : mime.substring(start + 8).split('"').first;
    final list = raw.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (list.isEmpty) return isAudio ? ('none', '') : ('', 'none');
    if (isAudio) return ('none', list.first);
    return list.length >= 2 ? (list[0], list[1]) : (list[0], 'none');
  }

  static int? _sizeBytes(Map format) {
    final value = int.tryParse('${format['contentLength'] ?? ''}');
    return (value != null && value > 0) ? value : null;
  }

  static int _bitrate(Map format) => int.tryParse('${format['bitrate'] ?? ''}') ?? 0;

  /// الستريم اللي جواه صوت بيكسب داخل نفس الارتفاع: بيوفّر خطوة الدمج
  /// اللي هي أكتر حاجة بتفشل على الأجهزة الضعيفة.
  static double _score(Map format) {
    final codecs = _codecs('${format['mimeType'] ?? ''}');
    final withAudio = codecs.$2.isNotEmpty && codecs.$2 != 'none';
    return _bitrate(format) + (withAudio ? 1e9 : 0);
  }

  /// قراءة رد البحث.
  ///
  /// يوتيوب بيرجّع شكلين: `videoRenderer` القديم، و`lockupViewModel` الجديد
  /// اللي بقى هو الأساس. الاتنين بيتقروا، والشورتس والريلز بيتخطّوا (مش
  /// فيديو عادي، ومحتاجين معالجة تانية).
  static InnerTubeSearch? parseSearch(String raw) {
    final root = _decode(raw);
    if (root == null) return null;
    final results = <SearchResult>[];
    final seen = <String>{};

    void add(SearchResult result) {
      if (result.id.isEmpty || !seen.add(result.id)) return;
      results.add(result);
    }

    for (final item in _collect(root, 'videoRenderer')) {
      final id = (item['videoId'] ?? '').toString();
      if (id.isEmpty) continue;
      final title = _text(item['title']);
      add(SearchResult(
        id: id,
        title: title.isEmpty ? 'بدون عنوان' : title,
        url: 'https://www.youtube.com/watch?v=$id',
        thumbnailUrl: _thumbnail(item),
        durationSeconds: _durationSeconds(_text(item['lengthText'])),
        uploader: _text(item['ownerText']).ifEmpty(_text(item['longBylineText'])),
        viewCount: _viewCount(_text(item['viewCountText'])),
      ));
    }

    for (final item in _collect(root, 'lockupViewModel')) {
      final kind = (item['contentType'] ?? '').toString();
      if (kind.isNotEmpty && kind != 'LOCKUP_CONTENT_TYPE_VIDEO') continue;
      final id = (item['contentId'] ?? '').toString();
      if (id.isEmpty) continue;
      final meta = _first(item, 'lockupMetadataViewModel');
      final title = meta == null ? '' : _text(meta['title']);
      final parts = _metadataParts(meta);
      final uploader = parts.isEmpty ? '' : parts.first;
      var views = 0;
      var duration = 0;
      for (final part in parts.skip(1)) {
        if (views == 0) views = _viewCount(part);
        if (duration == 0) duration = _durationSeconds(part);
      }
      if (duration == 0) duration = _durationSeconds(_text(item['lengthText']));
      if (duration == 0) {
        // المدة في الشكل الجديد بتبقى شارة على الصورة.
        for (final badge in _collect(item, 'thumbnailBadgeViewModel')) {
          final seconds = _durationSeconds(_text(badge['text']));
          if (seconds > 0) {
            duration = seconds;
            break;
          }
        }
      }
      add(SearchResult(
        id: id,
        title: title.isEmpty ? 'بدون عنوان' : title,
        url: 'https://www.youtube.com/watch?v=$id',
        thumbnailUrl: _thumbnail(item),
        durationSeconds: duration,
        uploader: uploader,
        viewCount: views,
      ));
    }

    if (results.isEmpty) return null;
    final tokens = _collect(root, 'continuationCommand');
    final continuation = tokens.isEmpty ? null : (tokens.first['token'] ?? '').toString();
    return InnerTubeSearch(
      results: results,
      continuation: continuation == null || continuation.isEmpty ? null : continuation,
    );
  }

  /// قراءة رد الفيديو: الهوية والترجمات.
  static InnerTubePlayer? parsePlayer(String raw, {String client = 'ANDROID_VR'}) {
    final root = _decode(raw);
    if (root == null) return null;
    // فيديو مرفوض أو محتاج تسجيل دخول بيرجّع عنوان برضه، وكان بيتقبل
    // كأنه نجاح بقايمة جودات فاضية.
    final playability = root['playabilityStatus'];
    if (playability is Map && '${playability['status'] ?? ''}' != 'OK') return null;
    final details = root['videoDetails'];
    if (details is! Map) return null;
    if (details['isLive'] == true) return null;
    final title = (details['title'] ?? '').toString();
    if (title.isEmpty) return null;
    final tracks = <SubtitleTrack>[];
    final captions = root['captions'];
    if (captions is Map) {
      final renderer = captions['playerCaptionsTracklistRenderer'];
      if (renderer is Map) {
        final list = renderer['captionTracks'];
        if (list is List) {
          for (final entry in list) {
            if (entry is! Map) continue;
            final code = (entry['languageCode'] ?? '').toString();
            final url = (entry['baseUrl'] ?? '').toString();
            if (code.isEmpty || url.isEmpty) continue;
            final name = _text(entry['name']);
            tracks.add(SubtitleTrack(
              code: code,
              name: name.isEmpty ? code : name,
              auto: (entry['kind'] ?? '').toString() == 'asr',
              url: url,
              translatable: entry['isTranslatable'] == true,
            ));
          }
        }
      }
    }
    final duration = int.tryParse((details['lengthSeconds'] ?? '').toString()) ?? 0;
    return InnerTubePlayer(
      title: title,
      channel: (details['author'] ?? '').toString(),
      durationSeconds: duration,
      thumbnailUrl: _thumbnail(details),
      subtitles: usableSubtitleTracks(tracks),
      formats: _formats(root['streamingData'], duration, client),
    );
  }

  static String _thumbnail(Object? node) {
    for (final thumb in _collect(node, 'thumbnail')) {
      final list = thumb['thumbnails'];
      if (list is List && list.isNotEmpty) {
        final last = list.last;
        if (last is Map) return (last['url'] ?? '').toString();
      }
    }
    for (final image in _collect(node, 'image')) {
      final sources = image['sources'];
      if (sources is List && sources.isNotEmpty) {
        final last = sources.last;
        if (last is Map) return (last['url'] ?? '').toString();
      }
    }
    return '';
  }

  /// أول عنصر بالاسم [key] في الشجرة.
  static Map<String, Object?>? _first(Object? node, String key) {
    final found = _collect(node, key);
    return found.isEmpty ? null : found.first;
  }

  /// نصوص صفوف البيانات في lockupViewModel: القناة، المشاهدات، التاريخ.
  static List<String> _metadataParts(Object? node) {
    final out = <String>[];
    if (node is! Map) return out;
    final meta = node['metadata'];
    final content = meta is Map ? meta['contentMetadataViewModel'] : null;
    final rows = content is Map ? content['metadataRows'] : null;
    if (rows is List) {
      for (final row in rows) {
        if (row is! Map) continue;
        final parts = row['metadataParts'];
        if (parts is! List) continue;
        for (final part in parts) {
          if (part is! Map) continue;
          final text = _text(part['text']);
          if (text.isNotEmpty) out.add(text);
        }
      }
    }
    return out;
  }

  static Map<String, Object?>? _decode(String raw) {
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? Map<String, Object?>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  /// كل المفاتيح اللي اسمها [key] في أي مكان في الشجرة.
  static List<Map<String, Object?>> _collect(Object? node, String key, [List<Map<String, Object?>>? out]) {
    final found = out ?? <Map<String, Object?>>[];
    if (node is Map) {
      for (final entry in node.entries) {
        if (entry.key == key && entry.value is Map) {
          found.add(Map<String, Object?>.from(entry.value as Map));
        } else {
          _collect(entry.value, key, found);
        }
      }
    } else if (node is List) {
      for (final item in node) {
        _collect(item, key, found);
      }
    }
    return found;
  }

  /// نص من runs أو simpleText.
  static String _text(Object? node) {
    if (node == null) return '';
    if (node is String) return node;
    if (node is Map) {
      final simple = node['simpleText'];
      if (simple is String && simple.isNotEmpty) return simple;
      final runs = node['runs'];
      if (runs is List) {
        final buffer = StringBuffer();
        for (final run in runs) {
          if (run is Map) buffer.write((run['text'] ?? '').toString());
        }
        return buffer.toString();
      }
      final content = node['content'];
      if (content is String) return content;
    }
    return '';
  }

  /// «3:45» أو «1:02:05» → ثواني.
  static int _durationSeconds(String text) {
    if (text.isEmpty) return 0;
    final match = RegExp(r'(\d{1,2}:)?\d{1,2}:\d{2}').firstMatch(text);
    if (match == null) return 0;
    final parts = match.group(0)!.split(':');
    if (parts.length < 2 || parts.length > 3) return 0;
    var total = 0;
    for (final part in parts) {
      final value = int.tryParse(part.replaceAll(RegExp(r'[^0-9]'), ''));
      if (value == null) return 0;
      total = total * 60 + value;
    }
    return total;
  }

  /// «1,234,567 مشاهدة» → 1234567. الأرقام العربية بتتحوّل.
  static int _viewCount(String text) {
    if (text.isEmpty) return 0;
    final latin = text
        .replaceAll('٠', '0').replaceAll('١', '1').replaceAll('٢', '2')
        .replaceAll('٣', '3').replaceAll('٤', '4').replaceAll('٥', '5')
        .replaceAll('٦', '6').replaceAll('٧', '7').replaceAll('٨', '8')
        .replaceAll('٩', '9');
    final match = RegExp(r'[0-9][0-9,\.]*').firstMatch(latin);
    if (match == null) return 0;
    final digits = match.group(0)!.replaceAll(RegExp(r'[^0-9]'), '');
    final value = int.tryParse(digits) ?? 0;
    final lower = latin.toLowerCase();
    if (latin.contains('ألف') || lower.contains('k') || latin.contains('الف')) return value * 1000;
    if (latin.contains('مليون') || lower.contains('m') || latin.contains('مليون')) return value * 1000000;
    return value;
  }
}

extension _IfEmpty on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}
