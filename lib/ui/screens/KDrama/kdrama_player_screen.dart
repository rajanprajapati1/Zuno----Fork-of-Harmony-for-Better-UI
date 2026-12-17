import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:media_kit/media_kit.dart' as mk;
import 'package:media_kit_video/media_kit_video.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_windows/webview_windows.dart' as win_wv;
import 'package:zuno/models/kdrama_models.dart';
import 'package:zuno/services/kdrama_service.dart';
import 'package:zuno/ui/screens/KDrama/kdrama_home_controller.dart';
import 'package:zuno/ui/widgets/movie_theme.dart';

class KdramaPlayerScreen extends StatefulWidget {
  final KdramaItem drama;
  final KdramaEpisode episode;
  final KdramaDetail? detail;
  final List<KdramaEpisode> episodes;
  final String? localFilePath;

  const KdramaPlayerScreen({
    super.key,
    required this.drama,
    required this.episode,
    this.detail,
    this.episodes = const [],
    this.localFilePath,
  });

  @override
  State<KdramaPlayerScreen> createState() => _KdramaPlayerScreenState();
}

class _KdramaPlayerScreenState extends State<KdramaPlayerScreen> {
  static const List<String> _blockedAdKeywords = [
    'doubleclick',
    'googlesyndication',
    'adservice',
    'popads',
    'popcash',
    'propellerads',
    'onclick',
    'exoclick',
    'juicyads',
    'trafficjunky',
    'adsterra',
    'hilltopads',
    'acscdn',
    'tsyndicate',
    'bet365',
    '1xbet',
    'casino',
    '/ads/',
    'popup',
  ];

  static const String _adBlockScript = '''
    (function() {
      try {
        window.open = function() { return null; };
        var iframes = document.querySelectorAll('iframe');
        iframes.forEach(function(f) {
          var src = (f.getAttribute('src') || '').toLowerCase();
          if (src.indexOf('doubleclick') !== -1 || src.indexOf('adservice') !== -1 || src.indexOf('popads') !== -1) {
            f.remove();
          }
        });
      } catch (e) {}
    })();
  ''';

  late final KdramaService _service = Get.isRegistered<KdramaService>()
      ? Get.find<KdramaService>()
      : Get.put(KdramaService());

  late final KdramaHomeController? _controller =
      Get.isRegistered<KdramaHomeController>()
          ? Get.find<KdramaHomeController>()
          : null;

  mk.Player? _player;
  VideoController? _videoController;
  final List<StreamSubscription> _subs = [];
  final GlobalKey<VideoState> _videoKey = GlobalKey<VideoState>();

  WebViewController? _webController;
  win_wv.WebviewController? _winWebController;
  StreamSubscription<win_wv.LoadingState>? _winLoadingSub;

  late KdramaEpisode _currentEpisode;
  List<KdramaStreamSource> _directSources = [];
  List<KdramaStreamSource> _embedSources = [];
  int _activeSourceIndex = 0;
  int _activeEmbedIndex = 0;
  int _selectedSubtitleIndex = -1; // -1 = Off
  double _speed = 1.0;

  bool _isLoading = true;
  bool _isWebViewFallback = false;
  bool _isOfflineFile = false;
  String? _errorMessage;
  String _statusText = 'Resolving stream...';
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _currentEpisode = widget.episode;
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
      DeviceOrientation.portraitUp,
    ]);
    _loadEpisode(_currentEpisode, localFilePath: widget.localFilePath);
  }

  @override
  void dispose() {
    unawaited(_disposeMediaPlayer());
    unawaited(_disposeWebView());
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    super.dispose();
  }

  Future<void> _disposeMediaPlayer() async {
    final prev = _player;
    _player = null;
    _videoController = null;
    final pending = _subs.map((s) => s.cancel()).toList();
    _subs.clear();
    await Future.wait(pending);
    await prev?.dispose();
  }

  Future<void> _disposeWebView() async {
    _webController = null;
    await _winLoadingSub?.cancel();
    _winLoadingSub = null;
    final win = _winWebController;
    _winWebController = null;
    await win?.dispose();
  }

  Future<void> _loadEpisode(
    KdramaEpisode episode, {
    String? localFilePath,
  }) async {
    final gen = ++_loadGeneration;
    await _disposeMediaPlayer();
    await _disposeWebView();

    if (!mounted || _loadGeneration != gen) return;
    setState(() {
      _currentEpisode = episode;
      _isLoading = true;
      _isWebViewFallback = false;
      _isOfflineFile = false;
      _errorMessage = null;
      _statusText = 'Loading Episode ${episode.episodeNumber}...';
      _directSources = [];
      _embedSources = [];
      _activeSourceIndex = 0;
      _activeEmbedIndex = 0;
      _selectedSubtitleIndex = -1;
      _speed = 1.0;
    });

    _controller?.recordWatch(
      widget.drama,
      season: episode.seasonNumber,
      episode: episode.episodeNumber,
      episodeTitle: episode.title,
    );

    // Check offline file first
    final offlinePath = localFilePath ??
        _controller?.getDownloadedPath(
          widget.drama.id,
          episode.seasonNumber,
          episode.episodeNumber,
        );
    if (offlinePath != null && File(offlinePath).existsSync()) {
      await _playLocalFile(offlinePath, gen);
      return;
    }

    final tmdbId = widget.drama.tmdbId ?? widget.detail?.item.tmdbId ?? 0;
    final imdbId = widget.detail?.imdbId;
    final embeds = (tmdbId > 0 || (imdbId != null && imdbId.startsWith('tt')))
        ? _service.getTvEmbedFallbacks(
            tmdbId,
            episode.seasonNumber,
            episode.episodeNumber,
            imdbId: imdbId,
          )
        : <KdramaStreamSource>[];
    _embedSources = embeds;

    try {
      final streams = await _service.getEpisodeStreams(
        episodeId: episode.id,
        dramaId: widget.detail?.dramaSlug ?? widget.drama.id,
        dramaTitle: widget.drama.title,
        episodeUrl: episode.url,
        tmdbId: tmdbId > 0 ? tmdbId : null,
        season: episode.seasonNumber,
        episode: episode.episodeNumber,
      );

      if (!mounted || _loadGeneration != gen) return;

      _directSources = streams;

      if (_directSources.isNotEmpty) {
        await _openDirectSource(0, gen);
      } else if (_embedSources.isNotEmpty) {
        await _activateWebViewFallback(0, gen);
      } else {
        setState(() {
          _isLoading = false;
          _errorMessage =
              'No playable streams found for Episode ${episode.episodeNumber}.';
        });
      }
    } catch (e) {
      if (!mounted || _loadGeneration != gen) return;
      if (_embedSources.isNotEmpty) {
        await _activateWebViewFallback(0, gen);
      } else {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load stream: $e';
        });
      }
    }
  }

  Future<void> _playLocalFile(String path, int gen) async {
    try {
      mk.MediaKit.ensureInitialized();
      final player = mk.Player();
      _player = player;
      final vc = VideoController(player);
      setState(() {
        _videoController = vc;
        _isOfflineFile = true;
        _statusText = 'Playing downloaded file';
      });

      _subs.add(player.stream.error.listen((err) {
        if (!mounted || _loadGeneration != gen || err.isEmpty) return;
        setState(() {
          _errorMessage = 'Offline playback error: $err';
          _isLoading = false;
        });
      }));

      await player.open(mk.Media(path));
      if (!mounted || _loadGeneration != gen) return;
      setState(() => _isLoading = false);
    } catch (e) {
      if (!mounted || _loadGeneration != gen) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Failed to play local file: $e';
      });
    }
  }

  Future<void> _openDirectSource(int index, int gen) async {
    if (index >= _directSources.length) {
      if (_embedSources.isNotEmpty) {
        await _activateWebViewFallback(0, gen);
      } else if (mounted && _loadGeneration == gen) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'All direct servers failed to play.';
        });
      }
      return;
    }

    await _disposeMediaPlayer();
    await _disposeWebView();
    if (!mounted || _loadGeneration != gen) return;

    final source = _directSources[index];
    setState(() {
      _activeSourceIndex = index;
      _isWebViewFallback = false;
      _isLoading = true;
      _errorMessage = null;
      _selectedSubtitleIndex = -1;
      _statusText =
          'Connecting to ${source.serverName} (${source.quality})...';
    });

    try {
      mk.MediaKit.ensureInitialized();
      final player = mk.Player();
      _player = player;
      final vc = VideoController(player);
      setState(() => _videoController = vc);

      var fallbackTriggered = false;
      _subs.add(player.stream.error.listen((err) {
        if (!mounted || _loadGeneration != gen || err.isEmpty) return;
        if (!fallbackTriggered) {
          fallbackTriggered = true;
          unawaited(_openDirectSource(index + 1, gen));
        }
      }));

      _subs.add(player.stream.playing.listen((playing) {
        if (playing && mounted && _loadGeneration == gen && _isLoading) {
          setState(() => _isLoading = false);
        }
      }));

      final hasUserAgent = source.headers.keys
          .any((k) => k.toLowerCase() == 'user-agent');
      final headers = <String, String>{
        if (!hasUserAgent)
          'User-Agent':
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
        ...source.headers,
      };

      await player.open(
        mk.Media(source.url, httpHeaders: headers),
        play: true,
      );

      if (!mounted || _loadGeneration != gen || _player != player) return;

      if (_speed != 1.0) {
        await player.setRate(_speed);
      }

      // Auto-select English subtitle if available
      if (source.subtitles.isNotEmpty) {
        final engIdx = source.subtitles.indexWhere(
          (s) =>
              s.lang.toLowerCase().contains('en') ||
              s.label.toLowerCase().contains('en'),
        );
        if (engIdx >= 0) {
          await _applySubtitle(engIdx);
        }
      }

      if (mounted && _loadGeneration == gen) {
        setState(() => _isLoading = false);
      }
    } catch (_) {
      if (mounted && _loadGeneration == gen) {
        await _openDirectSource(index + 1, gen);
      }
    }
  }

  Future<void> _applySubtitle(int index) async {
    final player = _player;
    if (player == null) return;
    if (index < 0 ||
        _directSources.isEmpty ||
        index >= _directSources[_activeSourceIndex].subtitles.length) {
      await player.setSubtitleTrack(mk.SubtitleTrack.no());
      if (mounted) setState(() => _selectedSubtitleIndex = -1);
      return;
    }

    final sub = _directSources[_activeSourceIndex].subtitles[index];
    await player.setSubtitleTrack(
      mk.SubtitleTrack.uri(sub.url, title: sub.label, language: sub.lang),
    );
    if (mounted) setState(() => _selectedSubtitleIndex = index);
  }

  Future<void> _activateWebViewFallback(int embedIndex, int gen) async {
    if (_embedSources.isEmpty) return;
    final clamped = embedIndex.clamp(0, _embedSources.length - 1);
    final embed = _embedSources[clamped];

    await _disposeMediaPlayer();
    await _disposeWebView();
    if (!mounted || _loadGeneration != gen) return;

    setState(() {
      _isWebViewFallback = true;
      _activeEmbedIndex = clamped;
      _isLoading = true;
      _errorMessage = null;
      _statusText = 'Loading embed (${embed.serverName})...';
    });

    if (Platform.isWindows) {
      try {
        final controller = win_wv.WebviewController();
        await controller.initialize();
        await controller.setBackgroundColor(Colors.black);
        await controller
            .setPopupWindowPolicy(win_wv.WebviewPopupWindowPolicy.deny);
        _winLoadingSub = controller.loadingState.listen((state) {
          if (!mounted || _loadGeneration != gen) return;
          if (state == win_wv.LoadingState.navigationCompleted) {
            setState(() => _isLoading = false);
            controller.executeScript(_adBlockScript);
          }
        });
        await controller.loadUrl(embed.url);
        if (mounted && _loadGeneration == gen) {
          setState(() => _winWebController = controller);
        } else {
          await controller.dispose();
        }
      } catch (e) {
        if (mounted && _loadGeneration == gen) {
          setState(() {
            _isLoading = false;
            _errorMessage = 'WebView embed failed: $e';
          });
        }
      }
      return;
    }

    if (Platform.isLinux || Platform.isMacOS) {
      var pickedIndex = clamped;
      while (pickedIndex < _embedSources.length) {
        final candidate = _embedSources[pickedIndex];
        if (await _service.isSourceReachable(candidate)) {
          if (!mounted || _loadGeneration != gen) return;
          setState(() {
            _activeEmbedIndex = pickedIndex;
            _isLoading = false;
            _statusText = 'Opened ${candidate.serverName} in browser';
          });
          final uri = Uri.tryParse(candidate.url);
          if (uri != null) {
            await launchUrl(uri, mode: LaunchMode.externalApplication);
          }
          return;
        }
        pickedIndex++;
      }
      if (mounted && _loadGeneration == gen) {
        setState(() {
          _isLoading = false;
          _errorMessage =
              'All embed servers are blocked by browser verification or unreachable.';
        });
      }
      return;
    }

    final wv = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted && _loadGeneration == gen) {
              setState(() => _isLoading = true);
            }
          },
          onPageFinished: (_) async {
            if (!mounted || _loadGeneration != gen) return;
            setState(() => _isLoading = false);
            _webController?.runJavaScript(_adBlockScript);
            try {
              final hit = await _webController?.runJavaScriptReturningResult(
                'document.body && /your browser is being checked|checking your browser|just a moment|try again and go back/i.test(document.body.innerText)',
              );
              if (hit == true || hit.toString() == 'true') {
                if (clamped + 1 < _embedSources.length) {
                  unawaited(_activateWebViewFallback(clamped + 1, gen));
                } else {
                  setState(() {
                    _isLoading = false;
                    _errorMessage =
                        'All embed servers are blocked by browser verification or unreachable.';
                  });
                }
              }
            } catch (_) {}
          },
          onWebResourceError: (error) {
            if (!mounted || _loadGeneration != gen) return;
            if (error.isForMainFrame ?? true) {
              if (clamped + 1 < _embedSources.length) {
                unawaited(_activateWebViewFallback(clamped + 1, gen));
              } else {
                setState(() {
                  _isLoading = false;
                  _errorMessage =
                      'Embed failed to load (${error.description}).';
                });
              }
            }
          },
          onNavigationRequest: (request) {
            final lower = request.url.toLowerCase();
            for (final kw in _blockedAdKeywords) {
              if (lower.contains(kw)) return NavigationDecision.prevent;
            }
            final uri = Uri.tryParse(request.url);
            if (uri == null ||
                (uri.scheme != 'http' && uri.scheme != 'https')) {
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(Uri.parse(embed.url), headers: embed.headers);

    if (mounted && _loadGeneration == gen) {
      setState(() => _webController = wv);
    }
  }

  void _cycleSpeed() {
    const speeds = [0.75, 1.0, 1.25, 1.5, 2.0];
    final next = speeds[(speeds.indexOf(_speed) + 1) % speeds.length];
    setState(() => _speed = next);
    _player?.setRate(next);
  }

  void _showServerSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: movieSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Servers & Quality', style: movieSectionTitle(size: 18)),
              const SizedBox(height: 12),
              if (_directSources.isNotEmpty) ...[
                const Text(
                  'Direct Streams',
                  style: TextStyle(
                    color: movieMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: _directSources.length,
                    itemBuilder: (_, i) {
                      final src = _directSources[i];
                      final active =
                          !_isWebViewFallback && i == _activeSourceIndex;
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          active
                              ? Icons.check_circle_rounded
                              : Icons.play_circle_outline_rounded,
                          color: active ? movieAccent : movieMuted,
                        ),
                        title: Text(
                          '${src.serverName} · ${src.quality}',
                          style: TextStyle(
                            color: active ? movieAccent : movieInk,
                            fontWeight:
                                active ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: moviePanel,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            src.isM3u8 ? 'HLS' : 'MP4',
                            style: const TextStyle(
                              color: movieMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        onTap: () {
                          Navigator.pop(ctx);
                          _openDirectSource(i, _loadGeneration);
                        },
                      );
                    },
                  ),
                ),
              ],
              if (_embedSources.isNotEmpty) ...[
                const SizedBox(height: 10),
                const Text(
                  'Embed Fallbacks (WebView)',
                  style: TextStyle(
                    color: movieMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < _embedSources.length; i++)
                      ChoiceChip(
                        label: Text(_embedSources[i].serverName),
                        selected:
                            _isWebViewFallback && _activeEmbedIndex == i,
                        selectedColor: movieAccent,
                        backgroundColor: moviePanel,
                        labelStyle: TextStyle(
                          color: (_isWebViewFallback && _activeEmbedIndex == i)
                              ? Colors.black
                              : movieInk,
                          fontWeight: FontWeight.w600,
                        ),
                        onSelected: (_) {
                          Navigator.pop(ctx);
                          _activateWebViewFallback(i, _loadGeneration);
                        },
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

  void _showSubtitleSheet() {
    final subs = (!_isWebViewFallback &&
            _directSources.isNotEmpty &&
            _activeSourceIndex < _directSources.length)
        ? _directSources[_activeSourceIndex].subtitles
        : const <KdramaSubtitle>[];

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: movieSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Subtitles', style: movieSectionTitle(size: 18)),
              const SizedBox(height: 10),
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  _selectedSubtitleIndex == -1
                      ? Icons.check_circle_rounded
                      : Icons.subtitles_off_outlined,
                  color:
                      _selectedSubtitleIndex == -1 ? movieAccent : movieMuted,
                ),
                title: Text(
                  'Off',
                  style: TextStyle(
                    color:
                        _selectedSubtitleIndex == -1 ? movieAccent : movieInk,
                  ),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _applySubtitle(-1);
                },
              ),
              if (subs.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'No external subtitle tracks on this server.',
                    style: TextStyle(color: movieMuted, fontSize: 13),
                  ),
                )
              else
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: subs.length,
                    itemBuilder: (_, i) {
                      final sub = subs[i];
                      final active = _selectedSubtitleIndex == i;
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          active
                              ? Icons.check_circle_rounded
                              : Icons.closed_caption_outlined,
                          color: active ? movieAccent : movieMuted,
                        ),
                        title: Text(
                          sub.label,
                          style: TextStyle(
                            color: active ? movieAccent : movieInk,
                            fontWeight:
                                active ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                        onTap: () {
                          Navigator.pop(ctx);
                          _applySubtitle(i);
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

  KdramaEpisode? get _previousEpisode {
    if (widget.episodes.isEmpty) return null;
    final idx = widget.episodes.indexWhere(
      (e) =>
          e.episodeNumber == _currentEpisode.episodeNumber &&
          e.seasonNumber == _currentEpisode.seasonNumber,
    );
    if (idx > 0) {
      return widget.episodes[idx - 1];
    }
    return null;
  }

  KdramaEpisode? get _nextEpisode {
    if (widget.episodes.isEmpty) return null;
    final idx = widget.episodes.indexWhere(
      (e) =>
          e.episodeNumber == _currentEpisode.episodeNumber &&
          e.seasonNumber == _currentEpisode.seasonNumber,
    );
    if (idx >= 0 && idx + 1 < widget.episodes.length) {
      return widget.episodes[idx + 1];
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final prevEp = _previousEpisode;
    final nextEp = _nextEpisode;
    return Scaffold(
      backgroundColor: movieBackground,
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(prevEp, nextEp),
            Expanded(
              child: Container(
                color: Colors.black,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (_isWebViewFallback)
                      _buildWebView()
                    else if (_videoController != null)
                      Video(
                        key: _videoKey,
                        controller: _videoController!,
                        controls: AdaptiveVideoControls,
                      ),
                    if (_isLoading)
                      Container(
                        color: Colors.black54,
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const CircularProgressIndicator(
                                  color: movieAccent),
                              const SizedBox(height: 12),
                              Text(
                                _statusText,
                                style: const TextStyle(
                                  color: movieInk,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (_errorMessage != null && !_isLoading)
                      _buildErrorOverlay(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar(KdramaEpisode? prevEp, KdramaEpisode? nextEp) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      color: movieSurface,
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back_rounded, color: movieInk),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.drama.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: movieInk,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'S${_currentEpisode.seasonNumber} · E${_currentEpisode.episodeNumber}'
                  '${_isOfflineFile ? ' · Offline' : ''}'
                  '${_isWebViewFallback ? ' · Embed' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: movieMuted, fontSize: 12),
                ),
              ],
            ),
          ),
          if (!_isWebViewFallback && !_isOfflineFile) ...[
            TextButton(
              onPressed: _cycleSpeed,
              child: Text(
                '${_speed}x',
                style: const TextStyle(
                  color: movieInk,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Subtitles',
              onPressed: _showSubtitleSheet,
              icon: Icon(
                _selectedSubtitleIndex >= 0
                    ? Icons.closed_caption_rounded
                    : Icons.closed_caption_outlined,
                color: _selectedSubtitleIndex >= 0 ? movieAccent : movieInk,
              ),
            ),
          ],
          if (!_isOfflineFile &&
              (_directSources.isNotEmpty || _embedSources.isNotEmpty))
            IconButton(
              tooltip: 'Switch Server',
              onPressed: _showServerSheet,
              icon: const Icon(Icons.dns_outlined, color: movieInk),
            ),
          if (prevEp != null)
            IconButton(
              tooltip: 'Previous Episode',
              onPressed: () => _loadEpisode(prevEp),
              icon: const Icon(Icons.skip_previous_rounded,
                  color: movieInk, size: 22),
            ),
          if (nextEp != null)
            TextButton.icon(
              onPressed: () => _loadEpisode(nextEp),
              icon: const Icon(Icons.skip_next_rounded,
                  color: movieAccent, size: 20),
              label: const Text(
                'Next',
                style: TextStyle(
                  color: movieAccent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildWebView() {
    if (Platform.isWindows) {
      if (_winWebController == null) return const SizedBox.shrink();
      return win_wv.Webview(_winWebController!);
    }
    if (Platform.isLinux || Platform.isMacOS) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.open_in_browser_rounded,
                color: movieAccent, size: 44),
            const SizedBox(height: 10),
            const Text(
              'Embed opened in external browser.',
              style: TextStyle(color: movieInk),
            ),
            const SizedBox(height: 10),
            ElevatedButton(
              onPressed: () =>
                  _activateWebViewFallback(_activeEmbedIndex, _loadGeneration),
              style: ElevatedButton.styleFrom(
                backgroundColor: movieAccent,
                foregroundColor: Colors.black,
              ),
              child: const Text('Re-open Embed'),
            ),
          ],
        ),
      );
    }
    if (_webController == null) return const SizedBox.shrink();
    return WebViewWidget(controller: _webController!);
  }

  Widget _buildErrorOverlay() {
    return Container(
      color: Colors.black87,
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded,
                color: movieAccent, size: 44),
            const SizedBox(height: 12),
            Text(
              _errorMessage ?? 'Playback unavailable',
              textAlign: TextAlign.center,
              style: const TextStyle(color: movieInk, fontSize: 14),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              children: [
                ElevatedButton.icon(
                  onPressed: () => _loadEpisode(_currentEpisode),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: movieAccent,
                    foregroundColor: Colors.black,
                  ),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Retry'),
                ),
                if (_embedSources.isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: () =>
                        _activateWebViewFallback(0, _loadGeneration),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: movieInk,
                      side: const BorderSide(color: movieOutline),
                    ),
                    icon: const Icon(Icons.web_rounded),
                    label: const Text('Use Embed Player'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
