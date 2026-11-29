import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// A resolved address and the action for opening it from a live UI context.
class MarkstreamLinkTarget {
  const MarkstreamLinkTarget(this.url, this.open);
  final String url;

  static final _encodedUnicode = RegExp(r'(?:%[89a-fA-F][0-9a-fA-F])+');
  static final _readable = RegExp(
    r'^[\p{L}\p{M}\p{N}\p{P}\p{S}\u200C\u200D]+$',
    unicode: true,
  );

  /// Decode visible UTF-8 text while preserving escaped URL delimiters and controls.
  String get displayUrl => url.replaceAllMapped(_encodedUnicode, (match) {
    final encoded = match[0]!;
    try {
      final decoded = Uri.decodeComponent(encoded);
      return _readable.hasMatch(decoded) ? decoded : encoded;
    } on ArgumentError {
      return encoded;
    } on FormatException {
      return encoded;
    }
  });

  final Future<void> Function(BuildContext context) open;
}

/// Host-provided pointer actions, shared by native text spans and inline widgets.
class LinkPointerScope extends InheritedWidget {
  const LinkPointerScope({
    super.key,
    required this.resolve,
    required this.onEnter,
    required this.onExit,
    required this.onMenu,
    required super.child,
  });

  final MarkstreamLinkTarget? Function(BuildContext context, String raw)
  resolve;
  final void Function(String destination, Offset position) onEnter;
  final VoidCallback onExit;
  final void Function(MarkstreamLinkTarget target, Offset position) onMenu;

  // A cached span can be reused under a different conversation before a click.
  void showMenu(
    MarkstreamLinkTarget? Function() resolveTarget,
    Offset position,
  ) {
    final target = resolveTarget();
    if (target != null) onMenu(target, position);
  }

  static LinkPointerScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LinkPointerScope>();

  @override
  bool updateShouldNotify(LinkPointerScope oldWidget) =>
      resolve != oldWidget.resolve ||
      onEnter != oldWidget.onEnter ||
      onExit != oldWidget.onExit ||
      onMenu != oldWidget.onMenu;
}

class LinkTapGestureRecognizer extends TapGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    // SelectableRegion opens its own menu on secondary tap-down, even while
    // the button is held. Claim only secondary clicks before that deadline.
    if (event.buttons == kSecondaryMouseButton) {
      resolvePointer(event.pointer, GestureDisposition.accepted);
    }
  }
}

/// Handles a link rendered as a widget, including an extension's citation chip.
class InlineLinkRegion extends StatelessWidget {
  const InlineLinkRegion({
    super.key,
    required this.resolveTarget,
    required this.onTap,
    required this.child,
    this.behavior,
  });

  final MarkstreamLinkTarget? Function() resolveTarget;
  final VoidCallback? onTap;
  final Widget child;
  final HitTestBehavior? behavior;

  @override
  Widget build(BuildContext context) {
    final actions = LinkPointerScope.maybeOf(context);
    final open = onTap;
    final tap = GestureDetector(behavior: behavior, onTap: open, child: child);
    if (actions == null || open == null) return tap;
    final link = resolveTarget();
    if (link == null) return tap;
    return Tooltip(
      message: link.displayUrl,
      preferBelow: false,
      triggerMode: TooltipTriggerMode.manual,
      waitDuration:
          TooltipTheme.of(context).waitDuration ??
          const Duration(milliseconds: 450),
      child: RawGestureDetector(
        excludeFromSemantics: true,
        behavior: behavior,
        gestures: {
          LinkTapGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<LinkTapGestureRecognizer>(
                LinkTapGestureRecognizer.new,
                (recognizer) =>
                    recognizer
                      ..onSecondaryTapUp = (d) =>
                          actions.showMenu(resolveTarget, d.globalPosition),
              ),
        },
        child: tap,
      ),
    );
  }
}
