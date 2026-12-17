import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:zuno/ui/widgets/bottom_nav_bar.dart';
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

  int _request = 0;
  late YouTubeVideo _current;
  bool _loading = true;
  String? _error;
  bool _playing = false;
  final _videoKey = GlobalKey<VideoState>();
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
    final previous = _player;
    _player = null;
    _videoController = null;
    final pending = _subs.map((s) => s.cancel()).toList();
    _subs.clear();
    await Future.wait(pending);
    await previous?.dispose();
  }

  Future<void> _loadVideo(YouTubeVideo video) async {
    final request = ++_request;
    final cleanup = _disposePlayer();
    setState(() {
      _current = video;
      _loading = true;
      _error = null;
      _playing = false;
      _speed = 1;
      _related = [];
      _duration = Duration.zero;
    });

    await cleanup;
    if (!mounted || _request != request) return;
    _service.recordWatch(video);
    _service.getRelatedVideos(video.id).then((list) {
      if (mounted && _request == request) {
        setState(() => _related = list);
      }
    });

    try {
      mk.MediaKit.ensureInitialized();
      final player = mk.Player();
      _player = player;
      setState(() => _videoController = VideoController(player));

      _subs.add(player.stream.playing.listen((v) {
        if (mounted) setState(() => _playing = v);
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
      if (!mounted || _player != player) return;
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
      if (!mounted || _player != player) return;
      if (stream.audioUrl != null) {
        await player.setAudioTrack(mk.AudioTrack.uri(stream.audioUrl!));
        if (!mounted || _player != player) return;
        await player.play();
      }
      if (mounted && _player == player) setState(() => _loading = false);
    } catch (e) {
      if (!mounted || _request != request) return;
      setState(() {
        _error = 'Playback failed: $e';
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    unawaited(_disposePlayer());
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

  Widget _surface() => ColoredBox(
        color: Colors.black,
        child: Stack(fit: StackFit.expand, children: [
          if (_videoController != null)
            Video(key: _videoKey, controller: _videoController!),
          if (_loading) ...[
            CachedNetworkImage(
                imageUrl: _current.thumbnailUrl,
                fit: BoxFit.cover,
                errorWidget: (_, __, ___) => const SizedBox.shrink()),
            const ColoredBox(
                color: Colors.black54,
                child:
                    Center(child: CircularProgressIndicator(color: kAccent))),
          ],
          if (_error != null)
            ColoredBox(
                color: Colors.black87,
                child: Center(
                    child: SingleChildScrollView(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 52, vertical: 8),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white)),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                        onPressed: () => _loadVideo(_current),
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Retry'),
                        style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: kInk)),
                  ]),
                ))),
          Positioned(
              top: 8,
              left: 12,
              child: DockGlass(
                  dark: true,
                  child: Material(
                      type: MaterialType.transparency,
                      child: IconButton(
                        tooltip: 'Close player',
                        icon: const Icon(Icons.keyboard_arrow_down_rounded,
                            color: Colors.white, size: 28),
                        onPressed: () => Navigator.of(context).maybePop(),
                      )))),
        ]),
      );

  void _skip(int seconds) {
    final player = _player;
    if (player == null) return;
    final position = player.state.position + Duration(seconds: seconds);
    player.seek(Duration(
        milliseconds:
            position.inMilliseconds.clamp(0, _duration.inMilliseconds)));
  }

  Widget _dock() {
    final player = _player!;
    final canSeek = _duration > Duration.zero;
    return DockGlass(
        child: Material(
            type: MaterialType.transparency,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 2, 10, 8),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (canSeek)
                  StreamBuilder<Duration>(
                    key: ObjectKey(player),
                    stream: player.stream.position,
                    initialData: player.state.position,
                    builder: (context, snapshot) {
                      final position = snapshot.data ?? Duration.zero;
                      final end = _duration.inMilliseconds.toDouble();
                      return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Row(children: [
                            Text(_fmt(position),
                                style:
                                    const TextStyle(color: kInk, fontSize: 12)),
                            Expanded(
                                child: SliderTheme(
                                    data: SliderTheme.of(context).copyWith(
                                      trackHeight: 3,
                                      thumbShape: const RoundSliderThumbShape(
                                          enabledThumbRadius: 5),
                                    ),
                                    child: Slider(
                                      activeColor: kInk,
                                      inactiveColor: Colors.black12,
                                      value: position.inMilliseconds
                                          .toDouble()
                                          .clamp(0, end),
                                      max: end,
                                      semanticFormatterCallback: (v) => _fmt(
                                          Duration(milliseconds: v.round())),
                                      onChanged: (value) => player.seek(
                                          Duration(
                                              milliseconds: value.round())),
                                    ))),
                            Text(_fmt(_duration),
                                style:
                                    const TextStyle(color: kInk, fontSize: 12)),
                          ]));
                    },
                  ),
                Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      Expanded(
                          child: TextButton(
                              onPressed: _cycleSpeed,
                              style: TextButton.styleFrom(
                                  foregroundColor: kInk,
                                  padding: EdgeInsets.zero),
                              child: FittedBox(
                                  child: Text('${_speed}×',
                                      semanticsLabel:
                                          'Playback speed $_speed times')))),
                      if (canSeek)
                        Expanded(
                            child: IconButton(
                                tooltip: 'Back 10 seconds',
                                color: kInk,
                                onPressed: () => _skip(-10),
                                icon: const Icon(Icons.replay_10_rounded))),
                      IconButton.filled(
                          tooltip: _playing ? 'Pause' : 'Play',
                          style: IconButton.styleFrom(
                              backgroundColor: kAccent, foregroundColor: kInk),
                          onPressed: player.playOrPause,
                          icon: Icon(
                              _playing
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 30)),
                      if (canSeek)
                        Expanded(
                            child: IconButton(
                                tooltip: 'Forward 10 seconds',
                                color: kInk,
                                onPressed: () => _skip(10),
                                icon: const Icon(Icons.forward_10_rounded))),
                      Expanded(
                          child: IconButton(
                              tooltip: 'Full screen',
                              color: kInk,
                              onPressed: () =>
                                  _videoKey.currentState?.enterFullscreen(),
                              icon: const Icon(Icons.fullscreen_rounded,
                                  size: 27))),
                    ]),
              ]),
            )));
  }

  Widget _action(String label, IconData icon, VoidCallback onTap,
          {bool active = false}) =>
      DockGlass(
          child: Material(
              type: MaterialType.transparency,
              child: TextButton.icon(
                style: TextButton.styleFrom(
                    foregroundColor: kInk,
                    backgroundColor: active ? kAccent : Colors.transparent,
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    minimumSize: const Size(0, 44)),
                icon: Icon(icon, size: 19),
                label: Text(label),
                onPressed: onTap,
              )));

  Widget _relatedTile(YouTubeVideo video) => ListTile(
        onTap: () => _loadVideo(video),
        contentPadding: EdgeInsets.zero,
        title: Text(video.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                color: kInk,
                fontWeight: FontWeight.w600,
                fontSize: 14,
                height: 1.2)),
        subtitle: Text(video.channelName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.black54, fontSize: 12)),
        leading: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(fit: StackFit.expand, children: [
                  CachedNetworkImage(
                      imageUrl: video.thumbnailUrl,
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) =>
                          const ColoredBox(color: Colors.black12)),
                  if (video.durationText != null)
                    Positioned(
                        bottom: 4,
                        right: 4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 2),
                          decoration: BoxDecoration(
                              color: Colors.black87,
                              borderRadius: BorderRadius.circular(4)),
                          child: Text(video.durationText!,
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 10)),
                        )),
                ]))),
      );

  bool get _controlsReady => _player != null && !_loading && _error == null;

  Widget _details(bool showDock) => Stack(children: [
        ListView(
            key: ValueKey(_current.id),
            padding: EdgeInsets.fromLTRB(
                18, 18, 18, showDock && _controlsReady ? 140 : 32),
            children: [
              if (!showDock && _controlsReady) ...[
                _dock(),
                const SizedBox(height: 14),
              ],
              Text(_current.title, style: sectionFont(size: 21, color: kInk)),
              const SizedBox(height: 8),
              Text(
                  [
                    _current.channelName,
                    if (_current.viewCountText != null) _current.viewCountText!,
                    if (_current.publishedAt != null) _current.publishedAt!
                  ].join(' · '),
                  style: const TextStyle(color: Colors.black54, fontSize: 13)),
              const SizedBox(height: 14),
              Wrap(spacing: 10, runSpacing: 8, children: [
                Obx(() {
                  final saved = _service.isSaved(_current.id);
                  return _action(
                      saved ? 'Saved' : 'Save',
                      saved
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                      () => _service.toggleSave(_current),
                      active: saved);
                }),
                Builder(
                    builder: (context) =>
                        _action('Share', Icons.ios_share_rounded, () {
                          final box = context.findRenderObject() as RenderBox;
                          Share.share(
                              'https://www.youtube.com/watch?v=${_current.id}',
                              sharePositionOrigin:
                                  box.localToGlobal(Offset.zero) & box.size);
                        })),
              ]),
              if (_related.isNotEmpty) ...[
                const SizedBox(height: 24),
                Text('Up Next', style: sectionFont(size: 19, color: kInk)),
                const SizedBox(height: 8),
                ..._related.map(_relatedTile),
              ],
            ]),
        if (showDock && _controlsReady)
          Positioned(
              left: 14,
              right: 14,
              bottom: 8,
              child: Center(
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: _dock()))),
      ]);

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
          backgroundColor: Colors.black,
          body: SafeArea(
              child: ColoredBox(
                  color: kGrouped,
                  child: LayoutBuilder(builder: (context, box) {
                    if (box.maxWidth >= 600 && box.maxWidth > box.maxHeight) {
                      return Row(children: [
                        Expanded(flex: 3, child: _surface()),
                        Expanded(flex: 2, child: _details(box.maxHeight > 210)),
                      ]);
                    }
                    final height =
                        (box.maxWidth * 9 / 16).clamp(0.0, box.maxHeight * .52);
                    return Column(children: [
                      SizedBox(
                          height: height,
                          width: double.infinity,
                          child: _surface()),
                      Expanded(child: _details(box.maxHeight - height > 190)),
                    ]);
                  })))),
    );
  }
}
