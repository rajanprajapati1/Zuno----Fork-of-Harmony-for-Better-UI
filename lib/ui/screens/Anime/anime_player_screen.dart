import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:media_kit/media_kit.dart' as mk;
import 'package:media_kit_video/media_kit_video.dart';
import 'package:zuno/models/anime_models.dart';
import 'package:zuno/services/anime_service.dart';
import 'package:zuno/ui/screens/Anime/anime_home_controller.dart';
import 'package:zuno/ui/utils/brand.dart';
import 'package:zuno/ui/widgets/bottom_nav_bar.dart';
import 'package:zuno/ui/widgets/movie_theme.dart';

class AnimePlayerScreen extends StatefulWidget {
  final AnimeItem anime;
  final List<AnimeEpisode> episodes;
  final int initialEpisodeIndex;
  final bool initialIsDub;
  final String? localFilePath;

  const AnimePlayerScreen({
    super.key,
    required this.anime,
    required this.episodes,
    this.initialEpisodeIndex = 0,
    this.initialIsDub = false,
    this.localFilePath,
  });

  @override
  State<AnimePlayerScreen> createState() => _AnimePlayerScreenState();
}

class _AnimePlayerScreenState extends State<AnimePlayerScreen> {
  late final AnimeService _animeService = Get.isRegistered<AnimeService>()
      ? Get.find<AnimeService>()
      : Get.put(AnimeService());
  late final AnimeHomeController _controller =
      Get.isRegistered<AnimeHomeController>()
          ? Get.find<AnimeHomeController>()
          : Get.put(AnimeHomeController());

  mk.Player? _player;
  VideoController? _videoController;
  final List<StreamSubscription<dynamic>> _subs = [];
  final _videoKey = GlobalKey<VideoState>();

  late int _episodeIndex;
  late bool _isDub;
  String? _localPath;

  int _requestId = 0;
  bool _loading = true;
  String? _error;
  bool _playing = false;
  bool _buffering = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  double _speed = 1.0;

  List<AnimeStreamSource> _sources = const [];
  int _activeSourceIndex = 0;
  String _selectedSubtitleLabel = 'Off';
  bool _switchingSourceOnError = false;
  DateTime _lastHistorySave = DateTime.fromMillisecondsSinceEpoch(0);

  AnimeEpisode get _currentEpisode {
    if (widget.episodes.isEmpty) {
      return AnimeEpisode(
        id: '${widget.anime.id}_ep_1',
        number: 1,
        title: 'Episode 1',
      );
    }
    return widget
        .episodes[_episodeIndex.clamp(0, widget.episodes.length - 1)];
  }

  AnimeStreamSource? get _activeSource =>
      (_activeSourceIndex >= 0 && _activeSourceIndex < _sources.length)
          ? _sources[_activeSourceIndex]
          : null;

  @override
  void initState() {
    super.initState();
    _episodeIndex = widget.episodes.isEmpty
        ? 0
        : widget.initialEpisodeIndex.clamp(0, widget.episodes.length - 1);
    _isDub = widget.initialIsDub;
    _localPath = widget.localFilePath;
    _loadEpisode();
  }

  @override
  void dispose() {
    _saveWatchProgress(force: true);
    unawaited(_disposePlayer());
    super.dispose();
  }

  Future<void> _disposePlayer() async {
    final previous = _player;
    _player = null;
    _videoController = null;
    final pending = _subs.map((s) => s.cancel()).toList();
    _subs.clear();
    await Future.wait(pending);
    await previous?.dispose();
  }

  Future<void> _loadEpisode({Duration? resumeAt}) async {
    final request = ++_requestId;
    final cleanup = _disposePlayer();

    setState(() {
      _loading = true;
      _error = null;
      _playing = false;
      _buffering = false;
      _position = Duration.zero;
      _duration = Duration.zero;
      _speed = 1.0;
      _sources = const [];
      _activeSourceIndex = 0;
      _selectedSubtitleLabel = 'Off';
      _switchingSourceOnError = false;
    });

    await cleanup;
    if (!mounted || _requestId != request) return;

    _saveWatchProgress(force: true);

    try {
      mk.MediaKit.ensureInitialized();
      final player = mk.Player();
      _player = player;
      setState(() => _videoController = VideoController(player));

      _subs.add(player.stream.playing.listen((v) {
        if (mounted && _player == player) setState(() => _playing = v);
      }));
      _subs.add(player.stream.buffering.listen((v) {
        if (mounted && _player == player) setState(() => _buffering = v);
      }));
      _subs.add(player.stream.duration.listen((v) {
        if (mounted && _player == player) setState(() => _duration = v);
      }));
      _subs.add(player.stream.position.listen((v) {
        if (mounted && _player == player) {
          setState(() => _position = v);
          _saveWatchProgress();
        }
      }));
      _subs.add(player.stream.error.listen((err) {
        if (!mounted || _player != player || err.isEmpty) return;
        _handlePlaybackError(err, request);
      }));

      // Play local downloaded file if available and requested.
      if (_localPath != null && File(_localPath!).existsSync()) {
        await player.open(mk.Media(_localPath!), play: true);
        if (!mounted || _player != player) return;
        if (resumeAt != null && resumeAt > Duration.zero) {
          await player.seek(resumeAt);
        }
        setState(() => _loading = false);
        return;
      }

      List<AnimeStreamSource> resolved = const [];
      try {
        resolved = await _animeService.resolveStreamSources(
          animeTitle: widget.anime.title,
          episodeNumber: _currentEpisode.number,
          dub: _isDub,
          alternativeTitles: widget.anime.titleVariants,
        );
      } catch (_) {
        final fallback = await _animeService.resolvePlayableStream(
          animeTitle: widget.anime.title,
          episodeNumber: _currentEpisode.number,
          dub: _isDub,
          alternativeTitles: widget.anime.titleVariants,
          verifyReachability: false,
        );
        if (fallback != null) resolved = [fallback];
      }

      if (!mounted || _player != player || _requestId != request) return;

      if (resolved.isEmpty) {
        setState(() {
          _error =
              'No playable streams found for ${_currentEpisode.title} (${_isDub ? 'Dub' : 'Sub'}).';
          _loading = false;
        });
        return;
      }

      _sources = resolved;
      await _openSourceAtIndex(0, request, seekTo: resumeAt);
    } catch (e) {
      if (!mounted || _requestId != request) return;
      setState(() {
        _error = 'Playback failed: $e';
        _loading = false;
      });
    }
  }

  Future<void> _openSourceAtIndex(
    int index,
    int request, {
    Duration? seekTo,
  }) async {
    final player = _player;
    if (player == null || index < 0 || index >= _sources.length) {
      if (mounted && _requestId == request) {
        setState(() {
          _error = 'All available stream servers failed.';
          _loading = false;
        });
      }
      return;
    }

    final source = _sources[index];
    setState(() {
      _activeSourceIndex = index;
      _loading = true;
      _error = null;
      _switchingSourceOnError = false;
    });

    try {
      await player.open(
        mk.Media(source.url, httpHeaders: source.headers),
        play: true,
      );
      if (!mounted || _player != player || _requestId != request) return;

      if (seekTo != null && seekTo > Duration.zero) {
        await player.seek(seekTo);
      }

      // Auto-select English external subtitle when available.
      if (source.subtitles.isNotEmpty) {
        final eng = source.subtitles.firstWhereOrNull(
          (s) =>
              s.language.toLowerCase().contains('eng') ||
              s.label.toLowerCase().contains('eng'),
        );
        final sub = eng ?? source.subtitles.first;
        await player.setSubtitleTrack(
          mk.SubtitleTrack.uri(sub.url, title: sub.label, language: sub.language),
        );
        if (mounted && _player == player) {
          _selectedSubtitleLabel = sub.label;
        }
      } else {
        _selectedSubtitleLabel = 'Off';
      }

      if (mounted && _player == player) {
        setState(() => _loading = false);
      }
    } catch (e) {
      if (!mounted || _player != player || _requestId != request) return;
      if (index + 1 < _sources.length) {
        await _openSourceAtIndex(index + 1, request, seekTo: seekTo);
      } else {
        setState(() {
          _error = 'Stream failed (${source.serverName}): $e';
          _loading = false;
        });
      }
    }
  }

  void _handlePlaybackError(String err, int request) {
    if (_switchingSourceOnError || _requestId != request) return;
    if (_localPath != null) {
      setState(() {
        _error = 'Video error: $err';
        _loading = false;
      });
      return;
    }

    final nextIndex = _activeSourceIndex + 1;
    if (nextIndex < _sources.length) {
      _switchingSourceOnError = true;
      final resumeAt = _position;
      unawaited(_openSourceAtIndex(nextIndex, request, seekTo: resumeAt));
    } else {
      setState(() {
        _error = 'All servers failed: $err';
        _loading = false;
      });
    }
  }

  void _saveWatchProgress({bool force = false}) {
    final now = DateTime.now();
    if (!force && now.difference(_lastHistorySave).inSeconds < 10) return;
    _lastHistorySave = now;
    unawaited(
      _controller.recordWatchHistory(
        anime: widget.anime,
        episodeNumber: _currentEpisode.number,
        episodeTitle: _currentEpisode.title,
        isDub: _isDub,
        positionSeconds: _position.inSeconds,
        durationSeconds: _duration.inSeconds,
      ),
    );
  }

  void _skip(int seconds) {
    final player = _player;
    if (player == null) return;
    final target = _position + Duration(seconds: seconds);
    final maxMs = _duration.inMilliseconds;
    final clamped =
        maxMs > 0 ? target.inMilliseconds.clamp(0, maxMs) : target.inMilliseconds;
    player.seek(Duration(milliseconds: clamped < 0 ? 0 : clamped));
  }

  void _cycleSpeed() {
    const speeds = [0.75, 1.0, 1.25, 1.5, 2.0];
    final next = speeds[(speeds.indexOf(_speed) + 1) % speeds.length];
    setState(() => _speed = next);
    _player?.setRate(next);
  }

  void _playEpisodeAt(int index) {
    if (index < 0 || index >= widget.episodes.length) return;
    setState(() {
      _episodeIndex = index;
      _localPath = null;
    });
    _loadEpisode();
  }

  void _toggleSubDub() {
    final resumeAt = _position;
    setState(() {
      _isDub = !_isDub;
      _localPath = null;
    });
    _loadEpisode(resumeAt: resumeAt);
  }

  String _fmt(Duration d) {
    final abs = d.isNegative ? Duration.zero : d;
    final h = abs.inHours;
    final m = (abs.inMinutes % 60).toString().padLeft(2, '0');
    final s = (abs.inSeconds % 60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  bool get _canSkipIntro {
    final src = _activeSource;
    if (src == null || src.introStart == null || src.introEnd == null) {
      return false;
    }
    final sec = _position.inSeconds;
    return sec >= src.introStart! && sec < src.introEnd!;
  }

  void _skipIntro() {
    final end = _activeSource?.introEnd;
    if (end == null) return;
    _player?.seek(Duration(seconds: end));
  }

  void _showServerSheet() {
    if (_sources.isEmpty) return;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: movieSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Select Server / Quality', style: movieSectionTitle(size: 18)),
              const SizedBox(height: 12),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _sources.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (_, i) {
                    final src = _sources[i];
                    final selected = i == _activeSourceIndex;
                    return ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: selected
                              ? movieAccent
                              : movieOutline,
                        ),
                      ),
                      tileColor:
                          selected ? movieAccent.withValues(alpha: 0.12) : moviePanel,
                      leading: Icon(
                        selected
                            ? Icons.check_circle_rounded
                            : Icons.dns_outlined,
                        color: selected ? movieAccent : movieMuted,
                      ),
                      title: Text(
                        '${src.serverName} · ${src.quality}',
                        style: const TextStyle(
                          color: movieInk,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        src.isM3u8 ? 'HLS Stream' : 'Direct Stream',
                        style: const TextStyle(color: movieMuted, fontSize: 12),
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        if (i != _activeSourceIndex) {
                          _openSourceAtIndex(i, _requestId, seekTo: _position);
                        }
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showSubtitleSheet() {
    final player = _player;
    if (player == null) return;
    final externalSubs = _activeSource?.subtitles ?? const <AnimeSubtitle>[];
    final embeddedTracks = player.state.tracks.subtitle
        .where((t) => t.id != 'auto' && t.id != 'no')
        .toList();

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: movieSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Subtitles', style: movieSectionTitle(size: 18)),
              const SizedBox(height: 12),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    _subtitleTile(
                      label: 'Off',
                      selected: _selectedSubtitleLabel == 'Off',
                      onTap: () async {
                        Navigator.pop(ctx);
                        await player.setSubtitleTrack(mk.SubtitleTrack.no());
                        if (mounted) {
                          setState(() => _selectedSubtitleLabel = 'Off');
                        }
                      },
                    ),
                    for (final sub in externalSubs)
                      _subtitleTile(
                        label: sub.label,
                        subtitle: sub.language.toUpperCase(),
                        selected: _selectedSubtitleLabel == sub.label,
                        onTap: () async {
                          Navigator.pop(ctx);
                          await player.setSubtitleTrack(
                            mk.SubtitleTrack.uri(
                              sub.url,
                              title: sub.label,
                              language: sub.language,
                            ),
                          );
                          if (mounted) {
                            setState(() => _selectedSubtitleLabel = sub.label);
                          }
                        },
                      ),
                    for (final track in embeddedTracks)
                      _subtitleTile(
                        label: track.title ?? track.language ?? track.id,
                        subtitle: track.language?.toUpperCase(),
                        selected: _selectedSubtitleLabel ==
                            (track.title ?? track.language ?? track.id),
                        onTap: () async {
                          Navigator.pop(ctx);
                          await player.setSubtitleTrack(track);
                          if (mounted) {
                            setState(() => _selectedSubtitleLabel =
                                track.title ?? track.language ?? track.id);
                          }
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _subtitleTile({
    required String label,
    String? subtitle,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: selected ? movieAccent : movieOutline),
        ),
        tileColor: selected ? movieAccent.withValues(alpha: 0.12) : moviePanel,
        leading: Icon(
          selected ? Icons.subtitles_rounded : Icons.subtitles_outlined,
          color: selected ? movieAccent : movieMuted,
        ),
        title: Text(
          label,
          style: const TextStyle(color: movieInk, fontWeight: FontWeight.w600),
        ),
        subtitle: subtitle != null
            ? Text(subtitle, style: const TextStyle(color: movieMuted, fontSize: 12))
            : null,
        onTap: onTap,
      ),
    );
  }

  Widget _buildVideoSurface() {
    final artwork = widget.anime.bannerImage?.isNotEmpty == true
        ? widget.anime.bannerImage!
        : widget.anime.coverImage;
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_videoController != null)
            Video(
              key: _videoKey,
              controller: _videoController!,
            ),
          if (_loading) ...[
            if (artwork.isNotEmpty)
              CachedNetworkImage(
                imageUrl: artwork,
                fit: BoxFit.cover,
                errorWidget: (_, __, ___) => const SizedBox.shrink(),
              ),
            ColoredBox(
              color: Colors.black54,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(color: movieAccent),
                    const SizedBox(height: 12),
                    Text(
                      _activeSource != null
                          ? 'Connecting to ${_activeSource!.serverName}...'
                          : 'Resolving stream...',
                      style: const TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ),
          ] else if (_buffering)
            const Center(
              child: CircularProgressIndicator(color: movieAccent),
            ),
          if (_error != null)
            ColoredBox(
              color: Colors.black87,
              child: Center(
                child: SingleChildScrollView(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline_rounded,
                          color: Colors.redAccent, size: 38),
                      const SizedBox(height: 10),
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white),
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 10,
                        children: [
                          FilledButton.icon(
                            onPressed: () => _loadEpisode(resumeAt: _position),
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Retry'),
                            style: FilledButton.styleFrom(
                              backgroundColor: movieAccent,
                              foregroundColor: kInk,
                            ),
                          ),
                          if (_sources.length > 1)
                            OutlinedButton.icon(
                              onPressed: _showServerSheet,
                              icon: const Icon(Icons.dns_rounded),
                              label: const Text('Switch Server'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: const BorderSide(color: Colors.white38),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Positioned(
            top: 10,
            left: 12,
            right: 12,
            child: Row(
              children: [
                DockGlass(
                  dark: true,
                  child: Material(
                    type: MaterialType.transparency,
                    child: IconButton(
                      tooltip: 'Close player',
                      icon: const Icon(Icons.keyboard_arrow_down_rounded,
                          color: Colors.white, size: 28),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                ),
                const Spacer(),
                if (_localPath != null)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: movieOutline),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.offline_pin_rounded,
                            color: movieAccent, size: 15),
                        SizedBox(width: 5),
                        Text('Offline',
                            style:
                                TextStyle(color: Colors.white, fontSize: 12)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (_canSkipIntro && !_loading && _error == null)
            Positioned(
              right: 16,
              bottom: 16,
              child: FilledButton.icon(
                onPressed: _skipIntro,
                icon: const Icon(Icons.fast_forward_rounded, size: 18),
                label: const Text('Skip Intro'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.92),
                  foregroundColor: kInk,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildControlsBar() {
    final player = _player;
    final canSeek = _duration > Duration.zero;
    final maxMs = _duration.inMilliseconds.toDouble();

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        color: movieSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: movieOutline),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (canSeek)
            Row(
              children: [
                Text(_fmt(_position),
                    style: const TextStyle(color: movieMuted, fontSize: 12)),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      thumbShape:
                          const RoundSliderThumbShape(enabledThumbRadius: 6),
                    ),
                    child: Slider(
                      activeColor: movieAccent,
                      inactiveColor: Colors.white24,
                      value: _position.inMilliseconds
                          .toDouble()
                          .clamp(0, maxMs > 0 ? maxMs : 1),
                      max: maxMs > 0 ? maxMs : 1,
                      onChanged: (v) =>
                          player?.seek(Duration(milliseconds: v.round())),
                    ),
                  ),
                ),
                Text(_fmt(_duration),
                    style: const TextStyle(color: movieMuted, fontSize: 12)),
              ],
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              IconButton(
                tooltip: 'Previous Episode',
                color: _episodeIndex > 0 ? movieInk : movieMuted,
                onPressed: _episodeIndex > 0
                    ? () => _playEpisodeAt(_episodeIndex - 1)
                    : null,
                icon: const Icon(Icons.skip_previous_rounded),
              ),
              IconButton(
                tooltip: 'Back 10 seconds',
                color: movieInk,
                onPressed: canSeek ? () => _skip(-10) : null,
                icon: const Icon(Icons.replay_10_rounded),
              ),
              IconButton.filled(
                tooltip: _playing ? 'Pause' : 'Play',
                style: IconButton.styleFrom(
                  backgroundColor: movieAccent,
                  foregroundColor: kInk,
                ),
                onPressed: player?.playOrPause,
                icon: Icon(
                  _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  size: 30,
                ),
              ),
              IconButton(
                tooltip: 'Forward 10 seconds',
                color: movieInk,
                onPressed: canSeek ? () => _skip(10) : null,
                icon: const Icon(Icons.forward_10_rounded),
              ),
              IconButton(
                tooltip: 'Next Episode',
                color: _episodeIndex + 1 < widget.episodes.length
                    ? movieInk
                    : movieMuted,
                onPressed: _episodeIndex + 1 < widget.episodes.length
                    ? () => _playEpisodeAt(_episodeIndex + 1)
                    : null,
                icon: const Icon(Icons.skip_next_rounded),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _chipAction(
                  icon: Icons.speed_rounded,
                  label: '${_speed}×',
                  onTap: _cycleSpeed,
                ),
                const SizedBox(width: 8),
                _chipAction(
                  icon: _isDub ? Icons.record_voice_over : Icons.translate,
                  label: _isDub ? 'DUB' : 'SUB',
                  onTap: _toggleSubDub,
                ),
                if (_sources.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  _chipAction(
                    icon: Icons.dns_outlined,
                    label: _activeSource != null
                        ? '${_activeSource!.serverName} (${_activeSource!.quality})'
                        : 'Server',
                    onTap: _showServerSheet,
                  ),
                ],
                const SizedBox(width: 8),
                _chipAction(
                  icon: Icons.subtitles_outlined,
                  label: 'CC: $_selectedSubtitleLabel',
                  onTap: _showSubtitleSheet,
                ),
                const SizedBox(width: 8),
                _chipAction(
                  icon: Icons.fullscreen_rounded,
                  label: 'Fullscreen',
                  onTap: () => _videoKey.currentState?.enterFullscreen(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _chipAction({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(100),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: moviePanel,
          borderRadius: BorderRadius.circular(100),
          border: Border.all(color: movieOutline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: movieAccent),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                color: movieInk,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailsAndEpisodes() {
    return ListView(
      padding: const EdgeInsets.only(bottom: 28),
      children: [
        if (_player != null && _error == null) _buildControlsBar(),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.anime.title,
                style: movieSectionTitle(size: 20),
              ),
              const SizedBox(height: 4),
              Text(
                'EP ${_currentEpisode.number} · ${_currentEpisode.title} · ${_isDub ? 'Dub' : 'Sub'}',
                style: const TextStyle(color: movieAccent, fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
        if (widget.episodes.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
            child: Text(
              'Episodes (${widget.episodes.length})',
              style: movieSectionTitle(size: 16),
            ),
          ),
          for (var i = 0; i < widget.episodes.length; i++)
            _buildEpisodeRow(i, widget.episodes[i]),
        ],
      ],
    );
  }

  Widget _buildEpisodeRow(int index, AnimeEpisode ep) {
    final active = index == _episodeIndex;
    return InkWell(
      onTap: () => _playEpisodeAt(index),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: active ? movieAccent.withValues(alpha: 0.14) : movieSurface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: active ? movieAccent : movieOutline,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: active ? movieAccent : moviePanel,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '${ep.number}',
                style: TextStyle(
                  color: active ? kInk : movieInk,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ep.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: active ? movieAccent : movieInk,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                  if (ep.isFiller)
                    Container(
                      margin: const EdgeInsets.only(top: 4),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'FILLER',
                        style: TextStyle(
                          color: Colors.amber,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Icon(
              active ? Icons.equalizer_rounded : Icons.play_arrow_rounded,
              color: active ? movieAccent : movieMuted,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: movieBackground,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              if (box.maxWidth >= 700 && box.maxWidth > box.maxHeight) {
                return Row(
                  children: [
                    Expanded(flex: 3, child: _buildVideoSurface()),
                    Expanded(flex: 2, child: _buildDetailsAndEpisodes()),
                  ],
                );
              }
              final videoHeight =
                  (box.maxWidth * 9 / 16).clamp(180.0, box.maxHeight * 0.45);
              return Column(
                children: [
                  SizedBox(
                    height: videoHeight,
                    width: double.infinity,
                    child: _buildVideoSurface(),
                  ),
                  Expanded(child: _buildDetailsAndEpisodes()),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
