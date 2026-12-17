import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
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
        _categories = [
          if (!widget.sportsOnly) 'sports',
          for (final category in categories)
            if (category.toLowerCase() != 'sports') category,
        ];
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
              channel.categories.any((category) =>
                  category.toLowerCase() == _selectedCategory?.toLowerCase()));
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
              padding:
                  const EdgeInsets.fromLTRB(movieGutter, 4, movieGutter, 10),
              child: Container(
                decoration: BoxDecoration(
                  color: movieSurface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: movieInk.withValues(alpha: 0.10),
                  ),
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: _filterChannels,
                  cursorColor: movieAccent,
                  style: GoogleFonts.plusJakartaSans(
                    color: movieInk,
                    fontSize: 14.5,
                  ),
                  decoration: InputDecoration(
                    hintText: widget.sportsOnly
                        ? 'Search sports channels…'
                        : 'Search live channels…',
                    hintStyle: GoogleFonts.plusJakartaSans(
                      color: movieInk.withValues(alpha: 0.42),
                    ),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: movieInk.withValues(alpha: 0.55),
                      size: 20,
                    ),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              _searchController.clear();
                              _filterChannels('');
                            },
                            icon: Icon(
                              Icons.close_rounded,
                              color: movieInk.withValues(alpha: 0.55),
                              size: 18,
                            ),
                          )
                        : null,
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
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding:
                      const EdgeInsets.symmetric(horizontal: movieGutter - 4),
                  children: [
                    _buildCategoryChip('All', _selectedCategory == null,
                        () => _selectCategory(null)),
                    ..._categories.map(
                      (cat) => _buildCategoryChip(
                        cat.toLowerCase() == 'sports'
                            ? 'Live Sport'
                            : _formatCategory(cat),
                        _selectedCategory == cat,
                        () => _selectCategory(cat),
                      ),
                    ),
                  ],
                ),
              ),
            if (!_isLoading && _filteredChannels.isNotEmpty)
              Padding(
                padding:
                    const EdgeInsets.fromLTRB(movieGutter, 12, movieGutter, 6),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE53935).withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(100),
                        border: Border.all(
                          color:
                              const Color(0xFFE53935).withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: Color(0xFFFF5252),
                              shape: BoxShape.circle,
                            ),
                          )
                              .animate(onPlay: (c) => c.repeat(reverse: true))
                              .scale(
                                begin: const Offset(0.85, 0.85),
                                end: const Offset(1.3, 1.3),
                                duration: const Duration(milliseconds: 850),
                              ),
                          const SizedBox(width: 5),
                          Text(
                            'LIVE',
                            style: GoogleFonts.plusJakartaSans(
                              color: movieInk,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${_filteredChannels.length} channels',
                      style: GoogleFonts.plusJakartaSans(
                        color: movieInk.withValues(alpha: 0.6),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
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
                              color: movieInk.withValues(alpha: 0.5),
                              fontSize: 15,
                            ),
                          ),
                        )
                      : GridView.builder(
                          padding: EdgeInsets.fromLTRB(
                            movieGutter,
                            6,
                            movieGutter,
                            movieScrollClearance(context),
                          ),
                          gridDelegate:
                              const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 175,
                            childAspectRatio: 0.94,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                          ),
                          itemCount: _filteredChannels.length,
                          itemBuilder: (context, index) =>
                              _buildChannelCard(_filteredChannels[index])
                                  .appear(index: index < 12 ? index : 12),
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
                color:
                    isSelected ? movieAccent : movieInk.withValues(alpha: 0.1),
              ),
            ),
            child: Center(
              child: Text(
                label,
                style: GoogleFonts.plusJakartaSans(
                  color: isSelected
                      ? Colors.black
                      : movieInk.withValues(alpha: 0.65),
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

  String _formatCategory(String raw) {
    if (raw.isEmpty) return raw;
    return raw[0].toUpperCase() + raw.substring(1);
  }

  Widget _buildChannelCard(TvChannel channel) {
    final categoryLabel = channel.categories.isNotEmpty
        ? _formatCategory(channel.categories.first)
        : 'Live';

    return TVFocusWrapper(
      onTap: () => _playChannel(channel),
      borderRadius: BorderRadius.circular(16),
      scaleFactor: 1.05,
      child: PressScale(
        child: Container(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [movieSurface, moviePanel],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: movieInk.withValues(alpha: 0.09),
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                top: 10,
                right: 10,
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF5252),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFFF5252).withValues(alpha: 0.55),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (channel.logo != null && channel.logo!.isNotEmpty)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: CachedNetworkImage(
                          imageUrl: channel.logo!,
                          width: 54,
                          height: 54,
                          fit: BoxFit.contain,
                          errorWidget: (_, __, ___) =>
                              _ChannelMonogram(name: channel.name),
                        ),
                      )
                    else
                      _ChannelMonogram(name: channel.name),
                    const SizedBox(height: 10),
                    Text(
                      channel.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        color: movieInk,
                        fontSize: 12.5,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      categoryLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        color: movieInk.withValues(alpha: 0.45),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChannelMonogram extends StatelessWidget {
  const _ChannelMonogram({required this.name});

  final String name;

  static const _palette = [
    Color(0xFF5E60CE),
    Color(0xFF00B4D8),
    Color(0xFFE53935),
    Color(0xFFFB8C00),
    Color(0xFF43A047),
    Color(0xFF8E24AA),
  ];

  String get _initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    final list = parts.toList();
    if (list.isEmpty) return 'TV';
    if (list.length == 1) {
      return list.first
          .substring(0, list.first.length.clamp(1, 2))
          .toUpperCase();
    }
    return (list[0][0] + list[1][0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final tint = _palette[name.hashCode.abs() % _palette.length];
    return Container(
      width: 54,
      height: 54,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            tint.withValues(alpha: 0.34),
            tint.withValues(alpha: 0.14),
          ],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tint.withValues(alpha: 0.45)),
      ),
      child: Center(
        child: Text(
          _initials,
          style: GoogleFonts.plusJakartaSans(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
          ),
        ),
      ),
    );
  }
}
