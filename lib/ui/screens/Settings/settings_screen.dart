import 'package:flutter/material.dart';
import 'package:zuno/services/session_guard.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:share_plus/share_plus.dart';
import 'package:zuno/utils/lang_mapping.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../utils/brand.dart';
import '../../widgets/common_dialog_widget.dart';
import '../../widgets/cust_switch.dart';
import '../../widgets/export_file_dialog.dart';
import '../../widgets/backup_dialog.dart';
import '../../widgets/restore_dialog.dart';
import '../Home/home_screen_controller.dart';
import '../Library/library_controller.dart';
import '../../widgets/snackbar.dart';
import 'package:zuno/ui/widgets/link_piped.dart';
import 'package:zuno/services/music_service.dart';
import 'package:zuno/ui/player/player_controller.dart';
import 'package:zuno/ui/utils/theme_controller.dart';
import 'settings_screen_controller.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, this.isBottomNavActive = false});
  final bool isBottomNavActive;

  @override
  Widget build(BuildContext context) {
    final settingsController = Get.find<SettingsScreenController>();
    final isDesktop = GetPlatform.isDesktop;
    final topPad = isBottomNavActive
        ? MediaQuery.of(context).padding.top + 8
        : (isDesktop ? 28.0 : MediaQuery.of(context).padding.top + 12);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.fromLTRB(20, topPad, 20, 160),
        children: [
          // Top bar: soft circular back button + centered "Settings"
          SizedBox(
            height: 44,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(100),
                    onTap: () {
                      if (Navigator.of(context).canPop()) {
                        Navigator.of(context).pop();
                      } else if (Get.isRegistered<HomeScreenController>()) {
                        final home = Get.find<HomeScreenController>();
                        if (isBottomNavActive) {
                          home.onBottonBarTabSelected(0);
                        } else {
                          home.onSideBarTabSelected(0);
                        }
                      }
                    },
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.chevron_left_rounded,
                        size: 22,
                      ),
                    ),
                  ),
                ),
                Text(
                  "settings".tr,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.2,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Upper minimal category rows
          Obx(() {
            final quality = settingsController.streamingQuality.value ==
                    AudioQuality.High
                ? "high".tr
                : "low".tr;
            return _MinimalSettingRow(
              icon: Icons.headphones_outlined,
              title: "music&Playback".tr,
              inlineValue: quality,
              onTap: () => _openCategorySheet(
                context,
                "music&Playback".tr,
                _buildPlaybackItems(context, settingsController, isDesktop),
              ),
            );
          }),
          Obx(() {
            final code = settingsController.discoverContentType.value;
            final label = code == "QP"
                ? "quickpicks".tr
                : code == "TMV"
                    ? "topmusicvideos".tr
                    : code == "TR"
                        ? "trending".tr
                        : "basedOnLast".tr;
            return _MinimalSettingRow(
              icon: Icons.article_outlined,
              title: "content".tr,
              inlineValue: label,
              onTap: () => _openCategorySheet(
                context,
                "content".tr,
                _buildContentItems(context, settingsController),
              ),
            );
          }),
          Obx(() {
            final fmt = settingsController.downloadingFormat.value == "m4a"
                ? "M4A"
                : "Opus";
            return _MinimalSettingRow(
              icon: Icons.download_outlined,
              title: "download".tr,
              inlineValue: fmt,
              onTap: () => _openCategorySheet(
                context,
                "download".tr,
                _buildDownloadItems(context, settingsController, isDesktop),
              ),
            );
          }),
          Obx(() {
            final t = settingsController.themeModetype.value;
            final modeLabel = t == ThemeType.dark
                ? "dark".tr
                : t == ThemeType.light
                    ? "light".tr
                    : t == ThemeType.dynamic
                        ? "dynamic".tr
                        : "systemDefault".tr;
            return _MinimalSettingRow(
              icon: Icons.dark_mode_outlined,
              title: "Appearance",
              inlineValue: modeLabel,
              onTap: () => _openCategorySheet(
                context,
                "Appearance",
                _buildAppearanceItems(context, settingsController),
              ),
            );
          }),
          _MinimalSettingRow(
            icon: Icons.cloud_sync_outlined,
            title: "${"backup".tr} & ${"restore".tr}",
            onTap: () => _openCategorySheet(
              context,
              "${"backup".tr} & ${"restore".tr}",
              _buildBackupItems(context, settingsController),
            ),
          ),
          _MinimalSettingRow(
            icon: Icons.movie_outlined,
            title: "Switch to Movies & TV",
            inlineValue: "Films & TV",
            onTap: () {
              Hive.box('AppPrefs').put('appMode', 'movies');
              Get.offAllNamed('/');
            },
          ),

          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Divider(
              height: 1,
              thickness: 0.6,
              color: Colors.white.withValues(alpha: 0.10),
            ),
          ),

          // Lower clean text-only rows
          Obx(() => settingsController.isNewVersionAvailable.value
              ? _MinimalTextRow(
                  title: "newVersionAvailable".tr,
                  color: kAccent,
                  onTap: () => launchUrl(
                    Uri.parse(
                      'https://github.com/rajanprajapati1/Zuno----Fork-of-Harmony-for-Better-UI/releases/latest',
                    ),
                    mode: LaunchMode.externalApplication,
                  ),
                )
              : const SizedBox.shrink()),
          _MinimalTextRow(
            title: "github".tr,
            onTap: () => launchUrl(
              Uri.parse(
                  'https://github.com/rajanprajapati1/Zuno----Fork-of-Harmony-for-Better-UI'),
              mode: LaunchMode.externalApplication,
            ),
          ),
          _MinimalTextRow(
            title: "Share this app",
            onTap: () => Share.share(
              'Check out Zuno: https://github.com/rajanprajapati1/Zuno----Fork-of-Harmony-for-Better-UI',
            ),
          ),
          _MinimalTextRow(
            title: "Log out",
            onTap: SessionGuard.confirmLogout,
          ),

          const SizedBox(height: 18),
          Text(
            "Version ${settingsController.currentVersion}",
            style: TextStyle(
              fontSize: 13,
              color: Colors.white.withValues(alpha: 0.45),
            ),
          ),
        ],
      ),
    );
  }

  void _openCategorySheet(
    BuildContext context,
    String title,
    List<Widget> children,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.72,
        minChildSize: 0.4,
        maxChildSize: 0.92,
        builder: (_, scrollController) => Container(
          decoration: const BoxDecoration(
            color: kSheetSurface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              Divider(
                height: 1,
                thickness: 0.6,
                color: Colors.white.withValues(alpha: 0.08),
              ),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 32),
                  children: children,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildAppearanceItems(
      BuildContext context, SettingsScreenController settingsController) {
    return [
      ListTile(
        title: Text("themeMode".tr),
        subtitle: Obx(() => Text(
              settingsController.themeModetype.value == ThemeType.dynamic
                  ? "dynamic".tr
                  : settingsController.themeModetype.value == ThemeType.system
                      ? "systemDefault".tr
                      : settingsController.themeModetype.value ==
                              ThemeType.dark
                          ? "dark".tr
                          : "light".tr,
            )),
        onTap: () => showDialog(
            context: context, builder: (_) => const ThemeSelectorDialog()),
      ),
      ListTile(
        title: Text("language".tr),
        subtitle: Text("languageDes".tr),
        trailing: Obx(() => DropdownButton(
              value: settingsController.currentAppLanguageCode.value,
              underline: const SizedBox.shrink(),
              items: langMap.entries
                  .map((lang) => DropdownMenuItem(
                        value: lang.key,
                        child: Text(lang.value),
                      ))
                  .toList(),
              onChanged: settingsController.setAppLanguage,
            )),
      ),
      ListTile(
        title: Text("playerUi".tr),
        subtitle: Text("playerUiDes".tr),
        trailing: Obx(() => DropdownButton(
              value: settingsController.playerUi.value,
              underline: const SizedBox.shrink(),
              items: [
                DropdownMenuItem(value: 0, child: Text("standard".tr)),
                DropdownMenuItem(value: 1, child: Text("gesture".tr)),
              ],
              onChanged: settingsController.setPlayerUi,
            )),
      ),
      if (!GetPlatform.isDesktop)
        ListTile(
          title: Text("enableBottomNav".tr),
          subtitle: Text("enableBottomNavDes".tr),
          trailing: Obx(() => CustSwitch(
              value: settingsController.isBottomNavBarEnabled.value,
              onChanged: settingsController.enableBottomNavBar)),
        ),
      ListTile(
        title: Text("disableTransitionAnimation".tr),
        subtitle: Text("disableTransitionAnimationDes".tr),
        trailing: Obx(() => CustSwitch(
            value: settingsController.isTransitionAnimationDisabled.value,
            onChanged: settingsController.disableTransitionAnimation)),
      ),
      ListTile(
        title: Text("enableSlidableAction".tr),
        subtitle: Text("enableSlidableActionDes".tr),
        trailing: Obx(() => CustSwitch(
            value: settingsController.slidableActionEnabled.isTrue,
            onChanged: settingsController.toggleSlidableAction)),
      ),
    ];
  }

  List<Widget> _buildContentItems(
      BuildContext context, SettingsScreenController settingsController) {
    return [
      ListTile(
        title: Text("setDiscoverContent".tr),
        subtitle: Obx(() => Text(
              settingsController.discoverContentType.value == "QP"
                  ? "quickpicks".tr
                  : settingsController.discoverContentType.value == "TMV"
                      ? "topmusicvideos".tr
                      : settingsController.discoverContentType.value == "TR"
                          ? "trending".tr
                          : "basedOnLast".tr,
            )),
        onTap: () => showDialog(
            context: context,
            builder: (_) => const DiscoverContentSelectorDialog()),
      ),
      ListTile(
        title: Text("homeContentCount".tr),
        subtitle: Text("homeContentCountDes".tr),
        trailing: Obx(() => DropdownButton(
              value: ([3, 5, 7, 9, 10, 11]
                      .contains(settingsController.noOfHomeScreenContent.value))
                  ? settingsController.noOfHomeScreenContent.value
                  : 3,
              underline: const SizedBox.shrink(),
              items: const [3, 5, 7, 9, 10, 11]
                  .map((v) => DropdownMenuItem(value: v, child: Text("$v")))
                  .toList(),
              onChanged: settingsController.setContentNumber,
            )),
      ),
      ListTile(
        title: Text("cacheHomeScreenData".tr),
        subtitle: Text("cacheHomeScreenDataDes".tr),
        trailing: Obx(() => CustSwitch(
            value: settingsController.cacheHomeScreenData.value,
            onChanged: settingsController.toggleCacheHomeScreenData)),
      ),
      ListTile(
        title: Text("Piped".tr),
        subtitle: Text("linkPipedDes".tr),
        trailing: Obx(() => CustSwitch(
              value: settingsController.isLinkedWithPiped.value,
              onChanged: (val) {
                if (val) {
                  showDialog(
                    context: context,
                    builder: (_) => const LinkPiped(),
                  );
                } else {
                  settingsController.unlinkPiped();
                }
              },
            )),
      ),
      Obx(() => settingsController.isLinkedWithPiped.isTrue
          ? ListTile(
              title: Text("resetblacklistedplaylist".tr),
              subtitle: Text("resetblacklistedplaylistDes".tr),
              onTap: () {
                Get.find<LibraryPlaylistsController>()
                    .resetBlacklistedPlaylist();
                ScaffoldMessenger.of(context).showSnackBar(snackbar(
                    context, "resetblacklistedplaylistDes".tr,
                    size: SanckBarSize.BIG));
              },
            )
          : const SizedBox.shrink()),
      ListTile(
        title: Text("clearImgCache".tr),
        subtitle: Text("clearImgCacheDes".tr),
        onTap: () {
          settingsController.clearImagesCache().then((_) =>
              ScaffoldMessenger.of(context).showSnackBar(snackbar(
                  context, "clearImgCacheAlert".tr,
                  size: SanckBarSize.BIG)));
        },
      ),
    ];
  }

  List<Widget> _buildPlaybackItems(BuildContext context,
      SettingsScreenController settingsController, bool isDesktop) {
    return [
      ListTile(
        title: Text("streamingQuality".tr),
        subtitle: Text("streamingQualityDes".tr),
        trailing: Obx(() => DropdownButton(
              value: settingsController.streamingQuality.value,
              underline: const SizedBox.shrink(),
              items: [
                DropdownMenuItem(value: AudioQuality.Low, child: Text("low".tr)),
                DropdownMenuItem(
                    value: AudioQuality.High, child: Text("high".tr)),
              ],
              onChanged: settingsController.setStreamingQuality,
            )),
      ),
      ListTile(
        title: Text("loudnessNormalization".tr),
        subtitle: Text("loudnessNormalizationDes".tr),
        trailing: Obx(() => CustSwitch(
            value: settingsController.loudnessNormalizationEnabled.value,
            onChanged: settingsController.toggleLoudnessNormalization)),
      ),
      ListTile(
        title: Text("cacheSongs".tr),
        subtitle: Text("cacheSongsDes".tr),
        trailing: Obx(() => CustSwitch(
            value: settingsController.cacheSongs.value,
            onChanged: settingsController.toggleCachingSongsValue)),
      ),
      if (!isDesktop)
        ListTile(
          title: Text("skipSilence".tr),
          subtitle: Text("skipSilenceDes".tr),
          trailing: Obx(() => CustSwitch(
              value: settingsController.skipSilenceEnabled.value,
              onChanged: settingsController.toggleSkipSilence)),
        ),
      if (GetPlatform.isAndroid)
        ListTile(
          title: Text("backgroundPlay".tr),
          subtitle: Text("backgroundPlayDes".tr),
          trailing: Obx(() => CustSwitch(
              value: settingsController.backgroundPlayEnabled.value,
              onChanged: settingsController.toggleBackgroundPlay)),
        ),
      ListTile(
        title: Text("keepScreenOnWhilePlaying".tr),
        subtitle: Text("keepScreenOnWhilePlayingDes".tr),
        trailing: Obx(() => CustSwitch(
            value: settingsController.keepScreenAwake.value,
            onChanged: settingsController.toggleKeepScreenAwake)),
      ),
      ListTile(
        title: Text("restoreLastPlaybackSession".tr),
        subtitle: Text("restoreLastPlaybackSessionDes".tr),
        trailing: Obx(() => CustSwitch(
            value: settingsController.restorePlaybackSession.value,
            onChanged: settingsController.toggleRestorePlaybackSession)),
      ),
      ListTile(
        title: Text("autoOpenPlayer".tr),
        subtitle: Text("autoOpenPlayerDes".tr),
        trailing: Obx(() => CustSwitch(
            value: settingsController.autoOpenPlayer.value,
            onChanged: settingsController.toggleAutoOpenPlayer)),
      ),
      if (GetPlatform.isAndroid)
        ListTile(
          title: Text("equalizer".tr),
          subtitle: Text("equalizerDes".tr),
          onTap: () => Get.find<PlayerController>().openEqualizer(),
        ),
      if (GetPlatform.isAndroid)
        ListTile(
          title: Text("stopMusicOnTaskClear".tr),
          subtitle: Text("stopMusicOnTaskClearDes".tr),
          trailing: Obx(() => CustSwitch(
              value: settingsController.stopPlyabackOnSwipeAway.value,
              onChanged: settingsController.toggleStopPlyabackOnSwipeAway)),
        ),
      if (GetPlatform.isAndroid)
        ListTile(
          title: Text("ignoreBatOpt".tr),
          subtitle: Obx(() => Text(
              "${"status".tr}: ${settingsController.isIgnoringBatteryOptimizations.isTrue ? "enabled".tr : "disabled".tr}")),
          onTap: () => settingsController.enableIgnoringBatteryOptimizations(),
        ),
    ];
  }

  List<Widget> _buildDownloadItems(BuildContext context,
      SettingsScreenController settingsController, bool isDesktop) {
    return [
      ListTile(
        title: Text("autoDownFavSong".tr),
        subtitle: Text("autoDownFavSongDes".tr),
        trailing: Obx(() => CustSwitch(
            value: settingsController.autoDownloadFavoriteSongEnabled.value,
            onChanged: settingsController.toggleAutoDownloadFavoriteSong)),
      ),
      ListTile(
        title: Text("downloadingFormat".tr),
        subtitle: Text("downloadingFormatDes".tr),
        trailing: Obx(() => DropdownButton(
              value: settingsController.downloadingFormat.value,
              underline: const SizedBox.shrink(),
              items: const [
                DropdownMenuItem(value: "opus", child: Text("Opus")),
                DropdownMenuItem(value: "m4a", child: Text("M4A")),
              ],
              onChanged: settingsController.changeDownloadingFormat,
            )),
      ),
      ListTile(
        title: Text("downloadLocation".tr),
        subtitle: Obx(() => Text(settingsController.isCurrentPathsupportDownDir
            ? "In App storage"
            : settingsController.downloadLocationPath.value)),
        trailing: IconButton(
          icon: const Icon(Icons.restore_rounded),
          onPressed: settingsController.resetDownloadLocation,
        ),
        onTap: settingsController.setDownloadLocation,
      ),
      ListTile(
        title: const Text("Ask where to save"),
        subtitle: const Text("Choose a folder for each manual download"),
        trailing: Obx(() => CustSwitch(
            value: settingsController.askDownloadLocation.value,
            onChanged: settingsController.toggleAskDownloadLocation)),
      ),
      if (!isDesktop)
        ListTile(
          title: Text("exportDowloadedFiles".tr),
          subtitle: Text("exportDowloadedFilesDes".tr),
          onTap: () => showDialog(
            context: context,
            builder: (_) => const ExportFileDialog(),
          ),
        ),
      if (!isDesktop)
        ListTile(
          title: Text("exportedFileLocation".tr),
          subtitle: Obx(() => Text(settingsController.exportLocationPath.value)),
          onTap: settingsController.setExportedLocation,
        ),
    ];
  }

  List<Widget> _buildBackupItems(
      BuildContext context, SettingsScreenController settingsController) {
    return [
      ListTile(
        leading: const Icon(Icons.backup_outlined),
        title: Text("backupAppData".tr),
        subtitle: Text("backupSettingsAndPlaylistsDes".tr),
        onTap: () =>
            showDialog(context: context, builder: (_) => const BackupDialog()),
      ),
      ListTile(
        leading: const Icon(Icons.restore_page_outlined),
        title: Text("restoreAppData".tr),
        subtitle: Text("restoreSettingsAndPlaylistsDes".tr),
        onTap: () =>
            showDialog(context: context, builder: (_) => const RestoreDialog()),
      ),
      ListTile(
        leading: const Icon(Icons.restart_alt_rounded),
        title: Text("resetToDefault".tr),
        subtitle: Text("resetToDefaultDes".tr),
        onTap: () {
          settingsController.resetAppSettingsToDefault().then((_) =>
              ScaffoldMessenger.of(context).showSnackBar(snackbar(
                  context, "resetToDefault".tr,
                  size: SanckBarSize.BIG)));
        },
      ),
    ];
  }
}

class _MinimalSettingRow extends StatelessWidget {
  const _MinimalSettingRow({
    required this.icon,
    required this.title,
    this.inlineValue,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String? inlineValue;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
        child: Row(
          children: [
            Icon(
              icon,
              size: 22,
              color: Colors.white.withValues(alpha: 0.85),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: title,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (inlineValue != null && inlineValue!.isNotEmpty)
                      TextSpan(
                        text: '  ·  $inlineValue',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w400,
                          color: Colors.white.withValues(alpha: 0.45),
                        ),
                      ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 22,
              color: Colors.white.withValues(alpha: 0.55),
            ),
          ],
        ),
      ),
    );
  }
}

class _MinimalTextRow extends StatelessWidget {
  const _MinimalTextRow({
    required this.title,
    required this.onTap,
    this.color,
  });

  final String title;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        child: Text(
          title,
          style: TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w500,
            color: color ?? Colors.white.withValues(alpha: 0.9),
          ),
        ),
      ),
    );
  }
}

class ThemeSelectorDialog extends StatelessWidget {
  const ThemeSelectorDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final settingsController = Get.find<SettingsScreenController>();
    return CommonDialog(
      child: Container(
        height: 300,
        padding: const EdgeInsets.only(top: 30, left: 5, right: 30, bottom: 10),
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.only(left: 20.0, bottom: 5),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                "themeMode".tr,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
          ),
          radioWidget(
            label: "dynamic".tr,
            controller: settingsController,
            value: ThemeType.dynamic,
          ),
          radioWidget(
              label: "systemDefault".tr,
              controller: settingsController,
              value: ThemeType.system),
          radioWidget(
              label: "dark".tr,
              controller: settingsController,
              value: ThemeType.dark),
          radioWidget(
              label: "light".tr,
              controller: settingsController,
              value: ThemeType.light),
          Align(
              alignment: Alignment.centerRight,
              child: InkWell(
                child: Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: Text("cancel".tr),
                ),
                onTap: () => Navigator.of(context).pop(),
              ))
        ]),
      ),
    );
  }
}

class DiscoverContentSelectorDialog extends StatelessWidget {
  const DiscoverContentSelectorDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final settingsController = Get.find<SettingsScreenController>();
    return CommonDialog(
      child: Container(
        height: 300,
        padding: const EdgeInsets.only(top: 30, left: 5, right: 30, bottom: 10),
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.only(left: 20.0, bottom: 5),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                "setDiscoverContent".tr,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
          ),
          SizedBox(
            height: 180,
            child: SingleChildScrollView(
              child: Column(
                children: [
                  radioWidget(
                      label: "quickpicks".tr,
                      controller: settingsController,
                      value: "QP"),
                  radioWidget(
                      label: "topmusicvideos".tr,
                      controller: settingsController,
                      value: "TMV"),
                  radioWidget(
                      label: "trending".tr,
                      controller: settingsController,
                      value: "TR"),
                  radioWidget(
                      label: "basedOnLast".tr,
                      controller: settingsController,
                      value: "BOLI"),
                ],
              ),
            ),
          ),
          const Expanded(child: SizedBox()),
          Align(
              alignment: Alignment.centerRight,
              child: InkWell(
                child: Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: Text("cancel".tr),
                ),
                onTap: () => Navigator.of(context).pop(),
              ))
        ]),
      ),
    );
  }
}

Widget radioWidget(
    {required String label,
    required SettingsScreenController controller,
    required value}) {
  return Obx(() => ListTile(
        visualDensity: const VisualDensity(vertical: -4),
        onTap: () {
          if (value.runtimeType == ThemeType) {
            controller.onThemeChange(value);
          } else {
            controller.onContentChange(value);
            Navigator.of(Get.context!).pop();
          }
        },
        leading: Radio(
            value: value,
            groupValue: value.runtimeType == ThemeType
                ? controller.themeModetype.value
                : controller.discoverContentType.value,
            onChanged: value.runtimeType == ThemeType
                ? controller.onThemeChange
                : controller.onContentChange),
        title: Text(label),
      ));
}
