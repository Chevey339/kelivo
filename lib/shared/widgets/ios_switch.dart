import 'dart:math' as math;
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart'
    show Theme; // for Material color scheme primary
import '../../core/services/haptics.dart';
import 'package:provider/provider.dart';
import '../../core/providers/settings_provider.dart';

/// A refined, iOS‑inspired switch with subtle animations
/// tailored to the app's visual style.
class IosSwitch extends StatefulWidget {
  const IosSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.width = 44,
    this.height = 26,
    this.activeColor,
    this.inactiveColor,
    this.thumbColor,
    this.shadowColor,
    this.capsuleThumb = false,
    this.enableHaptics = true,
    this.semanticLabel,
    this.animationDuration = const Duration(milliseconds: 220),
    this.animationCurve = Curves.easeOutCubic,
    this.hitTestSize = 44,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;

  // Sizing
  /// Use the wide capsule thumb and inset track shown in token display settings.
  final bool capsuleThumb;
  final double width;
  final double height;
  final double hitTestSize; // Minimum tap target extent for both width/height

  // Colors
  final Color? activeColor; // track when ON
  final Color? inactiveColor; // track when OFF
  final Color? thumbColor; // thumb fill
  final Color? shadowColor; // thumb shadow

  // UX
  final bool enableHaptics;
  final String? semanticLabel;

  // Animation
  final Duration animationDuration;
  final Curve animationCurve;

  @override
  State<IosSwitch> createState() => _IosSwitchState();
}

class _IosSwitchState extends State<IosSwitch> {
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    // Prefer Material color scheme primary to better match app theme; fall back to Cupertino default
    final primary = widget.activeColor ?? cs.primary;

    final bool isDark = theme.brightness == Brightness.dark;
    final bool isOn = widget.value;

    // Track color when OFF; dark mode uses a deeper fill.
    // Matches the original Cupertino look (light: black @ ~0.08,
    // dark: systemGrey6 #1C1C1E) derived from the active scheme.
    final Color offTrack =
        widget.inactiveColor ??
        (widget.capsuleThumb
            ? (isDark ? const Color(0xFF34353B) : const Color(0xFFC6C5C9))
            : isDark
            ? Color.alphaBlend(cs.onSurface.withValues(alpha: 0.02), cs.surface)
            : cs.onSurface.withValues(alpha: 0.08));

    final bool enabled = widget.onChanged != null;
    final double radius = widget.height / 2;
    final inset = widget.capsuleThumb ? widget.height * .075 : 3.0;
    final thumbHeight = widget.height - 2 * inset;
    final double tapW = math.max(widget.width, widget.hitTestSize);
    final double tapH = math.max(widget.height, widget.hitTestSize);
    final double pressScale = _pressed && enabled ? 0.98 : 1.0;

    // Minimal solid active track, no glow/shadow
    final Decoration onDecoration = BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      color: primary,
      border: _focused ? Border.all(color: cs.onSurface, width: 1.5) : null,
    );

    final Decoration offDecoration = BoxDecoration(
      color: offTrack,
      borderRadius: BorderRadius.circular(radius),
      border: widget.capsuleThumb
          ? (_focused ? Border.all(color: cs.primary, width: 1.5) : null)
          : Border.all(
              // systemGrey3/4 @ 0.65/0.35 in the original design; outlineVariant is
              // pure black/white in some palettes, so derive from onSurface instead.
              color: cs.onSurface.withValues(
                alpha: (isDark ? 0.24 : 0.20) * (enabled ? 0.65 : 0.35),
              ),
              width: 1,
            ),
    );

    // Thumb color (matches the original Cupertino greys):
    // - Dark + OFF: medium grey (#636366)
    // - Dark + ON: deep grey (#1C1C1E)
    // - Light: white thumb
    final Color thumb =
        widget.thumbColor ??
        (widget.capsuleThumb
            ? CupertinoColors.white
            : isDark
            ? (isOn
                  ? Color.alphaBlend(
                      cs.onSurface.withValues(alpha: 0.02),
                      cs.surface,
                    )
                  : Color.alphaBlend(
                      cs.onSurface.withValues(alpha: 0.36),
                      cs.surface,
                    ))
            : cs.surfaceContainerLowest);

    final control = Semantics(
      label: widget.semanticLabel,
      checked: widget.value,
      button: false,
      enabled: enabled,
      onTap: enabled ? _handleTap : null,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: enabled ? _handleTap : null,
        onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
        child: SizedBox(
          width: tapW,
          height: tapH,
          child: Center(
            child: AnimatedScale(
              scale: pressScale,
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 100),
              curve: Curves.easeOut,
              child: AnimatedContainer(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : widget.animationDuration,
                curve: widget.animationCurve,
                width: widget.width,
                height: widget.height,
                padding: EdgeInsets.all(inset),
                decoration: widget.value ? onDecoration : offDecoration,
                child: Stack(
                  children: [
                    // Thumb
                    AnimatedAlign(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : widget.animationDuration,
                      curve: widget.animationCurve,
                      alignment: widget.value
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: _Thumb(
                        height: thumbHeight,
                        width: widget.capsuleThumb
                            ? widget.height * 1.35
                            : thumbHeight,
                        capsule: widget.capsuleThumb,
                        color: enabled ? thumb : thumb.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (!widget.capsuleThumb) return control;
    return FocusableActionDetector(
      enabled: enabled,
      onShowFocusHighlight: (focused) => setState(() => _focused = focused),
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            _handleTap();
            return null;
          },
        ),
      },
      child: control,
    );
  }

  void _handleTap() {
    // Only vibrate if both widget-level and settings-level toggles allow,
    // global master switch is enforced within Haptics.* methods.
    if (widget.enableHaptics) {
      var hapticsOn = false;
      try {
        hapticsOn = context.read<SettingsProvider>().hapticsIosSwitch;
      } catch (_) {}
      if (hapticsOn) Haptics.soft();
    }
    widget.onChanged?.call(!widget.value);
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({
    required this.height,
    required this.width,
    required this.color,
    required this.capsule,
  });

  final double height, width;
  final Color color;
  final bool capsule;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: capsule
        ? BoxDecoration(
            borderRadius: BorderRadius.circular(height / 2),
            gradient: RadialGradient(
              center: const Alignment(0, -.3),
              radius: 1.3,
              transform: const _CapsuleGradient(),
              stops: const [.52, 1],
              colors: [
                color,
                const Color(0xFFE9EBEF).withValues(alpha: color.a),
              ],
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x29000000),
                offset: Offset(0, 1),
                blurRadius: 3,
              ),
            ],
          )
        : BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

/// CSS radial gradient with horizontal/vertical radii of 110% and 130%.
class _CapsuleGradient extends GradientTransform {
  const _CapsuleGradient();
  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) {
    final scale = bounds.width * 1.1 / (bounds.height * 1.3);
    return Matrix4.diagonal3Values(scale, 1, 1)
      ..setTranslationRaw(bounds.center.dx * (1 - scale), 0, 0);
  }
}
