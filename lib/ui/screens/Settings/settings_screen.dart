import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:zuno/services/session_guard.dart';
import 'package:get/get.dart';
import 'package:share_plus/share_plus.dart';
import 'package:zuno/utils/lang_mapping.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../widgets/common_dialog_widget.dart';
import '../../widgets/cust_switch.dart';
import '../../widgets/export_file_dialog.dart';
import '../../widgets/backup_dialog.dart';
import '../../widgets/restore_dialog.dart';
import '../Library/library_controller.dart';
import '../../widgets/snackbar.dart';
import 'package:zuno/ui/widgets/link_piped.dart';
import 'package:zuno/services/music_service.dart';
import 'package:zuno/ui/player/player_controller.dart';
import 'package:zuno/ui/utils/theme_controller.dart';
import 'settings_screen_controller.dart';

const _repository =
    'https://github.com/rajanprajapati1/Zuno----Fork-of-Harmony-for-Better-UI';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, this.isMovies = false});

  final bool isMovies;

  static void open(BuildContext context, {bool isMovies = false}) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/settings'),
        builder: (_) => SettingsScreen(isMovies: isMovies),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<SettingsScreenController>();
    final prefs = controller.setBox;
    final user =
        Firebase.apps.isEmpty ? null : FirebaseAuth.instance.currentUser;
    final name = user?.displayName?.trim();
    final accountName = name != null && name.isNotEmpty ? name : 'Zuno account';
    final accountDetail = user?.email ??
        (prefs.get('isDemoSession') == true ? 'Demo session' : null);

    return _SettingsPage(
      title: 'settings'.tr,
      buildItems: (context) {
        void openAccount() => _openPage(
            context,
            'Account',
            (_) => [
                  ListTile(
                    leading: const Icon(Icons.person_outline_rounded),
                    title: Text(accountName),
                    subtitle:
                        accountDetail == null ? null : Text(accountDetail),
                  ),
                ]);

        final currentMode = isMovies
            ? 'movies'
            : (prefs.get('appMode')?.toString() == 'books'
                ? 'books'
                : 'music');

        void selectMode(String mode) {
          if (currentMode == mode) {
            Navigator.of(context).pop();
            return;
          }
          prefs.put('appMode', mode);
          Get.offAllNamed('/');
        }
        final backupTitle = "${'backup'.tr} & ${'restore'.tr}";
        return [
          const SizedBox(height: 12),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _SettingsShortcut(
                      label: 'Profile',
                      onPressed: openAccount,
                    ),
                  ),
                  Expanded(
                    child: _SettingsShortcut(
                      label: 'Music',
                      image: 'assets/onboarding/music.jpg',
                      selected: currentMode != 'movies' && currentMode != 'books',
                      onPressed: () => selectMode('music'),
                    ),
                  ),
                  Expanded(
                    child: _SettingsShortcut(
                      label: 'Movies & TV',
                      image: 'assets/onboarding/movies.jpg',
                      selected: currentMode == 'movies',
                      onPressed: () => selectMode('movies'),
                    ),
                  ),
                  Expanded(
                    child: _SettingsShortcut(
                      label: 'Books',
                      icon: Icons.menu_book_rounded,
                      selected: currentMode == 'books',
                      onPressed: () => selectMode('books'),
                    ),
                  ),
                  Expanded(
                    child: _SettingsShortcut(
                      label: 'Podcasts',
                      icon: Icons.podcasts_rounded,
                      selected: currentMode == 'podcasts',
                      onPressed: () => selectMode('podcasts'),
                    ),
                  ),
                  Expanded(
                    child: _SettingsShortcut(
                      label: 'ZunoTube',
                      icon: Icons.play_circle_filled_rounded,
                      selected: currentMode == 'zunotube',
                      onPressed: () => selectMode('zunotube'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 26),
          Center(
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF303234),
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 44),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                ),
              ),
              onPressed: openAccount,
              child: const Text('Manage Account'),
            ),
          ),
          const SizedBox(height: 36),
          Obx(() => _SettingsGroup(
                children: [
                  _SettingsRow(
                    title: 'App Settings',
                    onTap: () => _openPage(
                      context,
                      'App Settings',
                      (context) => _buildAppSettingsItems(context, controller),
                    ),
                  ),
                  _SettingsRow(title: 'Account', onTap: openAccount),
                  _SettingsRow(
                    title: backupTitle,
                    onTap: () => _openPage(
                      context,
                      backupTitle,
                      (context) => _buildBackupItems(context, controller),
                    ),
                  ),
                  _SettingsRow(
                    title: 'Open-source licenses',
                    onTap: () => showLicensePage(
                      context: context,
                      applicationName: 'Zuno',
                    ),
                  ),
                  if (controller.isNewVersionAvailable.value)
                    _SettingsRow(
                      title: 'newVersionAvailable'.tr,
                      trailing: Icons.open_in_new_rounded,
                      onTap: () => _openLink('$_repository/releases/latest'),
                    ),
                  _SettingsRow(
                    title: 'Help',
                    trailing: Icons.open_in_new_rounded,
                    onTap: () => _openLink(_repository),
                  ),
                  _SettingsRow(
                    title: 'Sign Out',
                    trailing: null,
                    onTap: SessionGuard.confirmLogout,
                  ),
                ],
              )),
          const SizedBox(height: 16),
          Text(
            'Version ${controller.currentVersion}',
            style: const TextStyle(color: Colors.white60, fontSize: 12),
          ),
        ];
      },
    );
  }

  List<Widget> _buildAppSettingsItems(
      BuildContext context, SettingsScreenController controller) {
    final isDesktop = GetPlatform.isDesktop;
    return [
      _SettingsRow(
        title: 'music&Playback'.tr,
        onTap: () => _openPage(
          context,
          'music&Playback'.tr,
          (context) => _buildPlaybackItems(context, controller, isDesktop),
        ),
      ),
      _SettingsRow(
        title: 'content'.tr,
        onTap: () => _openPage(
          context,
          'content'.tr,
          (context) => _buildContentItems(context, controller),
        ),
      ),
      _SettingsRow(
        title: 'download'.tr,
        onTap: () => _openPage(
          context,
          'download'.tr,
          (context) => _buildDownloadItems(context, controller, isDesktop),
        ),
      ),
      _SettingsRow(
        title: 'Appearance',
        onTap: () => _openPage(
          context,
          'Appearance',
          (context) => _buildAppearanceItems(context, controller),
        ),
      ),
      _SettingsRow(
        title: 'Share this app',
        trailing: Icons.ios_share_rounded,
        onTap: () => Share.share('Check out Zuno: $_repository'),
      ),
    ];
  }

  void _openLink(String url) {
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  void _openPage(
    BuildContext context,
    String title,
    List<Widget> Function(BuildContext) buildItems,
  ) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _SettingsPage(
          title: title,
          buildItems: (context) => [
            _SettingsGroup(children: buildItems(context)),
          ],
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
                      : settingsController.themeModetype.value == ThemeType.dark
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
                DropdownMenuItem(
                    value: AudioQuality.Low, child: Text("low".tr)),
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
        Obx(() {
          final boost = settingsController.loudnessBoostDb.value;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ListTile(
                title: const Text("Volume Boost"),
                subtitle: Text(
                  boost <= 0
                      ? "Off (0 dB)"
                      : "+${boost.toStringAsFixed(0)} dB preamp boost",
                ),
              ),
              Slider(
                value: boost,
                min: 0,
                max: 12,
                divisions: 12,
                label: boost <= 0 ? "Off" : "+${boost.toStringAsFixed(0)} dB",
                onChanged: (v) => settingsController.setLoudnessBoostDb(v),
              ),
            ],
          );
        }),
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
          subtitle:
              Obx(() => Text(settingsController.exportLocationPath.value)),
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

class _SettingsPage extends StatelessWidget {
  const _SettingsPage({required this.title, required this.buildItems});

  final String title;
  final List<Widget> Function(BuildContext) buildItems;

  @override
  Widget build(BuildContext context) {
    final theme = ThemeData(
      colorScheme: const ColorScheme.dark(
        primary: Colors.white,
        onPrimary: Color(0xFF101315),
        surface: Color(0xFF1A1D1F),
      ),
      scaffoldBackgroundColor: Colors.transparent,
    );
    return Theme(
      data: theme,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF252527), Color(0xFF101416), Colors.black],
              stops: [0, 0.3, 0.78],
            ),
          ),
          child: Scaffold(
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              systemOverlayStyle: SystemUiOverlayStyle.light,
              leading: IconButton(
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                icon: const Icon(Icons.chevron_left_rounded, size: 26),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              centerTitle: true,
              title: Text(
                title,
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              ),
            ),
            body: SafeArea(
              top: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 580),
                  child: Builder(
                    builder: (context) => ListView(
                      padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
                      children: buildItems(context),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsShortcut extends StatelessWidget {
  const _SettingsShortcut({
    required this.label,
    required this.onPressed,
    this.image,
    this.icon = Icons.person_outline_rounded,
    this.selected = false,
  });

  final String label;
  final VoidCallback onPressed;
  final String? image;
  final IconData icon;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final asset = image;
    return Semantics(
      selected: asset == null ? null : selected,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          foregroundColor: Colors.white,
          textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color:
                      selected ? const Color(0xFFE9D6BA) : Colors.transparent,
                  width: 1.5,
                ),
              ),
              child: CircleAvatar(
                radius: 35,
                backgroundColor: const Color(0xFF33434A),
                foregroundImage: asset == null ? null : AssetImage(asset),
                foregroundColor: Colors.white,
                child: asset == null
                    ? Icon(icon, size: 30)
                    : null,
              ),
            ),
            const SizedBox(height: 10),
            Text(label, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0x701F2224),
      borderRadius: BorderRadius.circular(5),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: ListTile.divideTiles(
          tiles: children,
          color: const Color(0x57FFFFFF),
        ).toList(),
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.title,
    required this.onTap,
    this.trailing = Icons.chevron_right_rounded,
  });

  final String title;
  final VoidCallback onTap;
  final IconData? trailing;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      minTileHeight: 62,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18),
      title: Text(
        title,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
      trailing: trailing == null ? null : Icon(trailing, size: 20),
      onTap: onTap,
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
