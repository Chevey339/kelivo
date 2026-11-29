import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Manages desktop window size/position persistence and defaults.
class WindowSizeManager {
  // Constraints
  static const double minWindowWidth = 360.0;
  static const double minWindowHeight = 640.0;
  static const double maxWindowWidth = 8192.0;
  static const double maxWindowHeight = 8192.0;
  static const double windowPinButtonSize = 36.0;

  // Default (first launch)
  static const double defaultWindowWidth = 1280.0;
  static const double defaultWindowHeight = 860.0;

  // Keys
  static const String _kWidth = 'window_width_v1';
  static const String _kHeight = 'window_height_v1';
  static const String _kPosX = 'window_pos_x_v1';
  static const String _kPosY = 'window_pos_y_v1';
  static const String _kPhysicalPosX = 'window_physical_pos_x_v1';
  static const String _kPhysicalPosY = 'window_physical_pos_y_v1';
  static const String _kMaximized = 'window_maximized_v1';

  const WindowSizeManager();

  bool get _usesPhysicalPosition =>
      defaultTargetPlatform == TargetPlatform.windows;

  Size _clamp(Size s) {
    final w = s.width.clamp(minWindowWidth, maxWindowWidth);
    final h = s.height.clamp(minWindowHeight, maxWindowHeight);
    return Size(w.toDouble(), h.toDouble());
  }

  Future<Size> getInitialSize() async {
    final prefs = await SharedPreferences.getInstance();
    final width = prefs.getDouble(_kWidth) ?? defaultWindowWidth;
    final height = prefs.getDouble(_kHeight) ?? defaultWindowHeight;
    return _clamp(Size(width, height));
  }

  Future<void> setSize(Size size) async {
    final prefs = await SharedPreferences.getInstance();
    final s = _clamp(size);
    await prefs.setDouble(_kWidth, s.width);
    await prefs.setDouble(_kHeight, s.height);
  }

  Future<Offset?> getPosition() async {
    final prefs = await SharedPreferences.getInstance();
    // Old Windows positions were logical pixels without their original DPI.
    // Start afresh instead of interpreting those values as physical pixels.
    final x = prefs.getDouble(_usesPhysicalPosition ? _kPhysicalPosX : _kPosX);
    final y = prefs.getDouble(_usesPhysicalPosition ? _kPhysicalPosY : _kPosY);
    if (x == null || y == null) return null;
    // Simple sanity: avoid infinities
    if (!x.isFinite || !y.isFinite) return null;

    // Additional guard: if the stored coordinates are extremely far
    // from the origin, treat them as invalid instead of restoring
    // the window completely off-screen (which makes the app appear
    // "unopenable" until the prefs are manually deleted).
    const maxAbsCoord = 10000.0;
    if (!_usesPhysicalPosition &&
        (x < -maxAbsCoord ||
            x > maxAbsCoord ||
            y < -maxAbsCoord ||
            y > maxAbsCoord)) {
      return null;
    }

    return Offset(x, y);
  }

  Future<void> setPosition(Offset offset) async {
    final prefs = await SharedPreferences.getInstance();
    final x = offset.dx;
    final y = offset.dy;
    if (x.isFinite && y.isFinite) {
      await prefs.setDouble(_usesPhysicalPosition ? _kPhysicalPosX : _kPosX, x);
      await prefs.setDouble(_usesPhysicalPosition ? _kPhysicalPosY : _kPosY, y);
    }
  }

  Future<bool> getWindowMaximized() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_kMaximized) ?? false;
  }

  Future<void> setWindowMaximized(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kMaximized, value);
  }
}
