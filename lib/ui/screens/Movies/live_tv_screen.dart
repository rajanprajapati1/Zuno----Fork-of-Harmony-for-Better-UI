import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:zuno/models/tv_show.dart';
import 'package:zuno/services/iptv_service.dart';
import 'package:zuno/ui/screens/Movies/video_player_screen.dart';
import 'package:zuno/ui/widgets/motion.dart';
import 'package:zuno/ui/widgets/movie_theme.dart';
import 'package:zuno/ui/widgets/tv_focus_wrapper.dart';

class LiveTvScreen extends StatefulWidget {
  const LiveTvScreen({super.key, this.sportsOnly = false});

  final bool sportsOnly;

  @override
  State<LiveTvScreen> createState() => _LiveTvScreenState();
}

class _LiveTvScreenState extends State<LiveTvScreen> {
  final IptvService _iptvService = Get.find<IptvService>();
  List<TvChannel> _channels = [];
  List<TvChannel> _filteredChannels = [];
  List<String> _categories = [];
  String? _selectedCategory;
  bool _isLoading = true;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadChannels();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadChannels() async {
    try {
      final catalog = await _iptvService.getIndianChannels();
      final channels = widget.sportsOnly
          ? catalog
              .where((channel) => channel.categories.any(
                    (category) => category.toLowerCase() == 'sports',
                  ))
              .toList()
          : catalog;
      final categories =
          widget.sportsOnly ? <String>[] : await _iptvService.getCategories();
      if (!mounted) return;
      setState(() {
        _channels = channels;
        _filteredChannels = _matchingChannels(_searchController.text);
        _categories = categories;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  List<TvChannel> _matchingChannels(String query) {
    final search = query.trim().toLowerCase();
    return _channels.where((channel) {
      return channel.name.toLowerCase().contains(search) &&
          (_selectedCategory == null ||
              channel.categories.contains(_selectedCategory));
    }).toList();
  }

  void _filterChannels(String query) {
    setState(() => _filteredChannels = _matchingChannels(query));
  }

  void _selectCategory(String? category) {
    setState(() {
      _selectedCategory = category;
      _filteredChannels = _matchingChannels(_searchController.text);
    });
  }

  Future<void> _playChannel(TvChannel channel) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: CircularProgressIndicator(color: movieAccent),
      ),
    );

    final streamUrl = await _iptvService.getStreamUrl(channel.id);
    if (!mounted) return;
    Navigator.pop(context); // dismiss loading

    if (streamUrl != null) {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => VideoPlayerScreen(
          title: channel.name,
          embedUrl: streamUrl,
        ),
      ));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No stream available for ${channel.name}'),
          backgroundColor: movieAccentDeep,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: movieBackground,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Search bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Container(
                decoration: BoxDecoration(
                  color: movieSurface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: _filterChannels,
                  cursorColor: movieAccent,
                  style: GoogleFonts.plusJakartaSans(
                    color: Colors.white,
                    fontSize: 15,
                  ),
                  decoration: InputDecoration(
                    hintText: widget.sportsOnly
                        ? 'Search sports channels…'
                        : 'Search channels…',
                    hintStyle: GoogleFonts.plusJakartaSans(
                      color: Colors.white.withValues(alpha: 0.4),
                    ),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: Colors.white.withValues(alpha: 0.55),
                    ),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 13),
                  ),
                ),
              ),
            ),

            // Category chips
            if (_categories.isNotEmpty)
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    _buildCategoryChip('All', _selectedCategory == null,
                        () => _selectCategory(null)),
                    ..._categories.map(
                      (cat) => _buildCategoryChip(
                        cat,
                        _selectedCategory == cat,
                        () => _selectCategory(cat),
                      ),
                    ),
                  ],
                ),
              ),
            if (!_isLoading && _filteredChannels.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                child: Text(
                  '${_filteredChannels.length} channels',
                  style: const TextStyle(color: movieMuted, fontSize: 13),
                ),
              ),

            // Channel grid
            Expanded(
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(color: movieAccent),
                    )
                  : _filteredChannels.isEmpty
                      ? Center(
                          child: Text(
                            widget.sportsOnly
                                ? 'No sports channels found'
                                : 'No channels found',
                            style: GoogleFonts.plusJakartaSans(
                              color: Colors.white.withValues(alpha: 0.5),
                              fontSize: 15,
                            ),
                          ),
                        )
                      : GridView.builder(
                          padding: EdgeInsets.fromLTRB(
                              16, 8, 16, movieScrollClearance(context)),
                          gridDelegate:
                              const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 160,
                            childAspectRatio: 1.0,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                          ),
                          itemCount: _filteredChannels.length,
                          itemBuilder: (context, index) =>
                              _buildChannelCard(_filteredChannels[index]),
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryChip(String label, bool isSelected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: TVFocusWrapper(
        onTap: onTap,
        borderRadius: BorderRadius.circular(100),
        child: PressScale(
          child: AnimatedContainer(
            duration: Motion.fast,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: isSelected ? movieAccent : movieSurface,
              borderRadius: BorderRadius.circular(100),
              border: Border.all(
                color: isSelected
                    ? movieAccent
                    : Colors.white.withValues(alpha: 0.1),
              ),
            ),
            child: Center(
              child: Text(
                label,
                style: GoogleFonts.plusJakartaSans(
                  color: isSelected
                      ? movieInk
                      : Colors.white.withValues(alpha: 0.65),
                  fontSize: 12.5,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildChannelCard(TvChannel channel) {
    return TVFocusWrapper(
      onTap: () => _playChannel(channel),
      borderRadius: BorderRadius.circular(14),
      scaleFactor: 1.06,
      child: PressScale(
        child: Container(
          decoration: BoxDecoration(
            color: movieSurface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.08),
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Channel logo
              if (channel.logo != null && channel.logo!.isNotEmpty)
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: CachedNetworkImage(
                    imageUrl: channel.logo!,
                    width: 60,
                    height: 60,
                    fit: BoxFit.contain,
                    errorWidget: (_, __, ___) => Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.tv_rounded,
                          color: Colors.white38, size: 30),
                    ),
                  ),
                )
              else
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.tv_rounded,
                      color: Colors.white38, size: 30),
                ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  channel.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
