import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../services/subtitles.dart';
import '../theme/app_theme.dart';

/// مشاهدة قبل التنزيل: بيشغّل الستريم المباشر اللي جواه صوت، وبيرسم الترجمة
/// اللي المستخدم اختارها فوق الفيديو.
///
/// الترجمة بتيجي من نفس استخراج الجودات (مفيش أي نداء تاني للمحرك)، فلو
/// الفيديو مالوش ترجمة بنقولها بصراحة بدل ما نعرض قايمة فاضية.
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({
    super.key,
    required this.title,
    required this.url,
    this.quality,
    this.subtitles = const <SubtitleTrack>[],
    this.isLocal = false,
  });

  final String title;
  final String url;
  final String? quality;
  final List<SubtitleTrack> subtitles;

  /// الملف محلي على الجهاز (نسخة مشاهدة اتحضّرت) بدل ستريم على النت.
  final bool isLocal;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  VideoPlayerController? _controller;
  String? _error;
  bool _ready = false;
  Timer? _ticker;
  SubtitleTrack? _track;
  List<Cue> _cues = const <Cue>[];
  String? _cueText;
  String? _trackError;
  bool _loadingTrack = false;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
      DeviceOrientation.portraitUp,
    ]);
    _open();
  }

  Future<void> _open() async {
    final controller = widget.isLocal
        ? VideoPlayerController.file(File(widget.url))
        : VideoPlayerController.networkUrl(Uri.parse(widget.url));
    _controller = controller;
    try {
      await controller.initialize();
      if (!mounted) return;
      setState(() => _ready = true);
      await controller.play();
      _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (!mounted) return;
        final text = cueAt(_cues, controller.value.position);
        if (text != _cueText) setState(() => _cueText = text);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _ready = false;
        _error = 'مش عارف أشغّل الفيديو ده مباشر. نزّله وشوفه من المكتبة.';
      });
    }
  }

  Future<void> _pickTrack(SubtitleTrack? track) async {
    setState(() {
      _track = track;
      _cues = const <Cue>[];
      _cueText = null;
      _trackError = null;
    });
    if (track == null) return;
    final url = track.url;
    if (url == null || url.isEmpty) {
      setState(() => _trackError = 'الترجمة دي مش موجودة كملف.');
      return;
    }
    setState(() => _loadingTrack = true);
    try {
      final client = HttpClient();
      final request = await client.getUrl(Uri.parse(url));
      final response = await request.close();
      final text = await response.transform(utf8.decoder).join();
      client.close();
      if (!mounted) return;
      setState(() {
        _cues = parseCues(text);
        _loadingTrack = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingTrack = false;
        _trackError = 'مش عارف أحمّل الترجمة دي. الفيديو بيكمل عادي.';
      });
    }
  }

  void _openTracks() {
    final tracks = widget.subtitles;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF141615),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 16, 18, 8),
              child: Align(
                alignment: Alignment.centerRight,
                child: Text('الترجمة', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              ),
            ),
            ListTile(
              title: const Text('بدون ترجمة', style: TextStyle(fontSize: 13)),
              trailing: _track == null
                  ? const Icon(Icons.check, size: 18, color: SafiColors.gold)
                  : null,
              onTap: () {
                Navigator.of(sheetContext).pop();
                _pickTrack(null);
              },
            ),
            for (final track in tracks)
              ListTile(
                title: Text(track.label, style: const TextStyle(fontSize: 13)),
                trailing: _track?.code == track.code
                    ? const Icon(Icons.check, size: 18, color: SafiColors.gold)
                    : null,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _pickTrack(track);
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _controller?.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      backgroundColor: Colors.black,
      body: PlayerView(
        title: widget.title,
        quality: widget.quality,
        ready: _ready && controller != null,
        error: _error,
        position: controller?.value.position ?? Duration.zero,
        duration: controller?.value.duration ?? Duration.zero,
        playing: controller?.value.isPlaying ?? false,
        cueText: _cueText,
        trackError: _trackError,
        loadingTrack: _loadingTrack,
        trackLabel: _track?.label,
        hasTracks: widget.subtitles.isNotEmpty,
        onPlayPause: () {
          if (controller == null) return;
          setState(() {
            controller.value.isPlaying ? controller.pause() : controller.play();
          });
        },
        onSeek: (value) {
          if (controller == null) return;
          controller.seekTo(value);
        },
        onPickTracks: _openTracks,
        onClose: () => Navigator.of(context).pop(),
        video: _ready && controller != null
            ? AspectRatio(aspectRatio: controller.value.aspectRatio, child: VideoPlayer(controller))
            : null,
      ),
    );
  }
}

/// الشكل نفسه، من غير أي اعتماد على مشغّل حقيقي، عشان يتعرض ويتصور ويتختبر.
class PlayerView extends StatelessWidget {
  const PlayerView({
    super.key,
    required this.title,
    required this.ready,
    required this.position,
    required this.duration,
    required this.playing,
    required this.onPlayPause,
    required this.onSeek,
    required this.onPickTracks,
    required this.onClose,
    this.quality,
    this.error,
    this.cueText,
    this.trackError,
    this.loadingTrack = false,
    this.trackLabel,
    this.hasTracks = false,
    this.video,
  });

  final String title;
  final String? quality;
  final bool ready;
  final String? error;
  final Duration position;
  final Duration duration;
  final bool playing;
  final String? cueText;
  final String? trackError;
  final bool loadingTrack;
  final String? trackLabel;
  final bool hasTracks;
  final VoidCallback onPlayPause;
  final ValueChanged<Duration> onSeek;
  final VoidCallback onPickTracks;
  final VoidCallback onClose;
  final Widget? video;

  @override
  Widget build(BuildContext context) {
    final total = duration.inMilliseconds == 0 ? 1.0 : duration.inMilliseconds.toDouble();
    final progress = (position.inMilliseconds / total).clamp(0.0, 1.0);
    return SafeArea(
      child: Stack(
        children: [
          Center(
            child: video ??
                (error != null
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(error!, textAlign: TextAlign.center, style: SafiText.label),
                            const SizedBox(height: 12),
                            TextButton(onPressed: onClose, child: const Text('رجوع')),
                          ],
                        ),
                      )
                    : const CircularProgressIndicator(color: SafiColors.gold)),
          ),
          if (cueText != null)
            Positioned(
              left: 20,
              right: 20,
              bottom: ready ? 96 : 40,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    cueText!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 15,
                      height: 1.5,
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: 12,
            right: 12,
            top: 8,
            child: Row(
              children: [
                IconButton(
                  onPressed: onClose,
                  icon: const Icon(Icons.close, color: Colors.white),
                ),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SafiText.label,
                  ),
                ),
                if (quality != null) Text(quality!, style: SafiText.meta),
              ],
            ),
          ),
          if (ready)
            Positioned(
              left: 12,
              right: 12,
              bottom: 10,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                      overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                      activeTrackColor: SafiColors.gold,
                      inactiveTrackColor: Colors.white24,
                      thumbColor: SafiColors.gold,
                    ),
                    child: Slider(value: progress, onChanged: (value) {
                      onSeek(Duration(milliseconds: (value * total).round()));
                    }),
                  ),
                  Row(
                    children: [
                      IconButton(
                        onPressed: onPlayPause,
                        icon: Icon(
                          playing ? Icons.pause : Icons.play_arrow_rounded,
                          color: Colors.white,
                        ),
                      ),
                      if (hasTracks)
                        TextButton.icon(
                          onPressed: onPickTracks,
                          icon: const Icon(Icons.subtitles_outlined, size: 18, color: SafiColors.gold),
                          label: Text(
                            trackLabel ?? 'ترجمة',
                            style: SafiText.meta.copyWith(color: SafiColors.gold),
                          ),
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Text('الفيديو ده مفيهوش ترجمة.', style: SafiText.meta),
                        ),
                      const Spacer(),
                      if (loadingTrack)
                        Text('بيحمّل الترجمة…', style: SafiText.meta)
                      else if (trackError != null)
                        Flexible(child: Text(trackError!, style: SafiText.meta)),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
