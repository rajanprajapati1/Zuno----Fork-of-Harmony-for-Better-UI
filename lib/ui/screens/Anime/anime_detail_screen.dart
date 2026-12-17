import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:palette_generator/palette_generator.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:zuno/models/anime_models.dart';
import 'package:zuno/ui/screens/Anime/anime_home_controller.dart';
import 'package:zuno/ui/screens/Anime/anime_player_screen.dart';
import 'package:zuno/ui/utils/brand.dart';
import 'package:zuno/ui/widgets/series_showcase.dart';
import 'package:zuno/ui/widgets/movie_theme.dart';

class AnimeDetailScreen extends StatefulWidget {
  final AnimeItem item;

  const AnimeDetailScreen({super.key, required this.item});

  @override
  State<AnimeDetailScreen> createState() => _AnimeDetailScreenState();
}

class _AnimeDetailScreenState extends State<AnimeDetailScreen> {
  late final AnimeHomeController _controller =
      Get.isRegistered<AnimeHomeController>()
          ? Get.find<AnimeHomeController>()
          : Get.put(AnimeHomeController());

  AnimeDetail? _detail;
  bool _loading = true;
  String? _error;
  bool _isDub = false;
  bool _synopsisExpanded = false;
  int _episodeChunkIndex = 0;
  Color _tint = const Color(0xff171717);

  static const int _chunkSize = 50;

  @override
  void initState() {
    super.initState();
    _tintFromArtwork();
    _loadDetails();
  }

  Future<void> _tintFromArtwork() async {
    final artwork = widget.item.coverImage.isNotEmpty
        ? widget.item.coverImage
        : (widget.item.bannerImage ?? '');
    if (artwork.isEmpty) return;
    try {
      final palette = await PaletteGenerator.fromImageProvider(
        CachedNetworkImageProvider(artwork),
        size: const Size(48, 72),
        maximumColorCount: 8,
      );
      final color =
          palette.darkMutedColor?.color ?? palette.dominantColor?.color;
      if (mounted && color != null) {
        setState(() {
          _tint = Color.alphaBlend(const Color(0xC2070709), color);
        });
      }
    } catch (_) {}
  }

  Future<void> _loadDetails() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final isMal = widget.item.source == 'jikan';
      final detail = await _controller.animeService.fetchAnimeDetails(
        widget.item.id,
        isMalId: isMal,
      );
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load anime details: $e';
        _loading = false;
      });
    }
  }

  List<AnimeEpisode> get _episodes {
    final eps = _detail?.episodeList ?? const <AnimeEpisode>[];
    if (eps.isNotEmpty) return eps;
    final count = _detail?.episodes ?? widget.item.episodes ?? 0;
    if (count <= 0) return const [];
    return List.generate(
      count,
      (i) => AnimeEpisode(
        id: '${widget.item.id}_ep_${i + 1}',
        number: i + 1,
        title: 'Episode ${i + 1}',
      ),
    );
  }

  void _openPlayer({required int episodeIndex, String? localFilePath}) {
    final item = _detail?.item ?? widget.item;
    final episodes = _episodes.isNotEmpty
        ? _episodes
        : [
            AnimeEpisode(
              id: '${item.id}_ep_1',
              number: 1,
              title: 'Episode 1',
            ),
          ];
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AnimePlayerScreen(
          anime: item,
          episodes: episodes,
          initialEpisodeIndex: episodeIndex.clamp(0, episodes.length - 1),
          initialIsDub: _isDub,
          localFilePath: localFilePath,
        ),
      ),
    );
  }

  String _formatAiringCountdown(AnimeAiringSchedule schedule) {
    final seconds = schedule.timeUntilAiring;
    if (seconds <= 0) return 'EP ${schedule.episode} airing soon';
    final d = seconds ~/ 86400;
    final h = (seconds % 86400) ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    if (d > 0) return 'EP ${schedule.episode} in ${d}d ${h}h';
    if (h > 0) return 'EP ${schedule.episode} in ${h}h ${m}m';
    return 'EP ${schedule.episode} in ${m}m';
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 MB';
    final mb = bytes / (1024 * 1024);
    if (mb < 1024) return '${mb.toStringAsFixed(1)} MB';
    return '${(mb / 1024).toStringAsFixed(2)} GB';
  }

  @override
  Widget build(BuildContext context) {
    final item = _detail?.item ?? widget.item;
    final backdrop = item.bannerImage?.isNotEmpty == true
        ? item.bannerImage!
        : item.coverImage;
    final poster = item.coverImage;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: movieBackground,
        body: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: ClampingScrollPhysics(),
          ),
          slivers: [
            SliverToBoxAdapter(
              child: _buildHero(context, item, backdrop, poster),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding:
                    const EdgeInsets.fromLTRB(movieGutter, 16, movieGutter, 36),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildPrimaryActions(item),
                    const SizedBox(height: 18),
                    if (item.description?.isNotEmpty == true) ...[
                      _buildSynopsis(item.description!),
                      const SizedBox(height: 18),
                    ],
                    _buildMetadataCard(item),
                    const SizedBox(height: 22),
                    _buildEpisodesHeader(),
                    const SizedBox(height: 12),
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 32),
                        child: Center(
                          child: CircularProgressIndicator(color: animeAccent),
                        ),
                      )
                    else if (_error != null && _episodes.isEmpty)
                      _buildErrorBox()
                    else if (_episodes.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Center(
                          child: Text(
                            'No episodes listed yet.',
                            style: TextStyle(color: movieMuted),
                          ),
                        ),
                      )
                    else
                      _buildEpisodeList(item),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHero(
    BuildContext context,
    AnimeItem item,
    String backdrop,
    String poster,
  ) {
    final facts = [
      if (item.averageScore != null)
        '★ ${(item.averageScore! / 10).toStringAsFixed(1)}',
      if (item.format != null) item.format!,
      if (item.seasonYear != null) '${item.seasonYear}',
      if (item.episodes != null) '${item.episodes} episodes',
    ].join('  ·  ');
    final subtitle = item.genres.take(3).join('  ·  ');
    return SeriesDetailArtwork(
        style: SeriesStyle.anime,
        tint: _tint,
        poster: poster,
        banner: backdrop,
        title: item.title,
        subtitle: subtitle,
        facts: facts,
        action: Obx(() {
          final saved = _controller.isInWatchlist(item.id);
          return SeriesButton(
              saved ? Icons.check_rounded : Icons.add_rounded,
              saved ? 'Remove from watchlist' : 'Add to watchlist',
              () => _controller.toggleWatchlist(item),
              color: saved ? animeAccent : Colors.white);
        }));
  }

  Widget _buildPrimaryActions(AnimeItem item) {
    return Obx(() {
      final history = _controller.historyEntryFor(item.id);
      final resumeEp = history?.episodeNumber ?? 1;
      final resumeIndex = (_episodes.isNotEmpty)
          ? _episodes
              .indexWhere((e) => e.number == resumeEp)
              .clamp(0, _episodes.length - 1)
          : 0;
      final playLabel = history != null ? 'Resume EP $resumeEp' : 'Play E1';

      return Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: () => _openPlayer(episodeIndex: resumeIndex),
              icon: const Icon(Icons.play_arrow_rounded, size: 24),
              label: Text(
                playLabel,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: kInk,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: const StadiumBorder(),
              ),
            ),
          ),
          if (_detail?.trailerUrl != null) ...[
            const SizedBox(width: 10),
            OutlinedButton.icon(
              onPressed: () async {
                final uri = Uri.tryParse(_detail!.trailerUrl!);
                if (uri != null) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              },
              icon: const Icon(Icons.ondemand_video_rounded, size: 20),
              label: const Text('Trailer'),
              style: OutlinedButton.styleFrom(
                foregroundColor: movieInk,
                side: const BorderSide(color: movieOutline),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                shape: const StadiumBorder(),
              ),
            ),
          ],
        ],
      );
    });
  }

  Widget _buildSynopsis(String text) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          text,
          maxLines: _synopsisExpanded ? null : 4,
          overflow:
              _synopsisExpanded ? TextOverflow.visible : TextOverflow.ellipsis,
          style: GoogleFonts.plusJakartaSans(
            color: movieInk.withValues(alpha: 0.85),
            fontSize: 13.5,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 4),
        GestureDetector(
          onTap: () => setState(() => _synopsisExpanded = !_synopsisExpanded),
          child: Text(
            _synopsisExpanded ? 'Show less' : 'Read more',
            style: const TextStyle(
              color: animeAccent,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMetadataCard(AnimeItem item) {
    final studios = _detail?.studios ?? const <String>[];
    final nextAiring = _detail?.nextAiringEpisode;
    final duration = _detail?.durationMinutes;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: movieSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: movieOutline),
      ),
      child: Column(
        children: [
          if (studios.isNotEmpty) _infoRow('Studio', studios.join(', ')),
          if (item.status != null)
            _infoRow('Status', item.status!.replaceAll('_', ' ')),
          if (duration != null) _infoRow('Duration', '$duration min / ep'),
          if (item.season != null || item.seasonYear != null)
            _infoRow(
              'Season',
              [
                if (item.season != null) item.season,
                if (item.seasonYear != null) '${item.seasonYear}',
              ].join(' '),
            ),
          if (nextAiring != null)
            _infoRow(
              'Next Airing',
              _formatAiringCountdown(nextAiring),
              valueColor: animeAccent,
            ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: const TextStyle(color: movieMuted, fontSize: 13),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                color: valueColor ?? movieInk,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEpisodesHeader() {
    return Row(
      children: [
        Expanded(
          child: Text(
            'Episodes${_episodes.isNotEmpty ? ' (${_episodes.length})' : ''}',
            style: movieSectionTitle(size: 20),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: movieSurface,
            borderRadius: BorderRadius.circular(100),
            border: Border.all(color: movieOutline),
          ),
          padding: const EdgeInsets.all(3),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _audioChip('SUB', !_isDub, () => setState(() => _isDub = false)),
              _audioChip('DUB', _isDub, () => setState(() => _isDub = true)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _audioChip(String label, bool selected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? animeAccent : Colors.transparent,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? kInk : movieMuted,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _buildErrorBox() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: movieSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: movieOutline),
      ),
      child: Column(
        children: [
          Text(_error!, style: const TextStyle(color: movieMuted)),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _loadDetails,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Retry'),
            style: FilledButton.styleFrom(
              backgroundColor: animeAccent,
              foregroundColor: kInk,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEpisodeList(AnimeItem item) {
    final all = _episodes;
    final chunkCount = (all.length / _chunkSize).ceil();
    final safeChunk = _episodeChunkIndex.clamp(0, chunkCount - 1);
    final start = safeChunk * _chunkSize;
    final end = (start + _chunkSize).clamp(0, all.length);
    final visible = all.sublist(start, end);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (chunkCount > 1) ...[
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: chunkCount,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, idx) {
                final s = idx * _chunkSize + 1;
                final e = ((idx + 1) * _chunkSize).clamp(1, all.length);
                final selected = idx == safeChunk;
                return ChoiceChip(
                  label: Text('$s–$e'),
                  selected: selected,
                  onSelected: (_) => setState(() => _episodeChunkIndex = idx),
                  selectedColor: animeAccent,
                  backgroundColor: movieSurface,
                  labelStyle: TextStyle(
                    color: selected ? kInk : movieInk,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  side: BorderSide(
                    color: selected ? animeAccent : movieOutline,
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
        ],
        for (var i = 0; i < visible.length; i++)
          _buildEpisodeTile(item, visible[i], start + i),
      ],
    );
  }

  Widget _buildEpisodeTile(
    AnimeItem item,
    AnimeEpisode ep,
    int absoluteIndex,
  ) {
    return Obx(() {
      final task = _controller.getDownloadTask(
        item.id,
        ep.number,
        isDub: _isDub,
      );
      final isCompleted = task?.status == AnimeDownloadStatus.completed &&
          File(task!.savePath).existsSync();
      final isDownloading = task?.status == AnimeDownloadStatus.downloading ||
          task?.status == AnimeDownloadStatus.queued;

      return Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: movieSurface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: movieOutline),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _openPlayer(
            episodeIndex: absoluteIndex,
            localFilePath: isCompleted ? task.savePath : null,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: moviePanel,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${ep.number}',
                    style: const TextStyle(
                      color: movieInk,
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
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              ep.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: movieInk,
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          if (ep.isFiller)
                            Container(
                              margin: const EdgeInsets.only(left: 8),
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
                      if (isDownloading && task != null) ...[
                        const SizedBox(height: 6),
                        LinearProgressIndicator(
                          value: task.totalBytes > 0 ? task.progress : null,
                          backgroundColor: Colors.white12,
                          color: animeAccent,
                          minHeight: 3,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          task.totalBytes > 0
                              ? '${(task.progress * 100).toStringAsFixed(0)}% · ${_formatBytes(task.receivedBytes)}'
                              : 'Preparing download...',
                          style:
                              const TextStyle(color: animeAccent, fontSize: 11),
                        ),
                      ] else if (task?.status == AnimeDownloadStatus.failed)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(
                            task?.error ?? 'Download failed',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.redAccent, fontSize: 11),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (isDownloading && task != null)
                  IconButton(
                    tooltip: 'Cancel download',
                    icon: const Icon(Icons.close_rounded, color: movieMuted),
                    onPressed: () => _controller.cancelDownload(task.id),
                  )
                else if (isCompleted)
                  IconButton(
                    tooltip: 'Downloaded (tap to play offline)',
                    icon: const Icon(Icons.download_done_rounded,
                        color: animeAccent),
                    onPressed: () => _openPlayer(
                      episodeIndex: absoluteIndex,
                      localFilePath: task.savePath,
                    ),
                  )
                else
                  IconButton(
                    tooltip: 'Download episode',
                    icon:
                        const Icon(Icons.download_outlined, color: movieMuted),
                    onPressed: () => _controller.downloadEpisode(
                      anime: item,
                      episode: ep,
                      isDub: _isDub,
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    });
  }
}
