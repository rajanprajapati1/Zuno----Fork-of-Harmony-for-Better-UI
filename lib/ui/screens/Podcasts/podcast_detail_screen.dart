import 'package:flutter/services.dart';
import 'podcast_glass.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:share_plus/share_plus.dart';
import 'package:zuno/models/podcast.dart';
import 'package:zuno/services/podcast_service.dart';
import 'package:zuno/ui/screens/Podcasts/podcast_player_screen.dart';
import 'package:zuno/ui/utils/brand.dart';

class PodcastDetailScreen extends StatefulWidget {
  const PodcastDetailScreen({super.key, required this.show});
  final PodcastShow show;

  @override
  State<PodcastDetailScreen> createState() => _PodcastDetailScreenState();
}

class _PodcastDetailScreenState extends State<PodcastDetailScreen> {
  final _service = Get.find<PodcastService>();
  bool _loading = true;
  String? _error;
  bool _newestFirst = true;
  List<PodcastEpisode> _episodes = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final eps = await _service.fetchFeedEpisodes(widget.show);
      if (!mounted) return;
      setState(() {
        _episodes = eps;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to load episodes';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final show = widget.show;
    final list = _newestFirst ? _episodes : _episodes.reversed.toList();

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
                    child: PodcastGlassButton(Icons.chevron_left_rounded,
                        'Back', () => Navigator.of(context).pop()))),
            actions: [
              Padding(
                  padding: const EdgeInsets.only(right: 18),
                  child: Builder(
                      builder: (ctx) => PodcastGlassButton(
                              Icons.ios_share_rounded, 'Share podcast', () {
                            final box = ctx.findRenderObject() as RenderBox;
                            Share.share('${show.title} by ${show.author}',
                                sharePositionOrigin:
                                    box.localToGlobal(Offset.zero) & box.size);
                          })))
            ],
          ),
          body: ListView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 60),
            children: [
              // Google Podcasts flat clean header
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            show.title,
                            style: const TextStyle(
                              fontSize: 23,
                              fontWeight: FontWeight.w700,
                              color: kInk,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            show.author,
                            style: TextStyle(
                              fontSize: 14.5,
                              color: kInk.withValues(alpha: 0.65),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: show.artworkUrl != null
                          ? CachedNetworkImage(
                              imageUrl: show.artworkUrl!,
                              width: 84,
                              height: 84,
                              fit: BoxFit.cover,
                            )
                          : Container(
                              width: 84,
                              height: 84,
                              color: Colors.black12,
                              child: const Icon(Icons.podcasts_rounded,
                                  color: kAccent, size: 32),
                            ),
                    ),
                  ],
                ),
              ),

              // Subscribe pill row
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Obx(() {
                      final sub = _service.isSubscribed(show.id);
                      return OutlinedButton.icon(
                        onPressed: () => _service.toggleSubscribe(show),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: sub ? Colors.white70 : kAccent,
                          foregroundColor: sub ? kAccentDeep : kInk,
                          side: const BorderSide(color: Colors.black12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(100),
                          ),
                        ),
                        icon: Icon(
                            sub ? Icons.check_rounded : Icons.add_rounded,
                            size: 18),
                        label: Text(sub ? 'Subscribed' : 'Subscribe'),
                      );
                    }),
                  ],
                ),
              ),

              if (show.description != null && show.description!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                  child: Text(
                    show.description!,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.5,
                      color: kInk.withValues(alpha: 0.68),
                    ),
                  ),
                ),

              Divider(
                height: 1,
                thickness: 0.8,
                color: kInk.withValues(alpha: 0.10),
              ),

              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Available episodes (${_episodes.length})',
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: kInk,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: _newestFirst ? 'Newest first' : 'Oldest first',
                      icon: const Icon(Icons.swap_vert_rounded,
                          color: Colors.black87, size: 22),
                      onPressed: () =>
                          setState(() => _newestFirst = !_newestFirst),
                    ),
                  ],
                ),
              ),

              if (_loading)
                const Padding(
                  padding: EdgeInsets.only(top: 48),
                  child:
                      Center(child: CircularProgressIndicator(color: kAccent)),
                )
              else if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: Center(
                    child: Column(
                      children: [
                        Text(_error!,
                            style: const TextStyle(color: Colors.black87)),
                        const SizedBox(height: 10),
                        ElevatedButton(
                            onPressed: _load, child: const Text('Retry')),
                      ],
                    ),
                  ),
                )
              else
                for (final ep in list) ...[
                  InkWell(
                    onTap: () => Get.to(() => PodcastPlayerScreen(episode: ep)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (ep.publishedAt != null &&
                              ep.publishedAt!.isNotEmpty)
                            Text(
                              ep.publishedAt!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: kInk.withValues(alpha: 0.55),
                              ),
                            ),
                          const SizedBox(height: 4),
                          Text(
                            ep.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w600,
                              color: kInk,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Container(
                                height: 32,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 12),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(17),
                                  color: kAccent,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.play_arrow_rounded,
                                        color: kInk, size: 18),
                                    const SizedBox(width: 4),
                                    Text(
                                      ep.durationText?.isNotEmpty == true
                                          ? ep.durationText!
                                          : 'Play',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: kInk,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  Divider(
                    height: 1,
                    thickness: 0.6,
                    color: kInk.withValues(alpha: 0.08),
                  ),
                ],
            ],
          ),
        ));
  }
}
