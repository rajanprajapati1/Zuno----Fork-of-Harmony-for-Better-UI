import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_windows/webview_windows.dart' as win_wv;
import 'package:zuno/services/movie_stream_service.dart';
import 'package:zuno/ui/widgets/motion.dart';
import 'package:zuno/ui/widgets/movie_theme.dart';
import 'package:zuno/ui/widgets/tv_focus_wrapper.dart';

/// In-app video player that uses WebView to play content via embed URLs
/// with multi-server switching and ad/popup blocking.
class VideoPlayerScreen extends StatefulWidget {
  final String title;
  final String embedUrl;
  final List<StreamSource> sources;
  final int initialSourceIndex;

  const VideoPlayerScreen({
    super.key,
    required this.title,
    required this.embedUrl,
    this.sources = const [],
    this.initialSourceIndex = 0,
  });

  static MovieStreamService _resolveService() {
    return Get.isRegistered<MovieStreamService>()
        ? Get.find<MovieStreamService>()
        : MovieStreamService();
  }

  /// Play a movie by TMDB ID
  factory VideoPlayerScreen.movie({
    Key? key,
    required String title,
    required int tmdbId,
    String? imdbId,
    int initialSourceIndex = 0,
  }) {
    final sources = _resolveService().getMovieSources(tmdbId, imdbId: imdbId);
    final idx =
        sources.isEmpty ? 0 : initialSourceIndex.clamp(0, sources.length - 1);
    final url = sources.isNotEmpty
        ? sources[idx].url
        : 'https://vidlink.pro/movie/$tmdbId?primaryColor=FF6F61&autoplay=true';
    return VideoPlayerScreen(
      key: key,
      title: title,
      embedUrl: url,
      sources: sources,
      initialSourceIndex: idx,
    );
  }

  /// Play a TV show episode
  factory VideoPlayerScreen.tvEpisode({
    Key? key,
    required String title,
    required int tmdbId,
    required int season,
    required int episode,
    String? imdbId,
    int initialSourceIndex = 0,
  }) {
    final sources = _resolveService().getTvSources(
      tmdbId,
      season,
      episode,
      imdbId: imdbId,
    );
    final idx =
        sources.isEmpty ? 0 : initialSourceIndex.clamp(0, sources.length - 1);
    final url = sources.isNotEmpty
        ? sources[idx].url
        : 'https://vidlink.pro/tv/$tmdbId/$season/$episode?primaryColor=FF6F61&autoplay=true';
    return VideoPlayerScreen(
      key: key,
      title: title,
      embedUrl: url,
      sources: sources,
      initialSourceIndex: idx,
    );
  }

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen> {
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
        var selectors = [
          '[class*="popup"]',
          '[id*="popup"]',
          '[class*="ad-overlay"]',
          '[id*="ad-overlay"]',
          '[class*="adsbox"]',
          '[id*="adsbox"]',
          '.ad-banner',
          'div[style*="z-index: 2147483647"]'
        ];
        selectors.forEach(function(sel) {
          document.querySelectorAll(sel).forEach(function(el) {
            if (!el.querySelector('video') && !el.querySelector('iframe')) {
              el.style.display = 'none';
            }
          });
        });
      } catch (e) {}
    })();
  ''';

  WebViewController? _controller;
  win_wv.WebviewController? _winController;
  StreamSubscription<win_wv.LoadingState>? _winLoadingSub;

  late List<StreamSource> _sources;
  late int _currentIndex;
  bool _isLoading = true;
  bool _isFullscreen = false;
  bool _winInitFailed = false;

  final bool _isWindows = Platform.isWindows;
  final bool _isOtherDesktop = Platform.isLinux || Platform.isMacOS;

  StreamSource get _currentSource => _sources[_currentIndex];
  String get _currentUrl => _currentSource.url;

  @override
  void initState() {
    super.initState();
    _sources = widget.sources.isNotEmpty
        ? widget.sources
        : [
            StreamSource(
              id: 'default',
              name: 'Default',
              url: widget.embedUrl,
            ),
          ];
    _currentIndex = widget.initialSourceIndex.clamp(0, _sources.length - 1);

    if (_isWindows) {
      _initWindowsWebView();
      return;
    }

    if (_isOtherDesktop) {
      _isLoading = false;
      _launchInBrowser();
      return;
    }

    // Force landscape options for mobile watching
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
      DeviceOrientation.portraitUp,
    ]);

    _initMobileWebView();
  }

  void _initMobileWebView() {
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) setState(() => _isLoading = true);
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _isLoading = false);
            _controller?.runJavaScript(_adBlockScript);
          },
          onNavigationRequest: (request) => _handleNavigation(request),
        ),
      )
      ..setUserAgent(
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36')
      ..loadRequest(Uri.parse(_currentUrl));
  }

  NavigationDecision _handleNavigation(NavigationRequest request) {
    final uri = Uri.tryParse(request.url);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return NavigationDecision.prevent;
    }

    final lowerUrl = request.url.toLowerCase();
    for (final keyword in _blockedAdKeywords) {
      if (lowerUrl.contains(keyword)) {
        return NavigationDecision.prevent;
      }
    }

    // Block top-level redirects away from the active embed host's domain
    if (request.isMainFrame) {
      final sourceUri = Uri.tryParse(_currentUrl);
      if (sourceUri != null &&
          sourceUri.host.isNotEmpty &&
          uri.host.isNotEmpty) {
        final sourceRoot = _rootDomain(sourceUri.host);
        final targetRoot = _rootDomain(uri.host);
        if (sourceRoot != targetRoot) {
          return NavigationDecision.prevent;
        }
      }
    }

    return NavigationDecision.navigate;
  }

  String _rootDomain(String host) {
    final parts = host.toLowerCase().split('.');
    if (parts.length <= 2) return host.toLowerCase();
    return '${parts[parts.length - 2]}.${parts[parts.length - 1]}';
  }

  Future<void> _initWindowsWebView() async {
    final controller = win_wv.WebviewController();
    try {
      await controller.initialize();
      await controller.setBackgroundColor(Colors.black);
      await controller
          .setPopupWindowPolicy(win_wv.WebviewPopupWindowPolicy.deny);

      _winLoadingSub = controller.loadingState.listen((state) {
        if (!mounted) return;
        if (state == win_wv.LoadingState.loading) {
          setState(() => _isLoading = true);
        } else if (state == win_wv.LoadingState.navigationCompleted) {
          setState(() => _isLoading = false);
          controller.executeScript(_adBlockScript);
        }
      });

      await controller.loadUrl(_currentUrl);
      if (mounted) {
        setState(() {
          _winController = controller;
          _isLoading = false;
        });
      }
    } catch (_) {
      controller.dispose();
      if (mounted) {
        setState(() {
          _winInitFailed = true;
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _switchServer(int index) async {
    if (index < 0 || index >= _sources.length) return;
    if (index == _currentIndex) return;
    setState(() {
      _currentIndex = index;
      _isLoading = true;
    });

    if (_isWindows && _winController != null && !_winInitFailed) {
      await _winController!.loadUrl(_currentUrl);
    } else if (_isOtherDesktop || (_isWindows && _winInitFailed)) {
      setState(() => _isLoading = false);
      await _launchInBrowser();
    } else {
      await _controller?.loadRequest(Uri.parse(_currentUrl));
    }
  }

  Future<void> _reloadPlayer() async {
    setState(() => _isLoading = true);
    if (_isWindows && _winController != null && !_winInitFailed) {
      await _winController!.reload();
    } else if (_controller != null) {
      await _controller!.reload();
    } else {
      setState(() => _isLoading = false);
      await _launchInBrowser();
    }
  }

  Future<void> _launchInBrowser() async {
    final uri = Uri.parse(_currentUrl);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not launch video player')),
        );
      }
    }
  }

  @override
  void dispose() {
    _winLoadingSub?.cancel();
    _winController?.dispose();
    if (!_isWindows && !_isOtherDesktop) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    }
    super.dispose();
  }

  void _toggleFullscreen() {
    if (_isWindows || _isOtherDesktop) return;
    setState(() => _isFullscreen = !_isFullscreen);
    if (_isFullscreen) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }

  void _showServerSwitcherSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: movieSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Switch Server',
                  style: movieSectionTitle(size: 19, color: Colors.white),
                ),
                const SizedBox(height: 4),
                Text(
                  'If a server buffers or fails, pick another source below.',
                  style: TextStyle(color: Colors.grey[400], fontSize: 12.5),
                ),
                const SizedBox(height: 14),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _sources.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, idx) {
                      final src = _sources[idx];
                      final isSelected = idx == _currentIndex;
                      return PressScale(
                        child: TVFocusWrapper(
                          onTap: () {
                            Navigator.pop(ctx);
                            _switchServer(idx);
                          },
                          borderRadius: BorderRadius.circular(12),
                          focusColor: movieAccent,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? movieAccent.withValues(alpha: 0.16)
                                  : Colors.white.withValues(alpha: 0.05),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSelected
                                    ? movieAccent
                                    : Colors.white.withValues(alpha: 0.08),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isSelected
                                      ? Icons.play_circle_filled_rounded
                                      : Icons.dns_rounded,
                                  color:
                                      isSelected ? movieAccent : Colors.white70,
                                  size: 22,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    src.name,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 14.5,
                                      fontWeight: isSelected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? movieAccent
                                        : Colors.white.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    src.quality,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildServerPill() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      child: PressScale(
        child: TVFocusWrapper(
          onTap: _showServerSwitcherSheet,
          borderRadius: BorderRadius.circular(20),
          focusColor: movieAccent,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: movieAccent.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: movieAccent.withValues(alpha: 0.65)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.dns_rounded, color: movieAccent, size: 15),
                const SizedBox(width: 5),
                Text(
                  _currentSource.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 2),
                const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: Colors.white70,
                  size: 16,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildExternalDesktopBody() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Material(
            color: movieSurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: const BorderSide(color: movieOutline),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.open_in_new_rounded,
                      size: 56, color: movieAccent),
                  const SizedBox(height: 18),
                  Text(
                    'Playing via ${_currentSource.name}',
                    style: movieSectionTitle(size: 20, color: Colors.white),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Opened in your external browser. Switch servers below if needed.',
                    style: TextStyle(color: Colors.grey[400], fontSize: 14),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 22),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: List.generate(_sources.length, (idx) {
                      final src = _sources[idx];
                      final selected = idx == _currentIndex;
                      return ChoiceChip(
                        label: Text('${src.name} (${src.quality})'),
                        selected: selected,
                        selectedColor: movieAccent,
                        backgroundColor: movieSurface,
                        labelStyle: TextStyle(
                          color: selected ? movieInk : Colors.white70,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          fontSize: 12.5,
                        ),
                        side: BorderSide(
                          color: selected
                              ? movieAccent
                              : Colors.white.withValues(alpha: 0.12),
                        ),
                        onSelected: (_) => _switchServer(idx),
                      );
                    }),
                  ),
                  const SizedBox(height: 26),
                  PressScale(
                    child: ElevatedButton.icon(
                      onPressed: _launchInBrowser,
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Open in Browser'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: movieAccent,
                        foregroundColor: movieInk,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 14,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final showExternalDesktop =
        _isOtherDesktop || (_isWindows && _winInitFailed);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: _isFullscreen
          ? null
          : AppBar(
              backgroundColor: movieBackground,
              elevation: 0,
              leading: TVFocusWrapper(
                onTap: () => Navigator.pop(context),
                focusColor: movieAccent,
                child: const Icon(Icons.arrow_back, color: Colors.white),
              ),
              title: Text(
                widget.title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              actions: [
                if (_sources.length > 1) _buildServerPill(),
                if (!showExternalDesktop)
                  IconButton(
                    tooltip: 'Reload',
                    icon:
                        const Icon(Icons.refresh_rounded, color: Colors.white),
                    onPressed: _reloadPlayer,
                  ),
                if (_isWindows && !showExternalDesktop)
                  IconButton(
                    tooltip: 'Open in Browser',
                    icon: const Icon(Icons.open_in_new_rounded,
                        color: Colors.white),
                    onPressed: _launchInBrowser,
                  ),
                if (!_isWindows && !_isOtherDesktop)
                  TVFocusWrapper(
                    onTap: _toggleFullscreen,
                    focusColor: movieAccent,
                    child: Padding(
                      padding: const EdgeInsets.all(8.0),
                      child: Icon(
                        _isFullscreen
                            ? Icons.fullscreen_exit
                            : Icons.fullscreen,
                        color: Colors.white,
                      ),
                    ),
                  ),
                const SizedBox(width: 4),
              ],
            ),
      body: showExternalDesktop
          ? _buildExternalDesktopBody()
          : Stack(
              children: [
                if (_isWindows && _winController != null)
                  win_wv.Webview(_winController!)
                else if (_controller != null)
                  WebViewWidget(controller: _controller!),
                if (_isLoading)
                  Container(
                    color: Colors.black54,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(color: movieAccent),
                          const SizedBox(height: 16),
                          Text(
                            'Loading ${_currentSource.name}...',
                            style: const TextStyle(color: Colors.white70),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
