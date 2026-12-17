import 'dart:async';
import 'dart:convert';
import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:zuno/models/movie.dart';
import 'package:zuno/services/movie_stream_service.dart';
import 'package:zuno/ui/screens/Movies/movie_detail_screen.dart';
import 'package:zuno/ui/screens/Movies/tv_show_detail_screen.dart';

import 'movie_theme.dart';

class MoviePlayerControls extends StatefulWidget {
  const MoviePlayerControls({
    super.key,
    required this.title,
    required this.overview,
    required this.cast,
    required this.source,
    required this.loading,
    required this.fullscreen,
    required this.onFullscreen,
    required this.onOpenBrowser,
    required this.onReload,
    required this.onSources,
    required this.evaluate,
    required this.child,
  });

  final String title;
  final String? overview;
  final List<CastMember> cast;
  final StreamSource source;
  final bool loading;
  final bool fullscreen;
  final VoidCallback? onFullscreen, onOpenBrowser, onSources;
  final VoidCallback onReload;
  final Future<Object?> Function(String script) evaluate;
  final Widget child;

  @override
  State<MoviePlayerControls> createState() => _MoviePlayerControlsState();
}

class _MoviePlayerControlsState extends State<MoviePlayerControls> {
  Timer? _poll, _hide;
  bool _reading = false;
  bool _visible = true;
  bool _playing = false;
  bool _available = false;
  bool _muted = false;
  double _position = 0, _duration = 0;
  double? _drag;
  int _generation = 0;

  // Only use video elements accessible to the current document. Embedded
  // providers with their own isolated frames keep their own transport controls.
  static const _findVideo = '''
    const video = Array.from(document.querySelectorAll('video'))
      .find(v => v.readyState >= 1 && v.clientWidth > 0 && v.clientHeight > 0);
    if (!video) return '';
  ''';

  @override
  void initState() {
    super.initState();
    _poll = Timer.periodic(const Duration(milliseconds: 650), (_) => _read());
  }

  @override
  void didUpdateWidget(MoviePlayerControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source ||
        oldWidget.loading != widget.loading) {
      _generation++;
      _hide?.cancel();
      _visible = true;
      _available = _playing = _muted = false;
      _drag = null;
      _position = _duration = 0;
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _hide?.cancel();
    super.dispose();
  }

  Future<void> _read() async {
    if (_reading ||
        widget.loading ||
        ModalRoute.of(context)?.isCurrent == false) return;
    _reading = true;
    final generation = _generation;
    try {
      final value = await widget.evaluate('''
        (() => {
          $_findVideo
          return JSON.stringify([!video.paused && !video.ended, video.muted,
            video.currentTime || 0, Number.isFinite(video.duration) ? video.duration : 0]);
        })()
      ''');
      if (!mounted || generation != _generation) return;
      if (value == null || value == '') {
        _disconnect();
        return;
      }
      // Android returns a JSON-encoded string, while WebKit and Windows
      // return the string itself.
      final decoded = jsonDecode(value.toString());
      if (decoded == '') {
        _disconnect();
        return;
      }
      final state = (decoded is String ? jsonDecode(decoded) : decoded) as List;
      final playing = state[0] as bool;
      final muted = state[1] as bool;
      final position = (state[2] as num).toDouble();
      final duration = (state[3] as num).toDouble();
      final changed = !_available || playing != _playing;
      if (!changed &&
          muted == _muted &&
          duration == _duration &&
          (!_visible || position == _position)) return;
      setState(() {
        _available = true;
        _playing = playing;
        _muted = muted;
        _position = position;
        _duration = duration;
        if (changed) _visible = true;
      });
      if (changed) _scheduleHide();
    } catch (_) {
      if (mounted && generation == _generation) _disconnect();
    } finally {
      _reading = false;
    }
  }

  void _disconnect() {
    if (!_available) return;
    _hide?.cancel();
    setState(() {
      _available = _playing = false;
      _visible = true;
      _drag = null;
    });
  }

  Future<void> _command(String action) async {
    if (!_available) return;
    final generation = _generation;
    _scheduleHide();
    try {
      await widget.evaluate('(() => { $_findVideo $action; return true; })()');
      if (mounted && generation == _generation) await _read();
    } catch (_) {
      if (mounted && generation == _generation) _disconnect();
    }
  }

  void _scheduleHide() {
    _hide?.cancel();
    if (!_playing ||
        _drag != null ||
        MediaQuery.accessibleNavigationOf(context)) return;
    _hide = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _visible = false);
    });
  }

  void _toggleControls() {
    setState(() => _visible = !_visible);
    if (_visible) {
      _read();
      _scheduleHide();
    }
  }

  String _time(double seconds) {
    final duration = Duration(seconds: seconds.floor());
    String pad(int n) => n.toString().padLeft(2, '0');
    final hours = duration.inHours == 0 ? '' : '${duration.inHours}:';
    return '$hours${pad(duration.inMinutes % 60)}:${pad(duration.inSeconds % 60)}';
  }

  Widget _tabs(void Function(String) select, [String? selected]) =>
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(spacing: 8, children: [
          for (final label in [
            'Info',
            if (widget.cast.isNotEmpty) 'Cast',
            if (Get.isRegistered<MovieStreamService>()) 'Continue Watching',
          ])
            _pill(label, () => select(label), selected == label),
        ]),
      );

  Future<void> _panel(String selected) async {
    _hide?.cancel();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.black,
      barrierColor: Colors.black54,
      useSafeArea: true,
      builder: (sheet) => StatefulBuilder(
        builder: (context, update) => SafeArea(
            top: false,
            child: SizedBox(
              height: MediaQuery.sizeOf(context).height * .54,
              child: Padding(
                padding:
                    const EdgeInsets.fromLTRB(movieGutter, 12, movieGutter, 0),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _tabs((label) {
                        if (label == selected) {
                          Navigator.pop(sheet);
                        } else {
                          update(() => selected = label);
                        }
                      }, selected),
                      Expanded(
                          child: SingleChildScrollView(
                        key: ValueKey(selected),
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        child: switch (selected) {
                          'Cast' => Column(children: [
                              for (final member in widget.cast)
                                _row(member.name, member.character,
                                    member.profileUrl),
                            ]),
                          'Continue Watching' => _history(),
                          _ => _info(),
                        },
                      )),
                    ]),
              ),
            )),
      ),
    );
    if (mounted) _scheduleHide();
  }

  Widget _info() =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.title, style: movieDisplayTitle(size: 20)),
        const SizedBox(height: 6),
        if (widget.overview?.isNotEmpty == true)
          Text(widget.overview!,
              style: const TextStyle(color: Colors.white, height: 1.45)),
        if (widget.source.id != 'default')
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text('${widget.source.name} · ${widget.source.quality}',
                style: const TextStyle(color: movieMuted)),
          ),
        if (_available && _duration > 0)
          TextButton.icon(
            onPressed: () {
              Navigator.pop(context);
              _command('video.currentTime = 0; video.play()');
            },
            icon: const Icon(Icons.replay_rounded),
            label: const Text('From beginning'),
          ),
      ]);

  Widget _row(String title, String? subtitle, String url,
      {VoidCallback? onTap}) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: onTap,
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox.square(
          dimension: 46,
          child: url.isEmpty
              ? const ColoredBox(color: moviePanel)
              : CachedNetworkImage(
                  imageUrl: url,
                  fit: BoxFit.cover,
                  errorWidget: (_, __, ___) =>
                      const ColoredBox(color: moviePanel)),
        ),
      ),
      title: Text(title, style: const TextStyle(color: movieInk)),
      subtitle: subtitle == null || subtitle.isEmpty
          ? null
          : Text(subtitle, style: const TextStyle(color: movieMuted)),
      trailing: onTap == null
          ? null
          : const Icon(Icons.chevron_right, color: movieMuted),
    );
  }

  Widget _history() {
    final items = Get.find<MovieStreamService>().continueWatching.toList();
    return items.isEmpty
        ? const Text('Your viewing history is empty.',
            style: TextStyle(color: movieMuted))
        : Column(children: [
            for (final item in items)
              _row(item.title, item.episodeTitle, item.posterUrl, onTap: () {
                Navigator.pop(context);
                Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
                  builder: (_) => item.isTv
                      ? TvShowDetailScreen(tvId: item.id)
                      : MovieDetailScreen(movieId: item.id),
                ));
              }),
          ]);
  }

  Widget _control(IconData icon, String label, VoidCallback action,
      {double size = 46}) {
    return _Glass(
      child: SizedBox.square(
        dimension: size,
        child: IconButton(
          tooltip: label,
          iconSize: size * .54,
          padding: EdgeInsets.zero,
          color: Colors.white,
          onPressed: action,
          icon: Icon(icon),
        ),
      ),
    );
  }

  Widget _pill(String label, VoidCallback action, bool selected) => _Glass(
        child: TextButton(
          onPressed: action,
          style: TextButton.styleFrom(
            backgroundColor: selected ? Colors.white : null,
            shape: const StadiumBorder(),
            foregroundColor: selected ? Colors.black : Colors.white,
            minimumSize: const Size(0, 40),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(label,
              style:
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        ),
      );

  Widget _topBar() => Row(children: [
        _control(Icons.close_rounded, 'Close player',
            () => Navigator.maybePop(context)),
        const Spacer(),
        _Glass(
            child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (_available)
            IconButton(
              tooltip: _muted ? 'Unmute' : 'Mute',
              onPressed: () => _command('video.muted = !video.muted'),
              icon: Icon(
                  _muted ? Icons.volume_off_rounded : Icons.volume_up_rounded),
            ),
          if (widget.onSources != null)
            IconButton(
                tooltip: 'Switch server',
                onPressed: widget.onSources,
                icon: const Icon(Icons.dns_outlined)),
          IconButton(
              tooltip: 'Reload',
              onPressed: widget.onReload,
              icon: const Icon(Icons.refresh_rounded)),
          if (widget.onFullscreen != null)
            IconButton(
              tooltip: widget.fullscreen ? 'Exit full screen' : 'Full screen',
              onPressed: widget.onFullscreen,
              icon: Icon(widget.fullscreen
                  ? Icons.fullscreen_exit_rounded
                  : Icons.fullscreen_rounded),
            ),
          if (widget.onOpenBrowser != null)
            IconButton(
                tooltip: 'Open in browser',
                onPressed: widget.onOpenBrowser,
                icon: const Icon(Icons.open_in_new)),
        ])),
      ]);

  Widget _transport(bool compact) =>
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        if (_duration > 0)
          _control(
              Icons.replay_10_rounded,
              'Back 10 seconds',
              () => _command(
                  'video.currentTime = Math.max(0, video.currentTime - 10)'),
              size: compact ? 48 : 56),
        const SizedBox(width: 20),
        _control(
            _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
            _playing ? 'Pause' : 'Play',
            () => _command('video.paused ? video.play() : video.pause()'),
            size: compact ? 64 : 80),
        const SizedBox(width: 20),
        if (_duration > 0)
          _control(
              Icons.forward_10_rounded,
              'Forward 10 seconds',
              () => _command(
                  'video.currentTime = Math.min(video.duration, video.currentTime + 10)'),
              size: compact ? 48 : 56),
      ]);

  Widget _timeline() {
    final value = (_drag ?? _position).clamp(0.0, _duration);
    return Row(children: [
      Text(_time(value)),
      Expanded(
          child: SliderTheme(
        data: SliderTheme.of(context).copyWith(
          activeTrackColor: Colors.white,
          inactiveTrackColor: Colors.white30,
          thumbColor: Colors.white,
          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
          trackHeight: 4,
        ),
        child: Slider(
          value: value,
          max: _duration,
          onChanged: (next) {
            _hide?.cancel();
            setState(() => _drag = next);
          },
          onChangeEnd: (next) {
            setState(() {
              _position = next;
              _drag = null;
            });
            _command('video.currentTime = $next');
          },
        ),
      )),
      Text('−${_time(_duration - value)}'),
    ]);
  }

  Widget _footer(bool compact) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.title,
              maxLines: compact ? 1 : 2,
              overflow: TextOverflow.ellipsis,
              style: movieDisplayTitle(size: compact ? 18 : 23)),
          if (_available && _duration > 0)
            _timeline()
          else
            const SizedBox(height: 12),
          _tabs(_panel),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).height < 480;
    return Theme(
      data: ThemeData.dark(),
      child: Stack(fit: StackFit.expand, children: [
        Listener(
          onPointerDown: (_) {
            if (!widget.loading) _toggleControls();
          },
          child: widget.child,
        ),
        if (widget.loading)
          const IgnorePointer(
              child:
                  Center(child: CircularProgressIndicator(color: movieAccent))),
        if (_available)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggleControls,
            child: const SizedBox.expand(),
          ),
        if (_visible)
          const IgnorePointer(
            child: DecoratedBox(
                decoration: BoxDecoration(
              gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black54,
                    Colors.transparent,
                    Colors.transparent,
                    Colors.black87
                  ],
                  stops: [
                    0,
                    .22,
                    .62,
                    1
                  ]),
            )),
          ),
        if (_visible)
          SafeArea(
              child: Padding(
            padding: EdgeInsets.symmetric(
                horizontal: movieGutter, vertical: compact ? 4 : 12),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _topBar(),
                  Expanded(
                      child: Center(
                          child: _available ? _transport(compact) : null)),
                  DefaultTextStyle(
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                    child: _footer(compact),
                  ),
                ]),
          )),
      ]),
    );
  }
}

class _Glass extends StatelessWidget {
  const _Glass({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(48),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Material(
          color: const Color(0x991D1D1F),
          shape: const StadiumBorder(side: BorderSide(color: Colors.white24)),
          child: child,
        ),
      ),
    );
  }
}
