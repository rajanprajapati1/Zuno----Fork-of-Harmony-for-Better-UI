import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:zuno/models/album.dart';
import 'package:zuno/models/artist.dart';
import 'package:zuno/models/playlist.dart';
import 'package:zuno/models/quick_picks.dart';
import 'package:zuno/services/music_service.dart';
import 'package:zuno/ui/navigator.dart';
import 'package:zuno/ui/utils/brand.dart';
import 'package:zuno/ui/widgets/content_list_widget.dart';
import 'package:zuno/ui/widgets/quickpickswidget.dart';
import 'package:zuno/ui/widgets/shimmer_widgets/home_shimmer.dart';

/// Shared helper converting a YouTube Music parsed section map
/// (`{'title': String, 'contents': List}`) into Zuno's existing shelf widgets.
Widget buildExploreSectionWidget(Map<String, dynamic> section) {
  final title = (section['title'] ?? '').toString();
  final raw = section['contents'];
  if (raw is! List || raw.isEmpty) return const SizedBox.shrink();

  final first = raw.first;
  if (first is MediaItem) {
    final songs = raw.whereType<MediaItem>().toList();
    return QuickPicksWidget(content: QuickPicks(songs, title: title));
  }
  if (first is Album) {
    final albums = raw.whereType<Album>().toList();
    return ContentListWidget(
      content: AlbumContent(title: title, albumList: albums),
    );
  }
  if (first is Playlist) {
    final playlists = raw.whereType<Playlist>().toList();
    return ContentListWidget(
      content: PlaylistContent(title: title, playlistList: playlists),
    );
  }
  if (first is Artist) {
    final artists = raw.whereType<Artist>().toList();
    return ContentListWidget(
      content: ArtistContent(artists, title: title),
    );
  }
  return const SizedBox.shrink();
}

class ExploreController extends GetxController {
  final MusicServices _music = Get.find<MusicServices>();

  final activeTab = 0.obs; // 0: Explore, 1: Charts, 2: Moods & Genres
  final isLoadingExplore = false.obs;
  final isLoadingCharts = false.obs;
  final isLoadingMoods = false.obs;

  final exploreError = RxnString();
  final chartsError = RxnString();
  final moodsError = RxnString();

  final exploreButtons = <Map<String, dynamic>>[].obs;
  final exploreSections = <Map<String, dynamic>>[].obs;

  final chartCountries = <Map<String, dynamic>>[].obs;
  final selectedCountryCode = 'ZZ'.obs;
  final chartSections = <Map<String, dynamic>>[].obs;

  final moodCategories = <Map<String, dynamic>>[].obs;

  static const List<Map<String, String>> defaultCountries = [
    {'title': 'Global', 'code': 'ZZ'},
    {'title': 'India', 'code': 'IN'},
    {'title': 'United States', 'code': 'US'},
    {'title': 'United Kingdom', 'code': 'GB'},
    {'title': 'Japan', 'code': 'JP'},
    {'title': 'South Korea', 'code': 'KR'},
    {'title': 'Canada', 'code': 'CA'},
    {'title': 'Australia', 'code': 'AU'},
    {'title': 'Germany', 'code': 'DE'},
    {'title': 'France', 'code': 'FR'},
    {'title': 'Brazil', 'code': 'BR'},
  ];

  @override
  void onInit() {
    super.onInit();
    loadExplore();
  }

  void selectTab(int index) {
    activeTab.value = index;
    if (index == 0 && exploreSections.isEmpty && !isLoadingExplore.value) {
      loadExplore();
    } else if (index == 1 && chartSections.isEmpty && !isLoadingCharts.value) {
      loadCharts(countryCode: selectedCountryCode.value);
    } else if (index == 2 && moodCategories.isEmpty && !isLoadingMoods.value) {
      loadMoods();
    }
  }

  Future<void> loadExplore() async {
    isLoadingExplore.value = true;
    exploreError.value = null;
    try {
      final res = await _music.getExplore();
      exploreButtons.assignAll(
          List<Map<String, dynamic>>.from(res['buttons'] ?? const []));
      exploreSections.assignAll(
          List<Map<String, dynamic>>.from(res['sections'] ?? const []));
    } catch (e) {
      exploreError.value = 'Failed to load Explore';
    } finally {
      isLoadingExplore.value = false;
    }
  }

  Future<void> loadCharts({String? countryCode}) async {
    isLoadingCharts.value = true;
    chartsError.value = null;
    final code = countryCode ?? selectedCountryCode.value;
    selectedCountryCode.value = code;
    try {
      final res = await _music.getExploreCharts(
        countryCode: code == 'ZZ' ? null : code,
      );
      final parsedCountries =
          List<Map<String, dynamic>>.from(res['countries'] ?? const []);
      if (parsedCountries.isNotEmpty) {
        chartCountries.assignAll(parsedCountries);
      } else if (chartCountries.isEmpty) {
        chartCountries.assignAll(defaultCountries);
      }
      chartSections.assignAll(
          List<Map<String, dynamic>>.from(res['sections'] ?? const []));
    } catch (e) {
      chartsError.value = 'Failed to load Charts';
    } finally {
      isLoadingCharts.value = false;
    }
  }

  Future<void> loadMoods() async {
    isLoadingMoods.value = true;
    moodsError.value = null;
    try {
      final res = await _music.getMoodsAndGenres();
      moodCategories.assignAll(res);
    } catch (e) {
      moodsError.value = 'Failed to load Moods & Genres';
    } finally {
      isLoadingMoods.value = false;
    }
  }
}

class ExploreScreen extends StatelessWidget {
  const ExploreScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  Widget build(BuildContext context) {
    final controller = Get.isRegistered<ExploreController>()
        ? Get.find<ExploreController>()
        : Get.put(ExploreController());
    if (controller.activeTab.value != initialTab && initialTab != 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        controller.selectTab(initialTab);
      });
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text('Explore', style: TextStyle(fontWeight: FontWeight.w700)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () {
            final nested = Get.nestedKey(ScreenNavigationSetup.id)?.currentState;
            if (nested != null && nested.canPop()) {
              nested.pop();
            } else {
              Get.back();
            }
          },
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Obx(() {
              final tab = controller.activeTab.value;
              return Row(
                children: [
                  _TabChip(
                    label: 'New Releases',
                    icon: Icons.new_releases_rounded,
                    selected: tab == 0,
                    onTap: () => controller.selectTab(0),
                  ),
                  const SizedBox(width: 8),
                  _TabChip(
                    label: 'Charts',
                    icon: Icons.trending_up_rounded,
                    selected: tab == 1,
                    onTap: () => controller.selectTab(1),
                  ),
                  const SizedBox(width: 8),
                  _TabChip(
                    label: 'Moods & Genres',
                    icon: Icons.palette_rounded,
                    selected: tab == 2,
                    onTap: () => controller.selectTab(2),
                  ),
                ],
              );
            }),
          ),
          Expanded(
            child: Obx(() {
              switch (controller.activeTab.value) {
                case 1:
                  return _ChartsBody(controller: controller);
                case 2:
                  return _MoodsBody(controller: controller);
                default:
                  return _ExploreBody(controller: controller);
              }
            }),
          ),
        ],
      ),
    );
  }
}

class _TabChip extends StatelessWidget {
  const _TabChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final activeColor = kAccent;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          decoration: BoxDecoration(
            color: selected
                ? activeColor.withValues(alpha: 0.2)
                : Theme.of(context).cardColor.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: selected
                  ? activeColor
                  : Colors.white.withValues(alpha: 0.1),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon,
                  size: 16,
                  color: selected
                      ? activeColor
                      : Theme.of(context).iconTheme.color),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? activeColor : null,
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

class _ExploreBody extends StatelessWidget {
  const _ExploreBody({required this.controller});
  final ExploreController controller;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      if (controller.isLoadingExplore.value &&
          controller.exploreSections.isEmpty) {
        return const SingleChildScrollView(child: HomeShimmer());
      }
      if (controller.exploreError.value != null &&
          controller.exploreSections.isEmpty) {
        return _ErrorRetry(
          message: controller.exploreError.value!,
          onRetry: controller.loadExplore,
        );
      }
      return RefreshIndicator(
        onRefresh: controller.loadExplore,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 180),
          children: [
            if (controller.exploreButtons.isNotEmpty) ...[
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: controller.exploreButtons.map((btn) {
                  final title = btn['title'].toString();
                  final browseId = btn['browseId'].toString();
                  final params = btn['params']?.toString();
                  return ActionChip(
                    avatar: Icon(
                      browseId.contains('charts')
                          ? Icons.bar_chart_rounded
                          : browseId.contains('moods')
                              ? Icons.mood_rounded
                              : Icons.album_rounded,
                      size: 18,
                    ),
                    label: Text(title),
                    onPressed: () {
                      if (browseId.contains('charts')) {
                        controller.selectTab(1);
                      } else if (browseId.contains('moods')) {
                        controller.selectTab(2);
                      } else {
                        Get.toNamed(
                          ScreenNavigationSetup.browseSectionScreen,
                          id: ScreenNavigationSetup.id,
                          arguments: {
                            'title': title,
                            'browseId': browseId,
                            'params': params,
                          },
                        );
                      }
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),
            ],
            ...controller.exploreSections.map(buildExploreSectionWidget),
          ],
        ),
      );
    });
  }
}

class _ChartsBody extends StatelessWidget {
  const _ChartsBody({required this.controller});
  final ExploreController controller;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final rawCountries = controller.chartCountries.isNotEmpty
          ? controller.chartCountries.toList()
          : List<Map<String, dynamic>>.from(
              ExploreController.defaultCountries);
      final seenCodes = <String>{};
      final List<Map<String, dynamic>> countries = [];
      for (final c in rawCountries) {
        final code = c['code']?.toString();
        if (code != null && code.isNotEmpty && seenCodes.add(code)) {
          countries.add(c);
        }
      }
      final currentCode = controller.selectedCountryCode.value;
      final dropdownValue = countries.any((c) => c['code'] == currentCode)
          ? currentCode
          : (countries.isNotEmpty ? countries.first['code'].toString() : null);
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                const Icon(Icons.public_rounded, size: 18),
                const SizedBox(width: 8),
                const Text('Region:',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      value: dropdownValue,
                      items: countries
                          .map((c) => DropdownMenuItem<String>(
                                value: c['code'].toString(),
                                child: Text(
                                  c['title'].toString(),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ))
                          .toList(),
                      onChanged: (code) {
                        if (code != null) {
                          controller.loadCharts(countryCode: code);
                        }
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Builder(builder: (context) {
              if (controller.isLoadingCharts.value) {
                return const SingleChildScrollView(child: HomeShimmer());
              }
              if (controller.chartsError.value != null &&
                  controller.chartSections.isEmpty) {
                return _ErrorRetry(
                  message: controller.chartsError.value!,
                  onRetry: () => controller.loadCharts(),
                );
              }
              return RefreshIndicator(
                onRefresh: () => controller.loadCharts(),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 180),
                  children: controller.chartSections
                      .map(buildExploreSectionWidget)
                      .toList(),
                ),
              );
            }),
          ),
        ],
      );
    });
  }
}

class _MoodsBody extends StatelessWidget {
  const _MoodsBody({required this.controller});
  final ExploreController controller;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      if (controller.isLoadingMoods.value &&
          controller.moodCategories.isEmpty) {
        return const SingleChildScrollView(child: HomeShimmer());
      }
      if (controller.moodsError.value != null &&
          controller.moodCategories.isEmpty) {
        return _ErrorRetry(
          message: controller.moodsError.value!,
          onRetry: controller.loadMoods,
        );
      }
      return RefreshIndicator(
        onRefresh: controller.loadMoods,
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 180),
          itemCount: controller.moodCategories.length,
          itemBuilder: (context, catIdx) {
            final category = controller.moodCategories[catIdx];
            final items = List<Map<String, dynamic>>.from(
                category['items'] ?? const []);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    category['title'].toString(),
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 200,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 2.8,
                  ),
                  itemCount: items.length,
                  itemBuilder: (context, idx) {
                    final item = items[idx];
                    final rawColor = item['color'];
                    final stripeColor = rawColor is int
                        ? Color(rawColor | 0xFF000000)
                        : kAccent;
                    return InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () {
                        Get.toNamed(
                          ScreenNavigationSetup.browseSectionScreen,
                          id: ScreenNavigationSetup.id,
                          arguments: {
                            'title': item['title'],
                            'browseId': item['browseId'],
                            'params': item['params'],
                          },
                        );
                      },
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .cardColor
                                .withValues(alpha: 0.7),
                            border: Border(
                              left: BorderSide(color: stripeColor, width: 5),
                            ),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          alignment: Alignment.centerLeft,
                          child: Text(
                            item['title'].toString(),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 16),
              ],
            );
          },
        ),
      );
    });
  }
}

class BrowseSectionScreen extends StatefulWidget {
  const BrowseSectionScreen({
    super.key,
    required this.title,
    required this.browseId,
    this.params,
  });

  final String title;
  final String browseId;
  final String? params;

  @override
  State<BrowseSectionScreen> createState() => _BrowseSectionScreenState();
}

class _BrowseSectionScreenState extends State<BrowseSectionScreen> {
  final _music = Get.find<MusicServices>();
  bool _loading = true;
  String? _error;
  String? _resolvedTitle;
  List<Map<String, dynamic>> _sections = [];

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
      final res =
          await _music.getBrowseSection(widget.browseId, params: widget.params);
      if (!mounted) return;
      setState(() {
        _resolvedTitle = res['title']?.toString();
        _sections =
            List<Map<String, dynamic>>.from(res['sections'] ?? const []);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load section';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          _resolvedTitle ?? widget.title,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () {
            final nested = Get.nestedKey(ScreenNavigationSetup.id)?.currentState;
            if (nested != null && nested.canPop()) {
              nested.pop();
            } else {
              Get.back();
            }
          },
        ),
      ),
      body: _loading
          ? const SingleChildScrollView(child: HomeShimmer())
          : _error != null
              ? _ErrorRetry(message: _error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 180),
                    children:
                        _sections.map(buildExploreSectionWidget).toList(),
                  ),
                ),
    );
  }
}

class _ErrorRetry extends StatelessWidget {
  const _ErrorRetry({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          ElevatedButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}
