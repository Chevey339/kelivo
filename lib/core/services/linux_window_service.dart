import 'package:flutter/foundation.dart';
import 'package:window_manager/window_manager.dart';

enum LinuxTitleBarMode { system, appDrawn, hidden }

/// Linux window decorations are a local preference, like window geometry.
class LinuxWindowService {
  static const titleBarModeKey = 'linux_title_bar_mode_v1';
  static const hideTitleBarKey = 'linux_hide_title_bar_v1';

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.linux;

  static LinuxTitleBarMode resolveTitleBarMode({
    required String? storedMode,
    required bool? legacyHidden,
  }) {
    for (final mode in LinuxTitleBarMode.values) {
      if (mode.name == storedMode) return mode;
    }
    return legacyHidden == true
        ? LinuxTitleBarMode.hidden
        : LinuxTitleBarMode.system;
  }

  static Future<void> setTitleBarMode(LinuxTitleBarMode mode) async {
    if (!isSupported) return;
    await windowManager.setTitleBarStyle(
      mode == LinuxTitleBarMode.system
          ? TitleBarStyle.normal
          : TitleBarStyle.hidden,
    );
  }
}
