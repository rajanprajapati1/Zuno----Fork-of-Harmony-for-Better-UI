import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

enum YoutubeEmbedResult { ended, closed, unavailable }

/// Hosts YouTube's own visible player for the requested video.
class YoutubeEmbed {
  static const _linux = MethodChannel('zuno/youtube_player');
  static YoutubeEmbed? _activeLinuxPlayer;
  WebViewController? _webView;
  bool _ready = false;
  bool _shouldPlay = true;
  double? _seekSeconds;
  num? _volume;

  Future<void> _playerReady() async {
    _ready = true;
    if (_volume != null) await run('setVolume', _volume);
    if (_seekSeconds != null) await run('seekTo', _seekSeconds);
    await run(_shouldPlay ? 'playVideo' : 'pauseVideo');
  }

  OverlayEntry? _overlay;
  Completer<YoutubeEmbedResult>? _completer;

  Future<YoutubeEmbedResult> open(
    BuildContext context,
    String videoId, {
    required ValueChanged<bool> onPlaying,
    required ValueChanged<Duration> onPosition,
    ValueChanged<Duration>? onDuration,
    required double volume,
  }) async {
    final origin = Platform.isLinux
        ? 'https://com.example.harmonymusic'
        : 'https://com.anandnet.zuno';
    final html = _playerPage(videoId, origin, volume);
    try {
      if (Platform.isLinux) {
        _activeLinuxPlayer = this;
        _linux.setMethodCallHandler((call) async {
          if (call.method == 'ready') await _playerReady();
          if (call.method == 'position' && call.arguments is int) {
            onPosition(Duration(milliseconds: call.arguments as int));
          }
          if (call.method == 'duration' && call.arguments is int) {
            onDuration?.call(Duration(milliseconds: call.arguments as int));
          }
          if (call.method == 'playing') onPlaying(call.arguments == true);
        });
        try {
          final result = await _linux.invokeMethod<String>('open', {
            'html': html,
            'origin': origin,
          });
          return switch (result) {
            'ended' => YoutubeEmbedResult.ended,
            'closed' => YoutubeEmbedResult.closed,
            _ => YoutubeEmbedResult.unavailable,
          };
        } finally {
          if (identical(_activeLinuxPlayer, this)) {
            _activeLinuxPlayer = null;
            _linux.setMethodCallHandler(null);
          }
        }
      }
      if (!Platform.isAndroid && !Platform.isIOS && !Platform.isMacOS) {
        return YoutubeEmbedResult.unavailable;
      }

      final controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.black)
        ..setNavigationDelegate(NavigationDelegate(
          onWebResourceError: (error) {
            if (error.isForMainFrame == true) {
              _finish(YoutubeEmbedResult.unavailable);
            }
          },
        ))
        ..addJavaScriptChannel('ZunoYouTube', onMessageReceived: (event) {
          if (event.message.startsWith('position:')) {
            final ms = int.tryParse(event.message.substring(9));
            if (ms != null && ms >= 0) onPosition(Duration(milliseconds: ms));
            return;
          }
          if (event.message.startsWith('duration:')) {
            final ms = int.tryParse(event.message.substring(9));
            if (ms != null && ms > 0) {
              onDuration?.call(Duration(milliseconds: ms));
            }
            return;
          }
          switch (event.message) {
            case 'ready':
              unawaited(_playerReady());
              break;
            case 'playing':
              onPlaying(true);
              break;
            case 'paused':
              onPlaying(false);
              break;
            case 'ended':
              _finish(YoutubeEmbedResult.ended);
              break;
            case 'error':
              _finish(YoutubeEmbedResult.unavailable);
              break;
          }
        });
      if (!context.mounted) return YoutubeEmbedResult.closed;
      _webView = controller;
      final completer = Completer<YoutubeEmbedResult>();
      _completer = completer;
      final entry = OverlayEntry(
        builder: (_) => Positioned(
          left: 0,
          top: 0,
          width: 220,
          height: 220,
          child: IgnorePointer(
            child: Opacity(
              opacity: 0.0,
              child: WebViewWidget(controller: controller),
            ),
          ),
        ),
      );
      _overlay = entry;
      Overlay.of(context, rootOverlay: true).insert(entry);
      unawaited(controller.loadHtmlString(html, baseUrl: origin).catchError(
            (Object error) => _finish(YoutubeEmbedResult.unavailable),
          ));
      return await completer.future;
    } catch (_) {
      return YoutubeEmbedResult.unavailable;
    } finally {
      _overlay?.remove();
      _overlay = null;
      _completer = null;
      _webView = null;
    }
  }

  void _finish(YoutubeEmbedResult result) {
    _overlay?.remove();
    _overlay = null;
    final completer = _completer;
    if (completer != null && !completer.isCompleted) {
      completer.complete(result);
    }
  }

  Future<void> close() async {
    if (Platform.isLinux) {
      if (!identical(_activeLinuxPlayer, this)) return;
      try {
        await _linux.invokeMethod<void>('close');
      } on MissingPluginException {
        // The Linux build may not include WebKitGTK.
      }
    } else {
      _finish(YoutubeEmbedResult.closed);
    }
  }

  Future<void> run(String method, [num? argument]) async {
    if (method == 'playVideo' || method == 'pauseVideo') {
      _shouldPlay = method == 'playVideo';
    } else if (method == 'seekTo') {
      _seekSeconds = argument?.toDouble();
    } else if (method == 'setVolume') {
      _volume = argument;
    }
    if (!_ready) return;
    final script =
        'window.zunoCommand?.(${jsonEncode(method)}, ${jsonEncode(argument)});';
    if (Platform.isLinux) {
      if (identical(_activeLinuxPlayer, this)) {
        await _linux.invokeMethod<void>('run', script);
      }
    } else {
      await _webView?.runJavaScript(script);
    }
  }

  String _playerPage(String videoId, String origin, double volume) => '''
<!doctype html>
<html>
<head>
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="referrer" content="strict-origin-when-cross-origin">
<style>
html, body { margin: 0; width: 100%; height: 100%; background: #000; }
#player { display: block; width: 100%; height: 100%; border: 0; }
</style>
</head>
<body>
<div id="player"></div>
<script>
function send(event) {
  if (window.ZunoYouTube) window.ZunoYouTube.postMessage(event);
  else window.webkit.messageHandlers.zunoYouTube.postMessage(event);
}

function position() {
  const ms = Math.round(window.player.getCurrentTime() * 1000);
  if (Number.isFinite(ms) && ms >= 0) send('position:' + ms);
}
function duration() {
  const ms = Math.round((window.player.getDuration() || 0) * 1000);
  if (Number.isFinite(ms) && ms > 0) send('duration:' + ms);
}
window.zunoCommand = function(method, arg) {
  if (method === 'seekTo') window.player.seekTo(arg, true);
  else window.player[method](arg);
};
const readyTimeout = setTimeout(function () { send('error'); }, 20000);
function onYouTubeIframeAPIReady() {
  window.player = new YT.Player('player', {
    videoId: ${jsonEncode(videoId)},
    playerVars: { playsinline: 1, origin: ${jsonEncode(origin)} },
    events: {
      onReady: function (event) {
        clearTimeout(readyTimeout);
        event.target.setVolume(${volume.clamp(0, 100)});
        duration();
        send('ready');
        setInterval(function () {
          if (event.target.getPlayerState() === YT.PlayerState.PLAYING) position();
        }, 1000);
      },
      onStateChange: function (event) {
        if (event.data === YT.PlayerState.PLAYING) { duration(); position(); send('playing'); }
        if (event.data === YT.PlayerState.PAUSED) { position(); send('paused'); }
        if (event.data === YT.PlayerState.ENDED) send('ended');
      },
      onError: function () { send('error'); }
    }
  });
}
</script>
<script src="https://www.youtube.com/iframe_api" onerror="send('error')"></script>
</body>
</html>
''';
}
