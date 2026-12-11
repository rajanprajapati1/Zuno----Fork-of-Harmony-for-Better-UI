import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../widgets/loader.dart';
import '../player_controller.dart';

class _LyricLine {
  final int timeMs;
  final String text;
  const _LyricLine(this.timeMs, this.text);
}

class LyricsWidget extends StatefulWidget {
  final EdgeInsetsGeometry padding;
  const LyricsWidget({super.key, required this.padding});

  @override
  State<LyricsWidget> createState() => _LyricsWidgetState();
}

class _LyricsWidgetState extends State<LyricsWidget> {
  final _scrollController = ScrollController();
  final _itemKeys = <int, GlobalKey>{};
  int _lastActiveIndex = -1;
  String _lastSyncedRaw = '';
  List<_LyricLine> _parsedLines = const [];

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  List<_LyricLine> _parseLrc(String raw) {
    if (raw == _lastSyncedRaw) return _parsedLines;
    _lastSyncedRaw = raw;
    _lastActiveIndex = -1;
    _itemKeys.clear();

    final regex = RegExp(r'\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\]\s*(.*)');
    final out = <_LyricLine>[];
    for (final line in raw.split('\n')) {
      final m = regex.firstMatch(line.trim());
      if (m == null) continue;
      final min = int.tryParse(m.group(1) ?? '0') ?? 0;
      final sec = int.tryParse(m.group(2) ?? '0') ?? 0;
      final fracRaw = m.group(3) ?? '0';
      final ms = fracRaw.length == 1
          ? int.parse(fracRaw) * 100
          : fracRaw.length == 2
              ? int.parse(fracRaw) * 10
              : int.parse(fracRaw.substring(0, 3));
      final text = (m.group(4) ?? '').trim();
      if (text.isEmpty) continue;
      out.add(_LyricLine((min * 60 + sec) * 1000 + ms, text));
    }
    out.sort((a, b) => a.timeMs.compareTo(b.timeMs));
    _parsedLines = out;
    return out;
  }

  int _findActiveIndex(List<_LyricLine> lines, int posMs) {
    var active = -1;
    for (var i = 0; i < lines.length; i++) {
      if (lines[i].timeMs <= posMs + 150) {
        active = i;
      } else {
        break;
      }
    }
    return active;
  }

  void _scrollToActive(int index) {
    if (index < 0 || index == _lastActiveIndex) return;
    _lastActiveIndex = index;
    final key = _itemKeys[index];
    final ctx = key?.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.38,
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final playerController = Get.find<PlayerController>();
    return Obx(() {
      if (playerController.isLyricsLoading.isTrue) {
        return const Center(child: LoadingIndicator());
      }

      final synced = playerController.lyrics['synced']?.toString() ?? '';
      final plain = playerController.lyrics['plainLyrics']?.toString() ?? '';
      final showPlain = playerController.lyricsMode.toInt() == 1 ||
          (synced.isEmpty && plain.isNotEmpty && plain != 'NA');

      if (showPlain) {
        final text = (plain.isEmpty || plain == 'NA')
            ? 'lyricsNotAvailable'.tr
            : plain;
        return SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: widget.padding,
          child: Align(
            alignment: Alignment.topLeft,
            child: SelectableText(
              text,
              textAlign: TextAlign.left,
              style: TextStyle(
                fontSize: 20,
                height: 1.5,
                fontWeight: FontWeight.w600,
                color: playerController.isDesktopLyricsDialogOpen
                    ? Theme.of(context).textTheme.titleMedium?.color
                    : Colors.white.withValues(alpha: 0.88),
              ),
            ),
          ),
        );
      }

      final lines = _parseLrc(synced);
      if (lines.isEmpty) {
        return Center(
          child: Text(
            'syncedLyricsNotAvailable'.tr,
            style: const TextStyle(color: Colors.white70, fontSize: 16),
          ),
        );
      }

      final posMs =
          playerController.progressBarStatus.value.current.inMilliseconds;
      final activeIndex = _findActiveIndex(lines, posMs);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollToActive(activeIndex);
      });

      return ShaderMask(
        shaderCallback: (bounds) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            Colors.white,
            Colors.white,
            Colors.transparent,
          ],
          stops: [0.0, 0.08, 0.88, 1.0],
        ).createShader(bounds),
        blendMode: BlendMode.dstIn,
        child: ListView.builder(
          controller: _scrollController,
          physics: const BouncingScrollPhysics(),
          padding: widget.padding,
          itemCount: lines.length,
          itemBuilder: (context, idx) {
            final line = lines[idx];
            final isActive = idx == activeIndex;
            final key = _itemKeys.putIfAbsent(idx, () => GlobalKey());
            return GestureDetector(
              key: key,
              behavior: HitTestBehavior.opaque,
              onTap: () => playerController
                  .seek(Duration(milliseconds: line.timeMs)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  style: TextStyle(
                    fontSize: isActive ? 22 : 20,
                    height: 1.32,
                    fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
                    color: isActive
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.42),
                  ),
                  child: Text(line.text),
                ),
              ),
            );
          },
        ),
      );
    });
  }
}
