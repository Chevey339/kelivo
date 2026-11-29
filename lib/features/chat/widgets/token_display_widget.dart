import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show SchedulerPhase;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/utils/model_cost.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../models/message_token_usage.dart';
import 'token_detail_popup.dart';

/// Configurable reply footer with an anchored usage breakdown.
///
/// - Mobile: tap to toggle popup (transparent barrier closes it)
/// - Desktop: hover with 200ms delay to show, 300ms delay to close
/// - Fade + slight slide animation on show/hide
class TokenDisplayWidget extends StatefulWidget {
  const TokenDisplayWidget({super.key, required this.data});

  final MessageTokenUsage data;

  @override
  State<TokenDisplayWidget> createState() => _TokenDisplayWidgetState();
}

class _TokenDisplayWidgetState extends State<TokenDisplayWidget>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final OverlayPortalController _popupController = OverlayPortalController();
  bool _isShowing = false;

  AnimationController? _animController;
  CurvedAnimation? _curvedAnim;

  bool _isHoveringTarget = false;
  bool _isHoveringPopup = false;
  int _showTimerId = 0;
  int _hideTimerId = 0;

  ScrollPosition? _scrollPosition;

  bool get _isDesktop =>
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.linux;

  /// Lazily create animation controller on first use (when popup actually opens).
  CurvedAnimation _ensureAnimation() {
    _animController ??= AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    );
    _curvedAnim ??= CurvedAnimation(
      parent: _animController!,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return _curvedAnim!;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    // The portal removes its overlay child when this subtree is disposed.
    _detachScrollListener();
    _curvedAnim?.dispose();
    _animController?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    // Refresh root-overlay bounds even if the message's position and its
    // Scaffold-adjusted MediaQuery did not change. Metrics must not dismiss it.
    if (_isShowing) setState(() {});
  }

  void _showPopup() {
    if (_isShowing || !mounted) return;
    _ensureAnimation();
    setState(() => _isShowing = true);
    _attachScrollListener();
    _popupController.show();
    _animController!.forward(from: 0);
  }

  Widget _buildPopup(BuildContext context, OverlayChildLayoutInfo info) {
    final animation = _curvedAnim!;
    // Match the root overlay's bounds, including keyboard insets that the
    // message's Scaffold may already have removed from its own MediaQuery.
    final overlayContext = Overlay.of(context, rootOverlay: true).context;
    final mediaQuery = MediaQuery.of(overlayContext);
    // The portal supplies the current transform after the message is laid out,
    // even when only a preceding image resized and this widget did not rebuild.
    // Window metrics changes use this layout too; they need not close the popup.
    final anchor = MatrixUtils.transformRect(
      info.childPaintTransform,
      Offset.zero & info.childSize,
    );
    return Positioned.fill(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (!_isDesktop)
            Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (_) => _hidePopup(),
              child: const SizedBox.expand(),
            ),
          CustomSingleChildLayout(
            delegate: _TokenPopupLayout(
              anchor: anchor,
              padding:
                  mediaQuery.padding +
                  mediaQuery.viewInsets +
                  const EdgeInsets.all(8),
              animation: animation,
            ),
            child: Material(
              type: MaterialType.transparency,
              child: _AnimatedPopupContent(
                animation: animation,
                isDesktop: _isDesktop,
                onHoverEnter: () {
                  _isHoveringPopup = true;
                  _cancelHideTimer();
                  if (_animController!.isAnimating) _animController!.forward();
                },
                onHoverExit: () {
                  _isHoveringPopup = false;
                  _scheduleHide();
                },
                child: TapRegion(
                  groupId: this,
                  child: TokenDetailPopup(data: widget.data),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _hidePopup() async {
    if (!_isShowing) return;
    await _animController!.reverse();
    if (mounted && _isShowing) _removeOverlayImmediate();
  }

  void _removeOverlayImmediate() {
    _detachScrollListener();
    _isShowing = false;
    _isHoveringTarget = false;
    _isHoveringPopup = false;
    _showTimerId++;
    _hideTimerId++;
    void hide() {
      if (!mounted || _isShowing) return;
      _popupController.hide();
      setState(() {});
    }

    if (WidgetsBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => hide());
    } else {
      hide();
    }
  }

  void _togglePopup() {
    if (_isShowing) {
      _hidePopup();
    } else {
      _showPopup();
    }
  }

  void _scheduleShow() {
    final id = ++_showTimerId;
    Future.delayed(const Duration(milliseconds: 200), () {
      if (id == _showTimerId && _isHoveringTarget && mounted) {
        _showPopup();
      }
    });
  }

  void _scheduleHide() {
    final id = ++_hideTimerId;
    Future.delayed(const Duration(milliseconds: 300), () {
      if (id == _hideTimerId &&
          !_isHoveringTarget &&
          !_isHoveringPopup &&
          mounted) {
        _hidePopup();
      }
    });
  }

  void _cancelHideTimer() {
    _hideTimerId++;
  }

  void _attachScrollListener() {
    _detachScrollListener();
    try {
      final scrollable = Scrollable.maybeOf(context);
      _scrollPosition = scrollable?.position;
      _scrollPosition?.addListener(_onScroll);
    } catch (_) {}
  }

  void _detachScrollListener() {
    try {
      _scrollPosition?.removeListener(_onScroll);
    } catch (_) {}
    _scrollPosition = null;
  }

  void _onScroll() {
    if (_isShowing) {
      _removeOverlayImmediate();
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = context.select<SettingsProvider, Set<TokenFooterItem>>(
      (s) => s.tokenFooterItems,
    );
    final wholeTurn = context.select<SettingsProvider, bool>(
      (s) => s.showTotalTokens,
    );
    final price = items.contains(TokenFooterItem.cost)
        ? context.select<SettingsProvider, UsagePrice?>(
            (s) => widget.data.resolveModel(s).price,
          )
        : null;
    Widget label = TokenFooterLabel(
      data: widget.data,
      items: items,
      wholeTurn: wholeTurn,
      price: price,
      active: _isShowing,
      onTap: _togglePopup,
    );
    if (_isDesktop) {
      label = MouseRegion(
        onEnter: (_) {
          _isHoveringTarget = true;
          _cancelHideTimer();
          if (_isShowing) {
            _animController!.forward();
          } else {
            _scheduleShow();
          }
        },
        onExit: (_) {
          _isHoveringTarget = false;
          _scheduleHide();
        },
        child: label,
      );
    }
    return CallbackShortcuts(
      bindings: {
        if (_isShowing)
          const SingleActivator(LogicalKeyboardKey.escape): _hidePopup,
      },
      child: OverlayPortal.overlayChildLayoutBuilder(
        controller: _popupController,
        overlayLocation: OverlayChildLocation.rootOverlay,
        overlayChildBuilder: _buildPopup,
        child: TapRegion(
          groupId: this,
          onTapOutside: _isDesktop && _isShowing ? (_) => _hidePopup() : null,
          child: label,
        ),
      ),
    );
  }
}

/// Used by real messages and the live preview in display settings.
class TokenFooterLabel extends StatelessWidget {
  const TokenFooterLabel({
    super.key,
    required this.data,
    required this.items,
    required this.wholeTurn,
    this.price,
    this.onTap,
    this.active = false,
  });
  final MessageTokenUsage data;
  final Set<TokenFooterItem> items;
  final bool wholeTurn, active;
  final UsagePrice? price;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final u = data.forScope(wholeTurn);
    final labels = [
      for (final item in TokenFooterItem.values)
        if (items.contains(item))
          if (data.inlineValue(item, l, u, price) case final value?) value,
    ];
    // A message without any of the selected optional metrics still needs an
    // entry point to the breakdown (e.g. request count on a single request).
    if (labels.isEmpty) {
      labels.add(data.inlineValue(TokenFooterItem.total, l, u, price)!);
    }
    final label = Text.rich(
      TextSpan(
        children: [
          for (final (i, value) in labels.indexed) ...[
            if (i > 0)
              TextSpan(
                text: '  ·  ',
                style: TextStyle(color: cs.onSurface.withValues(alpha: .35)),
              ),
            TextSpan(text: value),
          ],
        ],
      ),
      textAlign: TextAlign.start,
      style: TextStyle(
        fontSize: 11,
        height: 16 / 11,
        letterSpacing: -.2,
        color: cs.onSurface.withValues(
          alpha: active
              ? .76
              : dark
              ? .58
              : .64,
        ),
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    return Semantics(
      button: onTap != null,
      label: onTap != null ? l.tokenUsageDetails : null,
      child: IosCardPress(
        haptics: false,
        focusable: onTap != null,
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        pressedBlendStrength: active
            ? 0
            : dark
            ? .14
            : .075,
        baseColor: active
            ? cs.onSurface.withValues(alpha: dark ? .10 : .05)
            : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 28),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: 1,
            heightFactor: 1,
            child: label,
          ),
        ),
      ),
    );
  }
}

class _TokenPopupLayout extends SingleChildLayoutDelegate {
  _TokenPopupLayout({
    required this.anchor,
    required this.padding,
    required this.animation,
  }) : super(relayout: animation);

  final Rect anchor;
  final EdgeInsets padding;
  final Animation<double> animation;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final safe = constraints.loosen().deflate(padding);
    final above = anchor.top - padding.top - 8;
    final below = constraints.maxHeight - padding.bottom - anchor.bottom - 8;
    // In a short landscape window, use the safe viewport so the scrollable
    // panel can still show more than a couple of lines at once.
    final room = math.max(above, below);
    return safe.copyWith(
      maxHeight: room >= 120 ? math.min(safe.maxHeight, room) : safe.maxHeight,
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    const gap = 8.0;
    final above = anchor.top - padding.top - gap;
    final below = size.height - padding.bottom - anchor.bottom - gap;
    final showBelow = childSize.height > above && below > above;
    final top = showBelow
        ? anchor.bottom + gap
        : anchor.top - gap - childSize.height;
    final slide =
        (showBelow ? -1 : 1) * 0.15 * childSize.height * (1 - animation.value);
    // Use the laid-out card size, including the current text scale. Clamp the
    // animation too, so neither opening nor closing can cross the safe bounds.
    return Offset(
      (anchor.right - childSize.width).clamp(
        padding.left,
        math.max(padding.left, size.width - padding.right - childSize.width),
      ),
      (top + slide).clamp(
        padding.top,
        math.max(padding.top, size.height - padding.bottom - childSize.height),
      ),
    );
  }

  @override
  bool shouldRelayout(_TokenPopupLayout oldDelegate) =>
      anchor != oldDelegate.anchor ||
      padding != oldDelegate.padding ||
      animation != oldDelegate.animation;
}

class _AnimatedPopupContent extends StatelessWidget {
  const _AnimatedPopupContent({
    required this.animation,
    required this.isDesktop,
    required this.onHoverEnter,
    required this.onHoverExit,
    required this.child,
  });

  final Animation<double> animation;
  final bool isDesktop;
  final VoidCallback onHoverEnter;
  final VoidCallback onHoverExit;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    Widget content = FadeTransition(opacity: animation, child: child);

    if (isDesktop) {
      content = MouseRegion(
        onEnter: (_) => onHoverEnter(),
        onExit: (_) => onHoverExit(),
        child: content,
      );
    }

    return content;
  }
}
