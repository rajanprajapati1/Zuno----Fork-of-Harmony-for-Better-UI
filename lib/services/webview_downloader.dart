import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
// ignore: depend_on_referenced_packages
import 'package:webview_flutter_android/webview_flutter_android.dart';

/// Downloads a YouTube audio stream using an invisible [WebViewController] so
/// YouTube's own mobile web player solves JS challenges and PO tokens on
/// Android, iOS, and macOS without external binaries.
Future<String?> downloadWithWebView(
  BuildContext context,
  String videoId,
  File destination, {
  void Function(int received, int total)? onProgress,
  Duration timeout = const Duration(seconds: 60),
}) async {
  if (!Platform.isAndroid && !Platform.isIOS && !Platform.isMacOS) {
    return null;
  }
  final cleanId =
      videoId.replaceFirst(RegExp(r'^MPED(?=[A-Za-z0-9_-]{11}$)'), '');
  if (!RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(cleanId) || !context.mounted) {
    return null;
  }

  final completer = Completer<String?>();
  final sink = destination.openWrite();
  var received = 0;
  var total = 0;
  var mime = '';
  OverlayEntry? overlay;

  void finish(String? result) {
    if (!completer.isCompleted) {
      completer.complete(result);
    }
  }

  late final WebViewController controller;
  controller = WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..setUserAgent(
      'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36',
    )
    ..addJavaScriptChannel('ZunoDownload', onMessageReceived: (event) {
      final msg = event.message;
      if (msg.startsWith('meta:')) {
        final parts = msg.substring(5).split('|');
        if (parts.isNotEmpty) mime = parts[0];
        if (parts.length > 1) total = int.tryParse(parts[1]) ?? 0;
      } else if (msg.startsWith('chunk:')) {
        try {
          final bytes = base64Decode(msg.substring(6));
          sink.add(bytes);
          received += bytes.length;
          onProgress?.call(received, total);
        } catch (_) {
          finish(null);
        }
      } else if (msg == 'done') {
        finish(received > 0 ? mime : null);
      } else if (msg.startsWith('log:')) {
        debugPrint('[ZunoWebViewDL] ${msg.substring(4)}');
      } else if (msg.startsWith('error:')) {
        debugPrint('[ZunoWebViewDL] $msg');
        finish(null);
      }
    })
    ..setNavigationDelegate(NavigationDelegate(
      onPageFinished: (url) {
        debugPrint('[ZunoWebViewDL] pageFinished: $url');
        unawaited(controller.runJavaScript(_snifferScript));
      },
      onWebResourceError: (error) {
        if (error.isForMainFrame == true) finish(null);
      },
    ));

  if (controller.platform is AndroidWebViewController) {
    await (controller.platform as AndroidWebViewController)
        .setMediaPlaybackRequiresUserGesture(false);
  }
  final overlayState =
      Navigator.maybeOf(context, rootNavigator: true)?.overlay ??
          Overlay.maybeOf(context);
  if (overlayState == null) {
    await sink.close();
    return null;
  }

  overlay = OverlayEntry(
    builder: (_) => Positioned(
      left: 0,
      top: 0,
      width: 220,
      height: 220,
      child: IgnorePointer(
        child: Opacity(
          opacity: 0.01,
          child: WebViewWidget(controller: controller),
        ),
      ),
    ),
  );
  overlayState.insert(overlay);

  final timer = Timer(timeout, () => finish(null));
  try {
    debugPrint('[ZunoWebViewDL] loading embed for $cleanId');
    await controller.loadRequest(
      Uri.https('www.youtube.com', '/embed/$cleanId', {
        'autoplay': '1',
        'playsinline': '1',
        'enablejsapi': '1',
      }),
      headers: const {'Referer': 'https://com.anandnet.zuno'},
    );
    await controller.runJavaScript(_snifferScript);
    final resultMime = await completer.future;
    await sink.flush();
    await sink.close();
    if (resultMime == null ||
        !await destination.exists() ||
        await destination.length() == 0) {
      return null;
    }
    return resultMime.contains('webm') || resultMime.contains('opus')
        ? 'opus'
        : 'm4a';
  } catch (_) {
    await sink.close();
    return null;
  } finally {
    timer.cancel();
    if (overlay.mounted) overlay.remove();
  }
}

const _snifferScript = r'''
(function () {
  if (window.__zunoDlStarted) return;
  window.__zunoDlStarted = true;
  var found = false;

  function cleanAudioUrl(raw) {
    try {
      var u = new URL(raw);
      if (u.hostname.indexOf('googlevideo.com') === -1) return null;
      var mime = u.searchParams.get('mime') || '';
      var itag = u.searchParams.get('itag') || '';
      var isAudio = mime.indexOf('audio/') === 0;
      var isItag18 = itag === '18';
      if (!isAudio && !isItag18) return null;
      var clenParam = parseInt(u.searchParams.get('clen') || '0', 10) || 0;
      u.searchParams.delete('range');
      u.searchParams.delete('rn');
      u.searchParams.delete('rbuf');
      return { url: u.toString(), mime: isAudio ? mime : 'audio/mp4', clen: clenParam };
    } catch (_) {
      return null;
    }
  }

  async function downloadStream(info) {
    if (found) return;
    found = true;
    ZunoDownload.postMessage('log:found ' + info.mime + ' clen=' + info.clen);
    try {
      var res = await fetch(info.url);
      if (res.ok && res.body) {
        var clen = parseInt(res.headers.get('content-length') || '0', 10) || info.clen || 0;
        ZunoDownload.postMessage('meta:' + info.mime + '|' + clen);
        var reader = res.body.getReader();
        while (true) {
          var step = await reader.read();
          if (step.done) break;
          var bytes = step.value;
          var bin = '';
          for (var i = 0; i < bytes.length; i += 0x8000) {
            bin += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000));
          }
          ZunoDownload.postMessage('chunk:' + btoa(bin));
        }
        ZunoDownload.postMessage('done');
        return;
      }
      if (info.clen > 0) {
        ZunoDownload.postMessage('meta:' + info.mime + '|' + info.clen);
        var chunkSize = 512 * 1024;
        for (var start = 0; start < info.clen; start += chunkSize) {
          var end = Math.min(start + chunkSize - 1, info.clen - 1);
          var r2 = await fetch(info.url, { headers: { Range: 'bytes=' + start + '-' + end } });
          if (!r2.ok) {
            ZunoDownload.postMessage('error:range_' + r2.status);
            return;
          }
          var buf = new Uint8Array(await r2.arrayBuffer());
          var bin2 = '';
          for (var j = 0; j < buf.length; j += 0x8000) {
            bin2 += String.fromCharCode.apply(null, buf.subarray(j, j + 0x8000));
          }
          ZunoDownload.postMessage('chunk:' + btoa(bin2));
        }
        ZunoDownload.postMessage('done');
        return;
      }
      ZunoDownload.postMessage('error:status_' + res.status);
    } catch (e) {
      ZunoDownload.postMessage('error:' + e);
    }
  }

  function scanResources() {
    if (found) return;
    var v = document.querySelector('video');
    if (v && v.src) {
      var vInfo = cleanAudioUrl(v.src);
      if (vInfo) { downloadStream(vInfo); return; }
    }
    var entries = performance.getEntriesByType('resource') || [];
    for (var i = 0; i < entries.length; i++) {
      var info = cleanAudioUrl(entries[i].name);
      if (info) { downloadStream(info); return; }
    }
  }

  var origFetch = window.fetch;
  window.fetch = function () {
    var arg = arguments[0];
    var url = typeof arg === 'string' ? arg : (arg && arg.url);
    var info = url && cleanAudioUrl(url);
    if (info) downloadStream(info);
    return origFetch.apply(this, arguments);
  };

  var origOpen = XMLHttpRequest.prototype.open;
  XMLHttpRequest.prototype.open = function (method, url) {
    var info = typeof url === 'string' && cleanAudioUrl(url);
    if (info) downloadStream(info);
    return origOpen.apply(this, arguments);
  };

  var poll = setInterval(function () {
    if (found) { clearInterval(poll); return; }
    var v = document.querySelector('video');
    if (v && v.paused) { v.muted = true; v.play().catch(function () {}); }
    scanResources();
  }, 500);
})();
''';
