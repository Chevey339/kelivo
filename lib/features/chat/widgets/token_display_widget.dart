import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show SchedulerPhase;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../core/models/token_usage.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/usage/usage_recorder.dart';
import '../../../core/utils/model_cost.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../utils/platform_utils.dart';
import '../models/message_token_usage.dart';
import 'message_token_footer.dart';
import 'token_detail_popup.dart';

/// Configurable reply footer with an anchored usage breakdown.
///
/// - Mobile: tap to toggle popup (transparent barrier closes it)
/// - Desktop: hover to preview, click to keep open or dismiss
/// - Fade + slight slide animation on show/hide
class TokenDisplayWidget extends StatefulWidget {
  const TokenDisplayWidget({super.key, required this.data});

  final MessageTokenUsage data;

  @override
  State<TokenDisplayWidget> createState() => _TokenDisplayWidgetState();
}

enum _PopupTrigger { hover, activation }

class _TokenDisplayWidgetState extends State<TokenDisplayWidget>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final OverlayPortalController _popupController = OverlayPortalController();
  final FocusNode _triggerFocus = FocusNode();
  bool get _isShowing => _popupController.isShowing;
  _PopupTrigger? _openedBy;
  Timer? _hoverTimer;
  String? _requestedId;
  List<TokenUsage> _history = const [];

  Future<void> _loadRequests(String id) async {
    _requestedId = id;
    final recorder = UsageRecorder.instance;
    final conversation = widget.data.conversationId;
    if (conversation != null &&
        recorder.isTemporaryConversation?.call(conversation) == true) {
      return;
    }
    try {
      final requests = await recorder.messageRequests(id);
      if (mounted && _requestedId == id && requests.isNotEmpty) {
        setState(() => _history = requests);
      }
    } catch (_) {
      // Without a breakdown we can still show the last request and counts.
    }
  }

  @override
  void didUpdateWidget(TokenDisplayWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data.messageId != widget.data.messageId ||
        oldWidget.data.requests != widget.data.requests ||
        oldWidget.data.turn.totalTokens != widget.data.turn.totalTokens) {
      _requestedId = null;
      _history = const [];
    }
  }

  AnimationController? _animController;
  CurvedAnimation? _curvedAnim;

  ScrollPosition? _scrollPosition;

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
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Desktop tabs keep the footer mounted and mute its ticker when hidden.
    // Remove the root overlay without waiting for the fade to finish.
    if (!Visibility.of(context)) _removeOverlayImmediate();
  }

  @override
  void dispose() {
    _hoverTimer?.cancel();
    // The portal removes its overlay child when this subtree is disposed.
    _detachScrollListener();
    _triggerFocus.dispose();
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

  void _showPopup(_PopupTrigger trigger) {
    _hoverTimer?.cancel();
    // A press on the footer can be released after switching tabs.
    if (!Visibility.of(context)) return;
    if (trigger == _PopupTrigger.activation && PlatformUtils.isDesktopTarget) {
      _triggerFocus.requestFocus();
    }
    final wasShowing = _isShowing;
    _openedBy = trigger;
    _ensureAnimation();
    _attachScrollListener();
    if (!wasShowing) {
      _popupController.show();
      setState(() {});
    }
    _animController!.forward(from: wasShowing ? null : 0);
  }

  Widget _buildPopup(BuildContext context, OverlayChildLayoutInfo info) {
    final desktop = PlatformUtils.isDesktopTarget;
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
          if (!desktop)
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
                isDesktop: desktop,
                onHoverEnter: () => _hoverEnter(target: false),
                onHoverExit: _hoverExit,
                child: TapRegion(
                  groupId: this,
                  child: TokenDetailPopup(data: widget.data, history: _history),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _hidePopup({bool fromHover = false}) async {
    _hoverTimer?.cancel();
    if (!_isShowing) return;
    // Re-entering can reverse a hover dismissal. An explicit dismissal wins
    // over mouse enter/exit events produced during the closing animation.
    if (!fromHover) _openedBy = null;
    await _animController!.reverse();
    if (mounted && _isShowing && _animController!.isDismissed) {
      _removeOverlayImmediate();
    }
  }

  void _removeOverlayImmediate() {
    _hoverTimer?.cancel();
    if (!_isShowing) return;
    _animController?.stop();
    _openedBy = null;
    _detachScrollListener();
    void hide() {
      if (!mounted || _openedBy != null) return;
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

  void _activatePopup() {
    if (_openedBy == _PopupTrigger.activation) {
      _hidePopup();
    } else {
      // A click opens or pins the same panel, on either side of the hover delay.
      _showPopup(_PopupTrigger.activation);
    }
  }

  void _hoverEnter({required bool target}) {
    _hoverTimer?.cancel();
    if (_openedBy == _PopupTrigger.hover &&
        _animController!.status == AnimationStatus.reverse) {
      _animController!.forward();
    } else if (target && !_isShowing) {
      _hoverTimer = Timer(
        const Duration(milliseconds: 200),
        () => _showPopup(_PopupTrigger.hover),
      );
    }
  }

  void _hoverExit() {
    _hoverTimer?.cancel();
    if (_openedBy == _PopupTrigger.hover) {
      _hoverTimer = Timer(
        const Duration(milliseconds: 300),
        () => _hidePopup(fromHover: true),
      );
    }
  }

  void _attachScrollListener() {
    _detachScrollListener();
    try {
      final scrollable = Scrollable.maybeOf(context);
      _scrollPosition = scrollable?.position;
      _scrollPosition?.addListener(_removeOverlayImmediate);
    } catch (_) {}
  }

  void _detachScrollListener() {
    try {
      _scrollPosition?.removeListener(_removeOverlayImmediate);
    } catch (_) {}
    _scrollPosition = null;
  }

  @override
  Widget build(BuildContext context) {
    final desktop = PlatformUtils.isDesktopTarget;
    final items = context.select<SettingsProvider, Set<TokenFooterItem>>(
      (s) => s.tokenFooterItems,
    );
    final (wholeTurn, useEnglish) = context
        .select<SettingsProvider, (bool, bool)>(
          (s) => (s.showTotalTokens, s.useEnglishTokenFooter),
        );
    final price = items.contains(TokenFooterItem.cost) || _isShowing
        ? context.select<SettingsProvider, UsagePrice?>(
            (s) => widget.data.resolveModel(s).price,
          )
        : null;
    final id = widget.data.messageId;
    if (id != null &&
        _requestedId != id &&
        (_isShowing ||
            wholeTurn ||
            widget.data.last == null ||
            price?.schedule != null) &&
        widget.data.needsRequests(price)) {
      unawaited(_loadRequests(id));
    }
    Widget label = TokenFooterLabel(
      data: widget.data,
      history: _history,
      items: items,
      wholeTurn: wholeTurn,
      useEnglish: useEnglish,
      price: price,
      active: _isShowing,
      focusNode: _triggerFocus,
      onTap: _activatePopup,
    );
    if (desktop) {
      label = MouseRegion(
        onEnter: (_) => _hoverEnter(target: true),
        onExit: (_) => _hoverExit(),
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
          onTapOutside: desktop && _isShowing ? (_) => _hidePopup() : null,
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
    required this.useEnglish,
    this.history = const [],
    this.price,
    this.onTap,
    this.active = false,
    this.focusNode,
  });
  final MessageTokenUsage data;
  final List<TokenUsage> history;
  final Set<TokenFooterItem> items;
  final bool wholeTurn, useEnglish, active;
  final UsagePrice? price;
  final VoidCallback? onTap;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final footer = tokenFooterLocalizations(l, useEnglish: useEnglish);
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final u = data.forScope(wholeTurn);
    final labels = [
      for (final item in TokenFooterItem.values)
        if (items.contains(item))
          if (data.inlineValue(
                item,
                footer,
                u,
                price,
                wholeTurn: wholeTurn,
                history: history,
              )
              case final value?)
            value,
    ];
    // A message without any of the selected optional metrics still needs an
    // entry point to the breakdown (e.g. request count on a single request).
    if (labels.isEmpty) {
      labels.add(
        data.inlineValue(
          TokenFooterItem.total,
          footer,
          u,
          price,
          wholeTurn: wholeTurn,
        )!,
      );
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
        focusNode: focusNode,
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
        padding: const EdgeInsets.symmetric(
          horizontal: MessageTokenFooter.labelPadding,
        ),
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
    // Even a fully transparent popup participates in mouse hit testing. Keep
    // its desktop entrance inside the gap so the pointer stays on the footer.
    final travel = childSize.height * .15;
    final distance = PlatformUtils.isDesktopTarget
        ? math.min(gap, travel)
        : travel;
    final slide = (showBelow ? -distance : distance) * (1 - animation.value);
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
