import 'package:flutter/services.dart';
import 'package:zuno/ui/widgets/bottom_nav_bar.dart';
import 'podcast_glass.dart';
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
      backgroundColor: kGrouped,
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
                color: kInk,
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
                    backgroundColor:
                        active ? kAccent : kInk.withValues(alpha: 0.08),
                    child: Text(
                      '${s}x',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: active ? kInk : kInk.withValues(alpha: .7),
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
      backgroundColor: kGrouped,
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
                color: kInk,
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
                color: kInk.withValues(alpha: 0.78),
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
    return DecoratedBox(
        decoration: podcastBackground,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            systemOverlayStyle: SystemUiOverlayStyle.dark
                .copyWith(statusBarColor: Colors.transparent),
            backgroundColor: Colors.transparent,
            scrolledUnderElevation: 0,
            elevation: 0,
            leadingWidth: 62,
            leading: Padding(
                padding: const EdgeInsets.only(left: 18),
                child: Center(
                    child: PodcastGlassButton(Icons.keyboard_arrow_down_rounded,
                        'Close player', () => Navigator.of(context).pop()))),
            centerTitle: true,
            title: Text(ep.showTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: kInk, fontSize: 15, fontWeight: FontWeight.w600)),
            actions: [
              Padding(
                  padding: const EdgeInsets.only(right: 18),
                  child: PodcastGlassButton(
                      Icons.notes_rounded, 'Episode notes', _openNotesSheet))
            ],
          ),
          body: SafeArea(
            child: LayoutBuilder(builder: (context, box) {
              final artSize = (box.maxHeight * .43).clamp(144.0, 320.0);
              return SingleChildScrollView(
                  child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: box.maxHeight),
                      child: Center(
                          child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 580),
                              child: Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(18, 16, 18, 20),
                                  child:
                                      _content(ep, artSize, box.maxWidth))))));
            }),
          ),
        ));
  }

  Widget _controls(double width) => FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(
          width: (width - 36).clamp(280.0, 544.0),
          child: DockGlass(
              child: Material(
                  type: MaterialType.transparency,
                  child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.playlist_play_rounded,
                                color: Colors.black87, size: 26),
                            onPressed: _openNotesSheet,
                          ),
                          IconButton(
                            iconSize: 32,
                            icon: const Icon(Icons.replay_10_rounded,
                                color: kInk),
                            onPressed: () => _seekTo(
                                _position - const Duration(seconds: 10)),
                          ),
                          IconButton.filled(
                            tooltip: _playing ? "Pause" : "Play",
                            onPressed: _togglePlayPause,
                            style:
                                IconButton.styleFrom(backgroundColor: kAccent),
                            icon: Icon(
                              _playing
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: kInk,
                              size: 36,
                            ),
                          ),
                          IconButton(
                            iconSize: 32,
                            icon: const Icon(Icons.forward_30_rounded,
                                color: kInk),
                            onPressed: () => _seekTo(
                                _position + const Duration(seconds: 30)),
                          ),
                          IconButton(
                            icon: Icon(
                              _liked
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              color: _liked ? kAccentDeep : Colors.black87,
                              size: 24,
                            ),
                            onPressed: () => setState(() => _liked = !_liked),
                          ),
                        ],
                      ))))));
  Widget _content(PodcastEpisode ep, double artSize, double width) {
    final maxMs = _duration.inMilliseconds > 0
        ? _duration.inMilliseconds.toDouble()
        : 1.0;
    final posMs = _position.inMilliseconds.toDouble().clamp(0.0, maxMs);
    final remaining = _duration - _position;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: ep.isVideo && _videoController != null
              ? AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Container(
                    color: Colors.white,
                    child: Video(controller: _videoController!),
                  ),
                )
              : (ep.artworkUrl != null
                  ? CachedNetworkImage(
                      imageUrl: ep.artworkUrl!,
                      width: artSize,
                      height: artSize,
                      fit: BoxFit.cover,
                    )
                  : Container(
                      width: artSize,
                      height: artSize,
                      color: Colors.black12,
                      child: const Icon(Icons.podcasts_rounded,
                          size: 72, color: kAccent),
                    )),
        ),
        const SizedBox(height: 28),

        // Centered Episode Title & Show Name
        Text(
          ep.title,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: kInk,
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
            color: kInk.withValues(alpha: 0.65),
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
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
            ),
            child: Slider(
              min: 0,
              max: maxMs,
              value: posMs,
              activeColor: kAccent,
              inactiveColor: Colors.black12,
              onChanged: (v) => _seekTo(Duration(milliseconds: v.round())),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(_fmt(_position),
                    style:
                        const TextStyle(fontSize: 12, color: Colors.black54)),
                Text(
                    _duration > Duration.zero ? '-${_fmt(remaining)}' : '--:--',
                    style:
                        const TextStyle(fontSize: 12, color: Colors.black54)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _controls(width),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              TextButton(
                onPressed: _openSpeedSheet,
                child: Text(
                  '${_speed}x',
                  style: const TextStyle(
                    color: Colors.black87,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.notes_rounded,
                    color: Colors.black87, size: 22),
                onPressed: _openNotesSheet,
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: kInk.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Text(
                  ep.isVideo ? 'VIDEO' : 'AUDIO',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.black87,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
