import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart' as ja;
import 'package:media_kit/media_kit.dart' as mk;
import 'package:media_kit_video/media_kit_video.dart';
import 'package:zuno/models/podcast.dart';
import 'package:zuno/services/stream_service.dart';
import 'package:zuno/ui/utils/brand.dart';

class PodcastPlayerScreen extends StatefulWidget {
  const PodcastPlayerScreen({super.key, required this.episode});
  final PodcastEpisode episode;

  @override
  State<PodcastPlayerScreen> createState() => _PodcastPlayerScreenState();
}

class _PodcastPlayerScreenState extends State<PodcastPlayerScreen> {
  mk.Player? _videoPlayer;
  VideoController? _videoController;
  ja.AudioPlayer? _audioPlayer;

  bool _loading = true;
  String? _error;
  bool _playing = false;
  bool _liked = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  double _speed = 1.0;

  final List<StreamSubscription> _subs = [];

  @override
  void initState() {
    super.initState();
    _initPlayer();
  }

  Future<void> _disposePlayers() async {
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    await _videoPlayer?.dispose();
    _videoPlayer = null;
    _videoController = null;
    await _audioPlayer?.dispose();
    _audioPlayer = null;
  }

  Future<void> _initPlayer() async {
    await _disposePlayers();
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      if (widget.episode.isVideo) {
        await _initVideoPlayer();
      } else {
        await _initAudioPlayer();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Playback failed: $e';
        _loading = false;
      });
    }
  }

  Future<void> _initAudioPlayer() async {
    final url = widget.episode.audioUrl;
    if (url == null || url.isEmpty) {
      setState(() {
        _error = 'Audio stream unavailable for this episode.';
        _loading = false;
      });
      return;
    }

    final audio = ja.AudioPlayer();
    _audioPlayer = audio;

    _subs.add(audio.playingStream.listen((v) {
      if (mounted) setState(() => _playing = v);
    }));
    _subs.add(audio.positionStream.listen((v) {
      if (mounted) setState(() => _position = v);
    }));
    _subs.add(audio.durationStream.listen((v) {
      if (mounted && v != null) setState(() => _duration = v);
    }));
    _subs.add(audio.playerStateStream.listen((state) {
      if (mounted && state.processingState == ja.ProcessingState.ready) {
        setState(() => _loading = false);
      }
    }));

    await audio.setAudioSource(
      ja.AudioSource.uri(
        Uri.parse(url),
        headers: const {'User-Agent': 'ZunoPodcasts/2.0'},
      ),
    );
    if (!mounted) return;
    setState(() => _loading = false);
    await audio.play();
  }

  Future<void> _initVideoPlayer() async {
    mk.MediaKit.ensureInitialized();
    final player = mk.Player();
    _videoPlayer = player;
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

    final stream = await StreamProvider.fetchVideoUrl(widget.episode.videoId!);
    if (!mounted) return;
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
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _videoPlayer?.dispose();
    _audioPlayer?.dispose();
    super.dispose();
  }

  String _fmt(Duration d) {
    final abs = d.isNegative ? Duration.zero : d;
    final h = abs.inHours;
    final m = (abs.inMinutes % 60).toString().padLeft(2, '0');
    final s = (abs.inSeconds % 60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  Future<void> _seekTo(Duration target) async {
    final clamped = target < Duration.zero
        ? Duration.zero
        : (_duration > Duration.zero && target > _duration
            ? _duration
            : target);
    if (_audioPlayer != null) {
      await _audioPlayer!.seek(clamped);
    } else {
      await _videoPlayer?.seek(clamped);
    }
  }

  Future<void> _togglePlayPause() async {
    if (_audioPlayer != null) {
      if (_playing) {
        await _audioPlayer!.pause();
      } else {
        await _audioPlayer!.play();
      }
    } else {
      await _videoPlayer?.playOrPause();
    }
  }

  Future<void> _setSpeed(double speed) async {
    setState(() => _speed = speed);
    await _audioPlayer?.setSpeed(speed);
    await _videoPlayer?.setRate(speed);
  }

  void _openSpeedSheet() {
    const presets = [0.8, 1.0, 1.2, 1.5, 2.0];
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF16161B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${_speed}x',
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: presets.map((s) {
                final active = (_speed - s).abs() < 0.05;
                return InkWell(
                  borderRadius: BorderRadius.circular(100),
                  onTap: () {
                    _setSpeed(s);
                    Navigator.pop(context);
                  },
                  child: CircleAvatar(
                    radius: 24,
                    backgroundColor: active
                        ? kAccent
                        : Colors.white.withValues(alpha: 0.08),
                    child: Text(
                      '${s}x',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: active ? Colors.black : Colors.white,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  void _openNotesSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF16161B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.55,
        maxChildSize: 0.85,
        builder: (_, ctrl) => ListView(
          controller: ctrl,
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Episode Notes',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              widget.episode.description?.isNotEmpty == true
                  ? widget.episode.description!
                  : 'No description available for this episode.',
              style: TextStyle(
                fontSize: 14.5,
                height: 1.6,
                color: Colors.white.withValues(alpha: 0.78),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ep = widget.episode;
    final maxMs = _duration.inMilliseconds > 0
        ? _duration.inMilliseconds.toDouble()
        : 1.0;
    final posMs = _position.inMilliseconds.toDouble().clamp(0.0, maxMs);
    final remaining = _duration - _position;

    return Scaffold(
      backgroundColor: const Color(0xFF0D0D10),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30),
          onPressed: () => Navigator.of(context).pop(),
        ),
        centerTitle: true,
        title: Text(
          ep.showTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
        ),
        actions: [
          IconButton(
            tooltip: 'Episode notes',
            icon: const Icon(Icons.notes_rounded),
            onPressed: _openNotesSheet,
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 18),
          child: Column(
            children: [
              const Spacer(),
              // Google Podcasts large centered artwork / video
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: ep.isVideo && _videoController != null
                    ? AspectRatio(
                        aspectRatio: 16 / 9,
                        child: Container(
                          color: Colors.black,
                          child: Video(controller: _videoController!),
                        ),
                      )
                    : (ep.artworkUrl != null
                        ? CachedNetworkImage(
                            imageUrl: ep.artworkUrl!,
                            width: 280,
                            height: 280,
                            fit: BoxFit.cover,
                          )
                        : Container(
                            width: 280,
                            height: 280,
                            color: Colors.white10,
                            child: const Icon(Icons.podcasts_rounded,
                                size: 72, color: kAccent),
                          )),
              ),
              const Spacer(),

              // Centered Episode Title & Show Name
              Text(
                ep.title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                ep.showTitle,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.white.withValues(alpha: 0.65),
                ),
              ),
              const SizedBox(height: 20),

              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: CircularProgressIndicator(color: kAccent),
                )
              else if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Column(
                    children: [
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.redAccent),
                      ),
                      const SizedBox(height: 10),
                      ElevatedButton(
                          onPressed: _initPlayer, child: const Text('Retry')),
                    ],
                  ),
                )
              else ...[
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3,
                    thumbShape:
                        const RoundSliderThumbShape(enabledThumbRadius: 6),
                  ),
                  child: Slider(
                    min: 0,
                    max: maxMs,
                    value: posMs,
                    activeColor: kAccent,
                    inactiveColor: Colors.white12,
                    onChanged: (v) =>
                        _seekTo(Duration(milliseconds: v.round())),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(_fmt(_position),
                          style: const TextStyle(
                              fontSize: 12, color: Colors.white60)),
                      Text(
                          _duration > Duration.zero
                              ? '-${_fmt(remaining)}'
                              : '--:--',
                          style: const TextStyle(
                              fontSize: 12, color: Colors.white60)),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Google Podcasts 5-item Primary Controls Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.playlist_play_rounded,
                          color: Colors.white70, size: 26),
                      onPressed: _openNotesSheet,
                    ),
                    IconButton(
                      iconSize: 32,
                      icon: const Icon(Icons.replay_10_rounded,
                          color: Colors.white),
                      onPressed: () =>
                          _seekTo(_position - const Duration(seconds: 10)),
                    ),
                    GestureDetector(
                      onTap: _togglePlayPause,
                      child: CircleAvatar(
                        radius: 31,
                        backgroundColor: kAccent,
                        child: Icon(
                          _playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: Colors.black,
                          size: 36,
                        ),
                      ),
                    ),
                    IconButton(
                      iconSize: 32,
                      icon: const Icon(Icons.forward_30_rounded,
                          color: Colors.white),
                      onPressed: () =>
                          _seekTo(_position + const Duration(seconds: 30)),
                    ),
                    IconButton(
                      icon: Icon(
                        _liked
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        color: _liked ? Colors.redAccent : Colors.white70,
                        size: 24,
                      ),
                      onPressed: () => setState(() => _liked = !_liked),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Google Podcasts Secondary Utility Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    TextButton(
                      onPressed: _openSpeedSheet,
                      child: Text(
                        '${_speed}x',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.notes_rounded,
                          color: Colors.white70, size: 22),
                      onPressed: _openNotesSheet,
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: Text(
                        ep.isVideo ? 'VIDEO' : 'AUDIO',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.white70,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
