import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:media_kit/media_kit.dart' as mk;
import 'package:media_kit_video/media_kit_video.dart';
import 'package:share_plus/share_plus.dart';
import 'package:zuno/models/youtube_video.dart';
import 'package:zuno/services/stream_service.dart';
import 'package:zuno/services/zunotube_service.dart';
import 'package:zuno/ui/utils/brand.dart';

class ZunoTubePlayerScreen extends StatefulWidget {
  const ZunoTubePlayerScreen({super.key, required this.video});
  final YouTubeVideo video;

  @override
  State<ZunoTubePlayerScreen> createState() => _ZunoTubePlayerScreenState();
}

class _ZunoTubePlayerScreenState extends State<ZunoTubePlayerScreen> {
  final _service = Get.find<ZunoTubeService>();
  mk.Player? _player;
  VideoController? _videoController;
  final List<StreamSubscription> _subs = [];

  late YouTubeVideo _current;
  bool _loading = true;
  String? _error;
  bool _playing = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  double _speed = 1.0;
  List<YouTubeVideo> _related = [];

  @override
  void initState() {
    super.initState();
    _current = widget.video;
    _loadVideo(_current);
  }

  Future<void> _disposePlayer() async {
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    await _player?.dispose();
    _player = null;
    _videoController = null;
  }

  Future<void> _loadVideo(YouTubeVideo video) async {
    await _disposePlayer();
    if (!mounted) return;
    setState(() {
      _current = video;
      _loading = true;
      _error = null;
      _position = Duration.zero;
      _duration = Duration.zero;
    });

    _service.recordWatch(video);
    _service.getRelatedVideos(video.id).then((list) {
      if (mounted && _current.id == video.id) {
        setState(() => _related = list);
      }
    });

    try {
      mk.MediaKit.ensureInitialized();
      final player = mk.Player();
      _player = player;
      _videoController = VideoController(player);

      _subs.add(player.stream.playing.listen((v) {
        if (mounted) setState(() => _playing = v);
      }));
      _subs.add(player.stream.position.listen((v) {
        if (mounted) setState(() => _position = v);
      }));
      _subs.add(player.stream.duration.listen((v) {
        if (mounted) setState(() => _duration = v);
      }));
      _subs.add(player.stream.error.listen((err) {
        if (mounted && err.isNotEmpty) {
          setState(() {
            _error = 'Video error: $err';
            _loading = false;
          });
        }
      }));

      final stream = await StreamProvider.fetchVideoUrl(video.id);
      if (!mounted || _current.id != video.id) return;
      if (stream == null || stream.url.isEmpty) {
        setState(() {
          _error = 'Video stream unavailable.';
          _loading = false;
        });
        return;
      }

      await player.open(
        mk.Media(stream.url, httpHeaders: stream.headers),
        play: stream.audioUrl == null,
      );
      if (stream.audioUrl != null) {
        await player.setAudioTrack(mk.AudioTrack.uri(stream.audioUrl!));
        await player.play();
      }
      if (mounted) setState(() => _loading = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Playback failed: $e';
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _player?.dispose();
    super.dispose();
  }

  String _fmt(Duration d) {
    final abs = d.isNegative ? Duration.zero : d;
    final h = abs.inHours;
    final m = (abs.inMinutes % 60).toString().padLeft(2, '0');
    final s = (abs.inSeconds % 60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  void _cycleSpeed() {
    const speeds = [0.75, 1.0, 1.25, 1.5, 2.0];
    final next = speeds[(speeds.indexOf(_speed) + 1) % speeds.length];
    setState(() => _speed = next);
    _player?.setRate(next);
  }

  @override
  Widget build(BuildContext context) {
    final maxMs = _duration.inMilliseconds > 0
        ? _duration.inMilliseconds.toDouble()
        : 1.0;
    final posMs = _position.inMilliseconds.toDouble().clamp(0.0, maxMs);

    return Scaffold(
      backgroundColor: const Color(0xFF0D0D10),
      body: SafeArea(
        child: Column(
          children: [
            // 16:9 Video Player Surface
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Container(
                color: Colors.black,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (_videoController != null)
                      Video(controller: _videoController!),
                    if (_loading)
                      const CircularProgressIndicator(color: kAccent),
                    if (_error != null)
                      Container(
                        padding: const EdgeInsets.all(16),
                        color: Colors.black87,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error!,
                                style: const TextStyle(color: Colors.white)),
                            const SizedBox(height: 8),
                            ElevatedButton(
                              onPressed: () => _loadVideo(_current),
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),
                    Positioned(
                      top: 6,
                      left: 6,
                      child: IconButton(
                        icon: const Icon(Icons.keyboard_arrow_down_rounded,
                            color: Colors.white, size: 30),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Compact Scrub & Controls Bar
            Container(
              color: const Color(0xFF141418),
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: Column(
                children: [
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 2.5,
                      thumbShape:
                          const RoundSliderThumbShape(enabledThumbRadius: 6),
                    ),
                    child: Slider(
                      min: 0,
                      max: maxMs,
                      value: posMs,
                      activeColor: const Color(0xFFFF0033),
                      inactiveColor: Colors.white12,
                      onChanged: (v) =>
                          _player?.seek(Duration(milliseconds: v.round())),
                    ),
                  ),
                  Row(
                    children: [
                      Text(
                        '${_fmt(_position)} / ${_fmt(_duration)}',
                        style: const TextStyle(
                            fontSize: 11.5, color: Colors.white60),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.replay_10_rounded,
                            color: Colors.white, size: 22),
                        onPressed: () => _player
                            ?.seek(_position - const Duration(seconds: 10)),
                      ),
                      IconButton(
                        icon: Icon(
                          _playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 28,
                        ),
                        onPressed: () => _player?.playOrPause(),
                      ),
                      IconButton(
                        icon: const Icon(Icons.forward_10_rounded,
                            color: Colors.white, size: 22),
                        onPressed: () => _player
                            ?.seek(_position + const Duration(seconds: 10)),
                      ),
                      TextButton(
                        onPressed: _cycleSpeed,
                        child: Text(
                          '${_speed}x',
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Title, Actions & Up Next list
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
                children: [
                  Text(
                    _current.title,
                    style: const TextStyle(
                      fontSize: 17.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    [
                      _current.channelName,
                      if (_current.viewCountText != null)
                        _current.viewCountText!,
                      if (_current.publishedAt != null) _current.publishedAt!,
                    ].join(' · '),
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Colors.white.withValues(alpha: 0.6),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Obx(() {
                        final saved = _service.isSaved(_current.id);
                        return ActionChip(
                          avatar: Icon(
                            saved
                                ? Icons.bookmark_rounded
                                : Icons.bookmark_border_rounded,
                            size: 18,
                          ),
                          label: Text(saved ? 'Saved' : 'Save'),
                          onPressed: () => _service.toggleSave(_current),
                        );
                      }),
                      const SizedBox(width: 10),
                      ActionChip(
                        avatar: const Icon(Icons.share_outlined, size: 18),
                        label: const Text('Share'),
                        onPressed: () => Share.share(
                            'https://www.youtube.com/watch?v=${_current.id}'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  if (_related.isNotEmpty) ...[
                    const Text(
                      'Up Next',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (final v in _related)
                      InkWell(
                        onTap: () => _loadVideo(v),
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Stack(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: CachedNetworkImage(
                                      imageUrl: v.thumbnailUrl,
                                      width: 140,
                                      height: 78,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                  if (v.durationText != null)
                                    Positioned(
                                      bottom: 4,
                                      right: 4,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 5, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.black87,
                                          borderRadius:
                                              BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          v.durationText!,
                                          style:
                                              const TextStyle(fontSize: 10),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      v.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      v.channelName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color:
                                            Colors.white.withValues(alpha: 0.6),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
