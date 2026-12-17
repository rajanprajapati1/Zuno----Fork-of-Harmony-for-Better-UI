import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:zuno/services/session_guard.dart';
import 'package:get/get.dart';
import 'package:share_plus/share_plus.dart';
import 'package:zuno/utils/lang_mapping.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../utils/brand.dart';
import '../../widgets/common_dialog_widget.dart';
import '../../widgets/cust_switch.dart';
import '../../widgets/export_file_dialog.dart';
import '../../widgets/backup_dialog.dart';
import '../../widgets/restore_dialog.dart';
import '../Library/library_controller.dart';
import '../ModeSelection/mode_selection_screen.dart';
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
    final backupTitle = "${'backup'.tr} & ${'restore'.tr}";

    void account() => _openPage(
        context,
        'Account',
        (_) => [
              const _Profile(isAccount: true, onTap: null, onManage: null),
              _SettingsRow(
                  icon: Icons.logout_rounded,
                  title: 'Sign Out',
                  trailing: null,
                  onTap: SessionGuard.confirmLogout),
            ]);

    Future<void> modes() async {
      final current = prefs.get('appMode',
          defaultValue: isMovies ? 'movies' : 'music') as String;
      final reselected = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => ModeSelectionScreen(currentMode: current),
        ),
      );
      if (context.mounted && reselected == true) Navigator.pop(context);
    }

    final appSettings = _SettingsRow(
        icon: Icons.tune_rounded,
        title: 'App Settings',
        onTap: () => _openPage(context, 'App Settings',
            (page) => _buildAppSettingsItems(page, controller)));
    final backup = _SettingsRow(
        icon: Icons.cloud_outlined,
        title: backupTitle,
        onTap: () => _openPage(context, backupTitle,
            (page) => _buildBackupItems(page, controller)));
    final help = _SettingsRow(
        icon: Icons.help_outline_rounded,
        title: 'Help',
        trailing: Icons.open_in_new_rounded,
        onTap: () => _openLink(_repository));
    final about = _SettingsRow(
        icon: Icons.info_outline_rounded,
        title: 'About Zuno',
        keywords: 'version build update release licenses open source',
        onTap: () => _openPage(
            context,
            'About Zuno',
            (page) => [
                  Obx(() => ListTile(
                      leading: const Icon(Icons.apps_rounded),
                      title: const Text('Zuno'),
                      subtitle: Text(controller.versionLabel))),
                  _SettingsRow(
                      icon: Icons.system_update_rounded,
                      title: 'Latest release',
                      trailing: Icons.open_in_new_rounded,
                      onTap: () => _openLink('$_repository/releases/latest')),
                  _SettingsRow(
                      icon: Icons.description_outlined,
                      title: 'Open-source licenses',
                      onTap: () => showLicensePage(
                          context: page,
                          applicationName: 'Zuno',
                          applicationVersion: controller.currentVersion)),
                ]));

    void search() => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => _SettingsSearch(items: [
              _SettingsRow(
                  icon: Icons.person_outline,
                  title: 'Manage Account',
                  keywords: 'profile email sign out logout',
                  onTap: account),
              _SettingsRow(
                  icon: Icons.swap_horiz_rounded,
                  title: 'Switch mode',
                  keywords: 'music movies tv books podcasts zunotube',
                  onTap: modes),
              appSettings,
              ..._buildAppSettingsItems(context, controller),
              backup,
              help,
              about,
            ])));

    return _SettingsPage(
      title: 'My Zuno',
      actions: [
        IconButton(
            tooltip: 'Search settings',
            icon: const Icon(Icons.search_rounded),
            onPressed: search),
        PopupMenuButton<String>(
          tooltip: 'Menu',
          icon: const Icon(Icons.menu_rounded),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          onSelected: (value) {
            if (value == 'mode') modes();
            if (value == 'logout') SessionGuard.confirmLogout();
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'mode', child: Text('Switch mode')),
            PopupMenuItem(value: 'logout', child: Text('Sign Out')),
          ],
        ),
      ],
      buildItems: (context) => [
        _Profile(isAccount: false, onTap: modes, onManage: account),
        const SizedBox(height: 22),
        _SettingsGroup(children: [appSettings, backup]),
        const SizedBox(height: 14),
        Obx(() => _SettingsGroup(children: [
              if (controller.isNewVersionAvailable.value)
                _SettingsRow(
                    icon: Icons.system_update_rounded,
                    title: 'newVersionAvailable'.tr,
                    trailing: Icons.open_in_new_rounded,
                    onTap: () => _openLink('$_repository/releases/latest')),
              help,
              about,
            ])),
        const SizedBox(height: 20),
        Center(
            child: Obx(() => Text(controller.versionLabel,
                style:
                    const TextStyle(fontSize: 12, color: Color(0xFF73737B))))),
      ],
    );
  }

  List<_SettingsRow> _buildAppSettingsItems(
      BuildContext context, SettingsScreenController controller) {
    final isDesktop = GetPlatform.isDesktop;
    return [
      _SettingsRow(
        icon: Icons.headphones_rounded,
        keywords:
            'audio quality streaming volume silence equalizer autoplay cache',
        title: 'music&Playback'.tr,
        onTap: () => _openPage(
          context,
          'music&Playback'.tr,
          (context) => _buildPlaybackItems(context, controller, isDesktop),
        ),
      ),
      _SettingsRow(
        icon: Icons.library_music_outlined,
        keywords: 'discover piped home image',
        title: 'content'.tr,
        onTap: () => _openPage(
          context,
          'content'.tr,
          (context) => _buildContentItems(context, controller),
        ),
      ),
      _SettingsRow(
        icon: Icons.download_rounded,
        keywords: 'storage offline folder export format',
        title: 'download'.tr,
        onTap: () => _openPage(
          context,
          'download'.tr,
          (context) => _buildDownloadItems(context, controller, isDesktop),
        ),
      ),
      _SettingsRow(
        icon: Icons.palette_outlined,
        keywords: 'language theme dark light animations player navigation',
        title: 'Appearance',
        onTap: () => _openPage(
          context,
          'Appearance',
          (context) => _buildAppearanceItems(context, controller),
        ),
      ),
      _SettingsRow(
        icon: Icons.ios_share_rounded,
        keywords: 'share',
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
                max: 20,
                divisions: 20,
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
  const _SettingsPage(
      {required this.title, required this.buildItems, this.actions = const []});
  final List<Widget> actions;

  final String title;
  final List<Widget> Function(BuildContext) buildItems;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final theme =
        base.brightness == Brightness.light ? base : ThemeData.light();
    const background = Color(0xFFF6F6F8);
    return Theme(
        data: theme.copyWith(
          scaffoldBackgroundColor: background,
          cardColor: Colors.white,
          colorScheme: theme.colorScheme
              .copyWith(surface: Colors.white, onSurface: kInk),
          listTileTheme: const ListTileThemeData(
              iconColor: kInk,
              textColor: kInk,
              titleTextStyle: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w500, color: kInk),
              subtitleTextStyle:
                  TextStyle(fontSize: 13, color: Color(0xFF666670))),
          dividerColor: const Color(0x12000000),
        ),
        child: Scaffold(
          backgroundColor: background,
          appBar: AppBar(
            backgroundColor: background,
            foregroundColor: kInk,
            elevation: 0,
            scrolledUnderElevation: 0,
            actions: actions,
            titleSpacing: 0,
            surfaceTintColor: Colors.transparent,
            systemOverlayStyle: SystemUiOverlayStyle.dark,
            leading: IconButton(
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              icon: const Icon(Icons.chevron_left_rounded, size: 26),
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            centerTitle: actions.isEmpty,
            title: Text(
              title,
              style: TextStyle(
                  fontSize: actions.isEmpty ? 18 : 23,
                  fontWeight: FontWeight.w600,
                  color: kInk,
                  letterSpacing: -.45),
            ),
          ),
          body: SafeArea(
            top: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 580),
                child: Builder(
                  builder: (context) => ListView(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    children: buildItems(context),
                  ),
                ),
              ),
            ),
          ),
        ));
  }
}

class _Profile extends StatelessWidget {
  const _Profile(
      {required this.isAccount, required this.onTap, required this.onManage});
  final bool isAccount;
  final VoidCallback? onTap, onManage;

  @override
  Widget build(BuildContext context) {
    final demo =
        Get.find<SettingsScreenController>().setBox.get('isDemoSession') ==
            true;
    final auth = demo || Firebase.apps.isEmpty ? null : FirebaseAuth.instance;
    return StreamBuilder<User?>(
      stream: auth?.userChanges(),
      initialData: auth?.currentUser,
      builder: (context, snapshot) {
        final user = snapshot.data;
        final name = user?.displayName?.trim();
        final label = name?.isNotEmpty == true
            ? name!
            : user?.email?.split('@').first ??
                (isAccount ? 'Zuno account' : 'Profile');
        final photo = user?.photoURL;
        const fallback = Center(
            child: Icon(Icons.headphones_rounded, size: 52, color: kInk));
        return Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 8),
          child: Column(children: [
            Semantics(
                button: !isAccount,
                hint: isAccount ? null : 'Switch mode',
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: onTap,
                  child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      child: Column(children: [
                        ClipRRect(
                            borderRadius: BorderRadius.circular(19),
                            child: Container(
                                width: 86,
                                height: 86,
                                color: kAccent,
                                child: photo == null || photo.isEmpty
                                    ? fallback
                                    : Image.network(photo,
                                        fit: BoxFit.cover,
                                        cacheWidth: 240,
                                        errorBuilder: (_, __, ___) =>
                                            fallback))),
                        const SizedBox(height: 10),
                        Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Flexible(
                                  child: Text(label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          color: kInk,
                                          fontSize: 21,
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: -.4))),
                              if (!isAccount)
                                const Icon(Icons.expand_more_rounded,
                                    size: 22, color: kInk),
                            ]),
                      ])),
                )),
            if (isAccount) ...[
              if (demo || user?.email != null)
                Text(demo ? 'Demo session' : user!.email!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: Color(0xFF606069), fontSize: 14)),
              const SizedBox(height: 14),
            ] else
              TextButton.icon(
                style: TextButton.styleFrom(
                    foregroundColor: kInk,
                    backgroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    shape: const StadiumBorder(
                        side: BorderSide(color: Color(0xFFE2E2E6)))),
                onPressed: onManage,
                icon: const Icon(Icons.manage_accounts_outlined, size: 19),
                label: const Text('Manage Account',
                    style: TextStyle(fontWeight: FontWeight.w500)),
              ),
          ]),
        );
      },
    );
  }
}

class _SettingsSearch extends StatefulWidget {
  const _SettingsSearch({required this.items});
  final List<_SettingsRow> items;

  @override
  State<_SettingsSearch> createState() => _SettingsSearchState();
}

class _SettingsSearchState extends State<_SettingsSearch> {
  String query = '';

  @override
  Widget build(BuildContext context) {
    final matches = widget.items
        .where((row) =>
            '${row.title} ${row.keywords}'.toLowerCase().contains(query))
        .toList();
    return _SettingsPage(
        title: 'Search settings',
        buildItems: (_) => [
              TextField(
                autofocus: true,
                decoration: InputDecoration(
                    hintText: 'Search settings',
                    prefixIcon: const Icon(Icons.search_rounded),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none)),
                onChanged: (value) =>
                    setState(() => query = value.trim().toLowerCase()),
              ),
              const SizedBox(height: 16),
              if (matches.isNotEmpty)
                _SettingsGroup(children: matches)
              else
                const Center(child: Text('No matching settings')),
            ]);
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: ListTile.divideTiles(
          tiles: children,
          color: Theme.of(context).dividerColor,
        ).toList(),
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.title,
    required this.icon,
    this.keywords = '',
    required this.onTap,
    this.trailing = Icons.chevron_right_rounded,
  });

  final String title;
  final String keywords;
  final IconData icon;
  final VoidCallback onTap;
  final IconData? trailing;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      minTileHeight: 58,
      leading: Icon(icon, size: 22, color: kInk),
      horizontalTitleGap: 12,
      minLeadingWidth: 22,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18),
      title: Text(
        title,
        style: const TextStyle(
            fontSize: 16, fontWeight: FontWeight.w500, color: kInk),
      ),
      trailing: trailing == null
          ? null
          : Icon(trailing, size: 20, color: const Color(0xFF85858C)),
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
