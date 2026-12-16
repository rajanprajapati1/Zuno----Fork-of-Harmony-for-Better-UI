import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../screens/Home/home_screen_controller.dart';
import '../screens/Settings/settings_screen_controller.dart';
import 'bottom_nav_bar.dart';

/// Keep the dock inside each music route so drawers and modal sheets can
/// cover it, and each page retains its own scroll-driven compact state.
class MusicPage extends StatelessWidget {
  const MusicPage({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final home = Get.find<HomeScreenController>();
    final settings = Get.find<SettingsScreenController>();
    return Obx(() => MusicDock(
          enabled: settings.isBottomNavBarEnabled.value,
          selected: home.tabIndex.value,
          onSelect: home.onBottonBarTabSelected,
          reduceMotion: settings.isTransitionAnimationDisabled.value,
          player: const DockPlayer(),
          child: child,
        ));
  }
}
