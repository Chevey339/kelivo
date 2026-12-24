import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:super_sliver_list/super_sliver_list.dart';
import '../../../shared/widgets/scroll_layout_anchor.dart';

// ============================================================================
// Auto-follow ScrollController / ScrollPosition
// ============================================================================

/// ScrollController whose positions auto-pin to maxScrollExtent during layout.
///
/// When [shouldAutoFollow] returns true, the created [ScrollPosition] corrects
/// its pixel value to maxScrollExtent inside [applyContentDimensions] — i.e.
/// BEFORE paint — so there is zero visual lag between content growth and scroll
/// position update. This eliminates the 1-frame flicker that post-frame
/// `jumpTo(max)` cannot avoid.
class ChatAutoFollowScrollController extends ScrollController {
  ({int request, double pixels})? _reattach;
  bool get isRestoringReadingPosition => _reattach != null;

  /// Callback checked during layout to decide whether to auto-follow bottom.
  bool Function() shouldAutoFollow = () => false;

  /// Positioning request applied while the timeline is laid out.
  ///
  /// Unlike a post-frame `jumpTo`, this is consumed by the scroll position
  /// while the new list is being laid out, so an old conversation offset is
  /// never painted for the new conversation.
  bool _positionAtBottomDuringLayout = false;

  /// Whether the active bottom request must stand down while the user drags.
  ///
  /// Requests held across multiple frames yield to real gestures.
  bool _bottomRequestYieldsToUserScroll = false;
  int _layoutBottomRequest = 0;
  int? _openingBottomRequest;
  int _deferredLayoutRevision = 0;
  bool _preserveDistanceFromEndDuringLayout = false;
  double _preservedDistanceFromEnd = 0;
  int _layoutDistanceRequest = 0;

  /// Whether a layout positioning request is currently armed.
  ///
  /// While one is active it owns the scroll position for the upcoming layout,
  /// so anchor-restoring jumps scheduled by the list must stand down.
  bool get hasActiveLayoutPositioningRequest =>
      _positionAtBottomDuringLayout || _preserveDistanceFromEndDuringLayout;

  int requestPositionAtBottomDuringLayout({bool yieldsToUserScroll = false}) {
    _positionAtBottomDuringLayout = true;
    _bottomRequestYieldsToUserScroll = yieldsToUserScroll;
    _openingBottomRequest = null;
    return ++_layoutBottomRequest;
  }

  void finishPositionAtBottomDuringLayout(int request) {
    if (request == _layoutBottomRequest) {
      _positionAtBottomDuringLayout = false;
      _openingBottomRequest = null;
    }
  }

  Future<void> _positionAtBottomForOpening() async {
    final request = requestPositionAtBottomDuringLayout(
      yieldsToUserScroll: true,
    );
    _openingBottomRequest = request;
    _deferredLayoutRevision = 0;

    final binding = WidgetsBinding.instance;
    (double, int)? previousLayout;
    var stableFrames = 0;
    // AnimatedSize can keep the old extent on the frame it starts. Check for
    // two quiet frames and use only frames that layout already scheduled.
    do {
      await binding.endOfFrame;
      if (_openingBottomRequest != request) return;
      if (_deferredLayoutRevision == 0 || positions.length != 1) break;
      final position = this.position;
      if (!position.hasContentDimensions ||
          position.userScrollDirection != ScrollDirection.idle) {
        break;
      }
      final layout = (position.maxScrollExtent, _deferredLayoutRevision);
      stableFrames = layout == previousLayout ? stableFrames + 1 : 0;
      previousLayout = layout;
    } while (binding.hasScheduledFrame && stableFrames < 2);
    finishPositionAtBottomDuringLayout(request);
  }

  void _releaseOpeningBottom() {
    final request = _openingBottomRequest;
    if (request != null) finishPositionAtBottomDuringLayout(request);
  }

  int? requestPreserveDistanceFromEndDuringLayout() {
    if (!hasClients || positions.length != 1) return null;
    final position = this.position;
    _preservedDistanceFromEnd = position.maxScrollExtent - position.pixels;
    _preserveDistanceFromEndDuringLayout = true;
    return ++_layoutDistanceRequest;
  }

  void finishPreserveDistanceFromEndDuringLayout(int request) {
    if (request == _layoutDistanceRequest) {
      _preserveDistanceFromEndDuringLayout = false;
    }
  }

  @override
  void attach(ScrollPosition position) {
    // Flutter can reuse the position when draft restoration replaces a
    // controller with another of the same type. Follow the current owner.
    if (position is _AutoFollowScrollPosition) {
      position.controller = this;
    }
    super.attach(position);
  }

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) {
    return _AutoFollowScrollPosition(
      physics: physics,
      context: context,
      oldPosition: oldPosition,
      initialPixels: _reattach?.pixels ?? initialScrollOffset,
      controller: this,
    );
  }
}

class _AutoFollowScrollPosition extends ScrollPositionWithSingleContext
    with ScrollLayoutAnchor {
  _AutoFollowScrollPosition({
    required super.physics,
    required super.context,
    super.oldPosition,
    required super.initialPixels,
    required this.controller,
  });

  ChatAutoFollowScrollController controller;

  bool get _bottomRequestActive =>
      controller._positionAtBottomDuringLayout &&
      (!controller._bottomRequestYieldsToUserScroll ||
          userScrollDirection == ScrollDirection.idle);

  @override
  bool get isSettlingAtBottom =>
      controller._openingBottomRequest != null && _bottomRequestActive;

  @override
  void didScheduleDeferredLayout() {
    controller._deferredLayoutRevision++;
  }

  _IndexedScrollActivity beginIndexedAnimation(VoidCallback onCanceled) {
    clearScrollLayoutAnchor();
    final indexedActivity = _IndexedScrollActivity(this, onCanceled);
    beginActivity(indexedActivity);
    return indexedActivity;
  }

  bool updateIndexedAnimation(
    _IndexedScrollActivity indexedActivity,
    double value,
  ) {
    if (!identical(activity, indexedActivity)) return false;
    setPixels(value.clamp(minScrollExtent, maxScrollExtent));
    return true;
  }

  void finishIndexedAnimation(_IndexedScrollActivity indexedActivity) {
    if (identical(activity, indexedActivity)) indexedActivity.finish();
  }

  @override
  void jumpTo(double value) {
    controller._releaseOpeningBottom();
    // Until the jump is laid out, the render tree still shows the old location.
    // A newly decoded image must not anchor that content to the new position.
    clearScrollLayoutAnchor(invalidateLayout: hasPixels && value != pixels);
    super.jumpTo(value);
  }

  @override
  Future<void> animateTo(
    double to, {
    required Duration duration,
    required Curve curve,
  }) {
    controller._releaseOpeningBottom();
    clearScrollLayoutAnchor();
    return super.animateTo(to, duration: duration, curve: curve);
  }

  @override
  bool applyContentDimensions(double minScrollExtent, double maxScrollExtent) {
    final result = super.applyContentDimensions(
      minScrollExtent,
      maxScrollExtent,
    );
    // Measured rows can be taller than the new list's estimates. Clamp the
    // reattach seed during layout so the first paint has visible children.
    if (controller.isRestoringReadingPosition &&
        userScrollDirection == ScrollDirection.idle &&
        outOfRange) {
      correctPixels(pixels.clamp(this.minScrollExtent, this.maxScrollExtent));
      return false;
    }
    // Also guard on userScrollDirection here in the layout phase, because it
    // updates immediately via the scroll activity — earlier than the scroll-
    // controller listener that sets _isUserScrolling.  Without this check,
    // correctPixels would override the user's drag for one frame, causing a
    // "stuck / can't scroll up" feeling.
    final shouldPositionAtBottom =
        _bottomRequestActive ||
        (controller.shouldAutoFollow() &&
            userScrollDirection == ScrollDirection.idle);
    if (shouldPositionAtBottom) {
      clearScrollLayoutAnchor();
      final gap = this.maxScrollExtent - pixels;
      if (gap > 0.5 || (isSettlingAtBottom && gap < -0.5)) {
        correctPixels(this.maxScrollExtent);
        return false; // Force viewport re-layout with corrected position
      }
    }
    if (controller._preserveDistanceFromEndDuringLayout &&
        userScrollDirection == ScrollDirection.idle) {
      clearScrollLayoutAnchor();
      final target =
          (this.maxScrollExtent - controller._preservedDistanceFromEnd).clamp(
            this.minScrollExtent,
            this.maxScrollExtent,
          );
      if ((target - pixels).abs() > 0.5) {
        correctPixels(target);
        return false;
      }
    }
    if (activity is _IndexedScrollActivity ||
        activity is DrivenScrollActivity) {
      clearScrollLayoutAnchor();
    }
    final accepted = result && applyScrollLayoutAnchor();
    if (accepted && isSettlingAtBottom) reportOpeningLayoutOffset();
    return accepted;
  }
}

/// A single continuous scroll activity for an indexed target whose measured
/// offset can change while it enters SuperListView's cache area.
class _IndexedScrollActivity extends ScrollActivity {
  _IndexedScrollActivity(super.delegate, this._onCanceled);

  final VoidCallback _onCanceled;
  bool _finishing = false;
  bool _disposed = false;

  void finish() {
    if (_finishing) return;
    _finishing = true;
    delegate.goIdle();
  }

  void finishAfterDetach() {
    // A GlobalKey move can transfer this activity to a new ScrollPosition.
    // Wait until the subtree is active before dispatching scroll-end; a real
    // removal disposes the activity before this callback instead.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed) finish();
    });
  }

  @override
  bool get shouldIgnorePointer => true;

  @override
  bool get isScrolling => true;

  @override
  double get velocity => 0;

  @override
  void dispose() {
    _disposed = true;
    if (!_finishing) _onCanceled();
    super.dispose();
  }
}

// ============================================================================
// ChatScrollController
// ============================================================================

/// Controller for managing scroll behavior in the chat home page.
///
/// This controller handles:
/// - Auto-scroll to bottom during streaming (zero-lag via custom ScrollPosition)
/// - Jump to adjacent-message navigation
/// - Scroll to specific message by ID through a variable-extent index
/// - Scroll state monitoring (user scrolling detection)
/// - Visibility state for navigation buttons
class ChatScrollController {
  ChatScrollController({
    required this._scrollController,
    required this._onStateChanged,
    required this._getAutoScrollEnabled,
    this._getTopRevealInset,
    this.isGenerating,
  }) {
    final scrollController = _scrollController;
    _messageListController = ListController(
      onDetached: _cancelIndexedNavigationForDetach,
    );
    _scrollController.addListener(_onScrollControllerChanged);

    // Wire auto-follow callback for zero-lag bottom pinning
    if (scrollController is ChatAutoFollowScrollController) {
      scrollController.shouldAutoFollow = () =>
          _checkAutoScrollEnabled() &&
          (isGenerating?.call() ?? false) &&
          _autoStickToBottom &&
          !_isUserScrolling &&
          !_explicitBottomAnimationInProgress;
    }
  }

  final ScrollController _scrollController;
  final VoidCallback _onStateChanged;
  final bool Function() _getAutoScrollEnabled;
  final double Function()? _getTopRevealInset;
  final bool Function()? isGenerating;

  /// Index and extent state shared with the message list.
  late final ListController _messageListController;

  // ============================================================================
  // State Fields
  // ============================================================================

  /// Whether to show the jump-to-bottom button.
  bool _showJumpToBottom = false;
  bool get showJumpToBottom => _showJumpToBottom;

  /// Whether the navigation buttons should be visible (based on scroll activity).
  bool _showNavButtons = false;
  bool get showNavButtons => _showNavButtons;

  /// Timer for auto-hiding navigation buttons.
  Timer? _navButtonsHideTimer;
  static const int _navButtonsHideDelayMs = 2000;

  /// Whether user scrolling has paused follow until they return to the bottom.
  bool _isUserScrolling = false;
  bool get isUserScrolling => _isUserScrolling;

  /// Whether auto-scroll should stick to bottom.
  bool _autoStickToBottom = true;
  bool get autoStickToBottom => _autoStickToBottom;

  /// Live held bottom pin (see [stickToBottomAfterGeneration]).
  Timer? _bottomHoldTimer;
  int? _bottomHoldRequest;

  /// Request currently queued for the next-frame bottom scroll.
  int? _scheduledBottomScrollRequest;

  /// A driven scroll and the layout-time tail pin must never own pixels in the
  /// same frame.
  bool _explicitBottomAnimationInProgress = false;
  bool get explicitBottomAnimationInProgress =>
      _explicitBottomAnimationInProgress;
  int _bottomScrollRequest = 0;
  int _deferredBottomRequest = 0;
  int _indexedNavigationRequest = 0;
  AnimationController? _indexedAnimationController;
  _IndexedScrollActivity? _indexedScrollActivity;

  /// Anchor for chained adjacent-message navigation.
  String? _lastJumpUserMessageId;
  String? get lastJumpUserMessageId => _lastJumpUserMessageId;

  /// Tolerance for "near bottom" detection.
  static const double _autoScrollSnapTolerance = 56.0;

  // ============================================================================
  // Public Getters
  // ============================================================================

  /// Get the underlying scroll controller.
  ScrollController get scrollController => _scrollController;

  /// Get the indexed controller attached to the message list.
  ListController get messageListController => _messageListController;

  /// Check if scroll controller has clients attached.
  bool get hasClients => _scrollController.hasClients;

  // ============================================================================
  // Scroll State Detection
  // ============================================================================

  bool _checkAutoScrollEnabled() {
    final enabled = _getAutoScrollEnabled();
    // Content can grow without changing pixels while follow is off. Track
    // detachment so re-enabling does not pull the reader down. Layout changes
    // may briefly attach both the old and new positions to this controller.
    if (!enabled &&
        _scrollController.positions.any(
          (position) =>
              position.hasContentDimensions && position.extentAfter > 1,
        )) {
      _autoStickToBottom = false;
    }
    return enabled;
  }

  /// Check if the scroll position is near the bottom.
  bool isNearBottom([double tolerance = _autoScrollSnapTolerance]) {
    if (!_scrollController.hasClients) return true;
    final pos = _scrollController.position;
    return (pos.maxScrollExtent - pos.pixels) <= tolerance;
  }

  /// Keeps an already-bottom-aligned mobile timeline pinned while its viewport
  /// shrinks, for example as the software keyboard opens.
  ///
  /// This must be requested before the new viewport dimensions are laid out;
  /// otherwise the old pixel offset paints one frame above the new bottom.
  bool pinBottomDuringViewportResizeIfNeeded() {
    if (_isUserScrolling || !isNearBottom(24)) return false;
    if (_scrollController case ChatAutoFollowScrollController controller
        when controller._openingBottomRequest != null) {
      return true;
    }
    positionAtBottomOnNextLayout();
    return true;
  }

  /// Check if the scroll view has enough content to scroll.
  ///
  /// [minExtent] - Minimum scroll extent to consider scrollable (default: 56.0).
  bool hasEnoughContentToScroll([double minExtent = 56.0]) {
    if (!_scrollController.hasClients) return false;
    return _scrollController.position.maxScrollExtent >= minExtent;
  }

  /// Handle scroll controller changes (called from scroll listener).
  void _onScrollControllerChanged() {
    try {
      if (!_scrollController.hasClients) return;
      final direction = _scrollController.position.userScrollDirection;
      // Button visibility may tolerate a small gap, but following must not
      // resume inside that band after the user has scrolled up.
      final atBottom = isNearBottom(24);
      if (direction == ScrollDirection.forward) {
        // A wheel event resets its direction before the next layout, so a
        // pending bottom pin must be canceled before the frame is scheduled.
        _cancelProgrammaticNavigation();
        _isUserScrolling = true;
        _autoStickToBottom = false;
      } else if (!isNearBottom(1)) {
        _autoStickToBottom = false;
      } else {
        // Keyboard scrolling can arrive with an idle userScrollDirection.
        // Resume only at the actual bottom, never within the button's band.
        _isUserScrolling = false;
        _autoStickToBottom = true;
      }
      final shouldShow = !atBottom;
      if (_showJumpToBottom != shouldShow) {
        _showJumpToBottom = shouldShow;
        _onStateChanged();
      }
    } catch (_) {}
  }

  /// Records scroll intent from a real pointer, wheel, or keyboard input.
  /// Programmatic position changes must never call this method.
  void handleUserScrollIntent() {
    _cancelProgrammaticNavigation();
    final returnedToBottom =
        _scrollController.hasClients &&
        isNearBottom(1) &&
        _scrollController.position.userScrollDirection !=
            ScrollDirection.forward;
    _isUserScrolling = !returnedToBottom;
    _autoStickToBottom = returnedToBottom;
    _lastJumpUserMessageId = null;
    if (!_showNavButtons) {
      _showNavButtons = true;
      _onStateChanged();
    }
    _resetNavButtonsHideTimer();
  }

  /// Reset the auto-hide timer for navigation buttons.
  void _resetNavButtonsHideTimer() {
    _navButtonsHideTimer?.cancel();
    _navButtonsHideTimer = Timer(
      const Duration(milliseconds: _navButtonsHideDelayMs),
      () {
        if (_showNavButtons) {
          _showNavButtons = false;
          _onStateChanged();
        }
      },
    );
  }

  /// Show navigation buttons manually (e.g., when user taps a button).
  void revealNavButtons() {
    if (!_showNavButtons) {
      _showNavButtons = true;
      _onStateChanged();
    }
    _resetNavButtonsHideTimer();
  }

  /// Hide navigation buttons immediately.
  void hideNavButtons() {
    _navButtonsHideTimer?.cancel();
    if (_showNavButtons) {
      _showNavButtons = false;
      _onStateChanged();
    }
  }

  // ============================================================================
  // Scroll To Bottom Methods
  // ============================================================================

  /// Position the timeline at its tail before the next paint.
  ///
  /// The initial position participates in layout instead of correcting a
  /// visible frame afterward. The flag remains active for the whole frame
  /// because a lazy viewport may refine its max extent more than once
  /// during layout.
  void positionAtBottomOnNextLayout() => _positionAtBottom();

  /// Keep an opening conversation at its tail as lazy extents are refined.
  void positionAtBottomOnOpen() =>
      _positionAtBottom(settleContent: !(isGenerating?.call() ?? false));

  /// Restore a temporarily unmounted timeline. For a history bookmark,
  /// [align] returns false if it first had to reveal an unmeasured row.
  Future<void> resumeReadingPosition({
    double? initialPixels,
    bool Function(ScrollPosition)? align,
  }) async {
    if (align == null) {
      positionAtBottomOnOpen();
    } else {
      beginSourceNavigation();
    }
    final controller = _scrollController;
    if (initialPixels == null ||
        controller is! ChatAutoFollowScrollController) {
      return;
    }
    final request = _indexedNavigationRequest;
    controller._reattach = (request: request, pixels: initialPixels);
    try {
      for (var pass = 0; pass < 2; pass++) {
        await WidgetsBinding.instance.endOfFrame;
        if (request != _indexedNavigationRequest ||
            !controller.isRestoringReadingPosition) {
          return;
        }
        final position = controller.positions.singleOrNull;
        if (position == null ||
            align == null ||
            position.userScrollDirection != ScrollDirection.idle ||
            align(position)) {
          return;
        }
      }
    } finally {
      if (controller._reattach?.request == request) controller._reattach = null;
    }
  }

  void _positionAtBottom({bool settleContent = false}) {
    _cancelProgrammaticNavigation(stopDrivenScroll: true);
    _lastJumpUserMessageId = null;
    _isUserScrolling = false;
    _autoStickToBottom = true;
    final controller = _scrollController;
    if (controller is! ChatAutoFollowScrollController) {
      _scheduleExplicitScrollToBottom(animate: false);
      return;
    }
    if (settleContent) {
      unawaited(controller._positionAtBottomForOpening());
      return;
    }
    final request = controller.requestPositionAtBottomDuringLayout();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      controller.finishPositionAtBottomDuringLayout(request);
    });
  }

  void _releaseOpeningPosition() {
    final controller = _scrollController;
    if (controller is ChatAutoFollowScrollController) {
      controller._reattach = null;
      controller._releaseOpeningBottom();
    }
  }

  /// Resolve the actual indexed tail before a switched conversation is shown.
  ///
  /// A lazy list's first maxScrollExtent can still be based on estimated item
  /// heights. Avoid treating that estimate as the destination: request the
  /// last item directly and wait for the tail extent to become concrete.
  Future<void> settleAtBottomBeforeReveal() async {
    final controller = _scrollController;
    if (controller is ChatAutoFollowScrollController &&
        controller._openingBottomRequest != null &&
        _messageListController.isAttached) {
      // The opening layout already owns the tail, including viewport padding.
      return;
    }
    _cancelProgrammaticNavigation(stopDrivenScroll: true);
    _lastJumpUserMessageId = null;
    _isUserScrolling = false;
    _autoStickToBottom = true;

    for (var pass = 0; pass < 3; pass++) {
      if (_scrollController.hasClients && _messageListController.isAttached) {
        break;
      }
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!_scrollController.hasClients) return;

    final request = ++_bottomScrollRequest;
    await _animateToBottom(animate: false, request: request);
  }

  /// Scroll to the bottom of the list.
  ///
  /// [animate] - Whether to animate the scroll (default: true).
  void scrollToBottom({bool animate = true}) {
    _autoStickToBottom = true;
    final generating = isGenerating?.call() ?? false;
    _scheduleExplicitScrollToBottom(animate: animate && !generating);
  }

  /// Force scroll to bottom (used when user explicitly clicks the button).
  void forceScrollToBottom({bool animate = true}) {
    _cancelProgrammaticNavigation(stopDrivenScroll: true);
    _isUserScrolling = false;
    _lastJumpUserMessageId = null;
    revealNavButtons();
    _autoStickToBottom = true;
    _scheduleExplicitScrollToBottom(animate: animate);
  }

  /// Force scroll after rebuilds when switching topics/conversations.
  void forceScrollToBottomSoon({
    bool animate = true,
    Duration postSwitchDelay = const Duration(milliseconds: 220),
  }) {
    _isUserScrolling = false;
    final request = ++_deferredBottomRequest;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (request == _deferredBottomRequest) {
        scrollToBottom(animate: animate);
      }
    });
    Future.delayed(postSwitchDelay, () {
      if (request == _deferredBottomRequest) {
        scrollToBottom(animate: animate);
      }
    });
  }

  /// After generation ends, pin to bottom if the user was still following.
  ///
  /// Layout-phase auto-follow requires [isGenerating], which is already false
  /// when the terminal message widget is swapped in and typically grows.
  void stickToBottomAfterGeneration() {
    if (!_getAutoScrollEnabled()) return;
    if (!_autoStickToBottom || _isUserScrolling) return;
    // The tail keeps changing height for a few frames after the reply ends:
    // the terminal widget adds its action bar and token stats, a finished
    // thinking card collapses, the sanitized content is republished. Each of
    // those lands after layout-phase follow has been switched off, so catching
    // up afterwards — instantly or animated — is visible as the timeline
    // jumping and then sliding. Holding the layout pin across that window
    // absorbs the height changes before they are ever painted.
    _holdBottomDuringLayout(_postGenerationPinWindow);
  }

  /// How long the bottom pin is held after generation ends.
  static const Duration _postGenerationPinWindow = Duration(milliseconds: 450);

  /// Pin to the tail during layout for [duration], yielding to real gestures.
  void _holdBottomDuringLayout(Duration duration) {
    final controller = _scrollController;
    if (controller is! ChatAutoFollowScrollController) {
      _scheduleExplicitScrollToBottom(animate: false);
      return;
    }
    _cancelProgrammaticNavigation();
    final request = controller.requestPositionAtBottomDuringLayout(
      yieldsToUserScroll: true,
    );
    _bottomHoldRequest = request;
    _bottomHoldTimer = Timer(duration, _releaseBottomHold);
  }

  /// Ends an active held pin, if any.
  void _releaseBottomHold() {
    _bottomHoldTimer?.cancel();
    _bottomHoldTimer = null;
    final request = _bottomHoldRequest;
    if (request == null) return;
    _bottomHoldRequest = null;
    final controller = _scrollController;
    if (controller is ChatAutoFollowScrollController) {
      controller.finishPositionAtBottomDuringLayout(request);
    }
  }

  /// Ensure scroll reaches bottom even after widget tree transitions.
  void scrollToBottomSoon({bool animate = true}) {
    final request = ++_deferredBottomRequest;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (request == _deferredBottomRequest) {
        scrollToBottom(animate: animate);
      }
    });
    Future.delayed(const Duration(milliseconds: 120), () {
      // The retry exists for widget-tree transitions that invalidate the
      // post-frame attempt; restarting a live animation here would cause a
      // visible velocity discontinuity instead.
      if (request == _deferredBottomRequest &&
          !_explicitBottomAnimationInProgress) {
        scrollToBottom(animate: animate);
      }
    });
  }

  /// Auto-scroll to bottom if conditions are met (called from onStreamTick).
  ///
  /// With [ChatAutoFollowScrollController], the custom [ScrollPosition] handles
  /// bottom-pinning during layout automatically. This method is kept as a
  /// lightweight safety-net for edge cases (e.g. plain ScrollController).
  void autoScrollToBottomIfNeeded() {
    if (!_checkAutoScrollEnabled() || !_autoStickToBottom || _isUserScrolling) {
      return;
    }
    // With the custom ScrollPosition, bottom-pinning happens inside
    // applyContentDimensions (during layout, before paint). No post-frame
    // callback needed for the streaming path.
    // Only schedule an explicit jump as fallback for plain ScrollControllers.
    if (_scrollController is! ChatAutoFollowScrollController) {
      _scheduleExplicitScrollToBottom(animate: false);
    }
  }

  /// Schedule an explicit scroll to bottom (batched via post-frame callback).
  ///
  /// Used for user-triggered "go to bottom" and as fallback for streaming
  /// auto-scroll when the custom [ScrollPosition] is not available.
  void _scheduleExplicitScrollToBottom({bool animate = true}) {
    _releaseOpeningPosition();
    final request = ++_bottomScrollRequest;
    _scheduledBottomScrollRequest = request;
    _explicitBottomAnimationInProgress =
        animate && _scrollController.hasClients;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (_scheduledBottomScrollRequest == request) {
        _scheduledBottomScrollRequest = null;
      }
      if (request != _bottomScrollRequest) return;
      await _animateToBottom(animate: animate, request: request);
    });
  }

  /// Animate or jump to the bottom of the scroll view.
  ///
  /// Used for explicit scroll-to-bottom requests (user-triggered button,
  /// conversation switch, etc.). Streaming auto-scroll is handled by the
  /// custom [ScrollPosition] instead.
  Future<void> _animateToBottom({
    bool animate = true,
    required int request,
  }) async {
    try {
      if (request != _bottomScrollRequest || !_scrollController.hasClients) {
        return;
      }
      _explicitBottomAnimationInProgress = false;

      // Prevent using a controller while it is still attached to both the old
      // and new conversation. Keep this awaitable for pre-reveal settling.
      if (_scrollController.positions.length != 1) {
        await WidgetsBinding.instance.endOfFrame;
        if (request != _bottomScrollRequest ||
            _scrollController.positions.length != 1) {
          return;
        }
      }
      final pos = _scrollController.position;
      final hasIndexedTail =
          _messageListController.isAttached &&
          _messageListController.numberOfItems > 0;
      if (hasIndexedTail) {
        final lastIndex = _messageListController.numberOfItems - 1;
        final target = pos.maxScrollExtent;
        if ((target - pos.pixels).abs() <= 0.5) {
          _updateJumpToBottomVisibility(false);
          _autoStickToBottom = true;
          return;
        }
        if (animate) {
          _explicitBottomAnimationInProgress = true;
          try {
            await _animateToMessageIndex(
              index: lastIndex,
              alignment: 1,
              bottomRequest: request,
            );
          } finally {
            if (request == _bottomScrollRequest) {
              _explicitBottomAnimationInProgress = false;
            }
          }
          if (request != _bottomScrollRequest) return;
          _updateJumpToBottomVisibility(false);
          _autoStickToBottom = true;
          return;
        }
        for (var pass = 0; pass < 4; pass++) {
          if (request != _bottomScrollRequest ||
              !_scrollController.hasClients ||
              !_messageListController.isAttached ||
              lastIndex >= _messageListController.numberOfItems) {
            return;
          }
          _messageListController.jumpToItem(
            index: lastIndex,
            scrollController: _scrollController,
            alignment: 1,
          );
          await WidgetsBinding.instance.endOfFrame;
          if (request != _bottomScrollRequest) return;
          final visible = _messageListController.visibleRange;
          final extentIsEstimated = _messageListController
              .extentForIndex(lastIndex)
              .$2;
          if (!extentIsEstimated &&
              visible != null &&
              visible.$1 <= lastIndex &&
              visible.$2 >= lastIndex &&
              pass > 0) {
            break;
          }
        }
        if (request != _bottomScrollRequest) return;
        final tailPosition = _scrollController.position;
        if (tailPosition.maxScrollExtent - tailPosition.pixels > 0.5) {
          tailPosition.jumpTo(tailPosition.maxScrollExtent);
          await WidgetsBinding.instance.endOfFrame;
        }
        if (request != _bottomScrollRequest) return;
        _updateJumpToBottomVisibility(false);
        _autoStickToBottom = true;
        return;
      }

      final start = pos.pixels;
      final target = pos.maxScrollExtent;
      final distance = (target - start).abs();
      final animateNearby = animate && distance >= 0.5;

      if (animateNearby) {
        final durationMs = distance < 500
            ? 250
            : distance < 2000
            ? 350
            : 450;
        pos.jumpTo(start.clamp(pos.minScrollExtent, pos.maxScrollExtent));
        _explicitBottomAnimationInProgress = true;
        try {
          await pos.animateTo(
            target.clamp(pos.minScrollExtent, pos.maxScrollExtent),
            duration: Duration(milliseconds: durationMs),
            curve: Curves.easeOutCubic,
          );
        } finally {
          if (request == _bottomScrollRequest) {
            _explicitBottomAnimationInProgress = false;
          }
        }
      } else if (distance >= 0.5) {
        pos.jumpTo(target);
      }

      if (request != _bottomScrollRequest) return;
      _updateJumpToBottomVisibility(false);
      _autoStickToBottom = true;
    } catch (_) {}
  }

  void _updateJumpToBottomVisibility(bool show) {
    if (_showJumpToBottom != show) {
      _showJumpToBottom = show;
      _onStateChanged();
    }
  }

  // ============================================================================
  // Navigation Methods
  // ============================================================================

  double _currentTopRevealInset() {
    try {
      final inset = _getTopRevealInset?.call() ?? 0.0;
      if (!inset.isFinite || inset <= 0) return 0;
      if (!_scrollController.hasClients) return inset;
      return inset
          .clamp(0.0, _scrollController.position.viewportDimension)
          .toDouble();
    } catch (_) {
      return 0;
    }
  }

  double _messageRevealOffset(int index, double alignment) {
    // This is the same offset query used internally by jumpToItem.
    // ignore: invalid_use_of_visible_for_testing_member
    final rawOffset = _messageListController.getOffsetToReveal(
      index,
      alignment,
    );
    final normalizedAlignment = alignment.clamp(0.0, 1.0).toDouble();
    return rawOffset - _currentTopRevealInset() * (1.0 - normalizedAlignment);
  }

  void _correctMessageReveal(int index, double alignment) {
    if (!_scrollController.hasClients ||
        !_messageListController.isAttached ||
        index < 0 ||
        index >= _messageListController.numberOfItems) {
      return;
    }
    final position = _scrollController.position;
    final target = _messageRevealOffset(
      index,
      alignment,
    ).clamp(position.minScrollExtent, position.maxScrollExtent).toDouble();
    if ((position.pixels - target).abs() > 0.5) {
      position.jumpTo(target);
    }
  }

  int? _firstVisibleMessageBelowTopOverlay() {
    if (!_scrollController.hasClients || !_messageListController.isAttached) {
      return null;
    }
    final visible = _messageListController.visibleRange;
    if (visible == null) return null;
    final topBoundary =
        _scrollController.position.pixels + _currentTopRevealInset();
    for (var index = visible.$1; index <= visible.$2; index++) {
      if (index < 0 || index >= _messageListController.numberOfItems) continue;
      // ignore: invalid_use_of_visible_for_testing_member
      final leading = _messageListController.getOffsetToReveal(index, 0);
      final extent = _messageListController.extentForIndex(index).$1;
      if (leading + extent > topBoundary + 0.5) return index;
    }
    return visible.$2;
  }

  /// Scroll to the top of the list.
  void scrollToTop({bool animate = true}) {
    try {
      if (!_scrollController.hasClients) return;
      _cancelProgrammaticNavigation(stopDrivenScroll: true);
      _lastJumpUserMessageId = null;
      revealNavButtons();

      if (animate) {
        final pos = _scrollController.position;
        final distance = pos.pixels;
        final durationMs = distance < 200
            ? 150
            : distance < 800
            ? 220
            : 300;
        pos.animateTo(
          0.0,
          duration: Duration(milliseconds: durationMs),
          curve: Curves.easeOutCubic,
        );
      } else {
        _scrollController.jumpTo(0.0);
      }
    } catch (_) {}
  }

  /// Jump to the message immediately before the current indexed anchor.
  Future<bool> jumpToPreviousQuestion({
    required List<dynamic> messages,
    required int Function(String id) indexOfId,
  }) async {
    try {
      if (!_scrollController.hasClients || !_messageListController.isAttached) {
        return false;
      }
      if (messages.isEmpty) return false;

      revealNavButtons();

      final cursorIndex = _lastJumpUserMessageId == null
          ? -1
          : indexOfId(_lastJumpUserMessageId!);
      final anchor = cursorIndex >= 0
          ? cursorIndex
          : (_firstVisibleMessageBelowTopOverlay() ?? messages.length - 1);

      final target = anchor - 1;
      if (target < 0) {
        _lastJumpUserMessageId = null;
        return false;
      }

      _lastJumpUserMessageId = messages[target].id;
      await _animateToMessageIndex(index: target, alignment: 0);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Jump to the message immediately after the current indexed anchor.
  Future<bool> jumpToNextQuestion({
    required List<dynamic> messages,
    required int Function(String id) indexOfId,
  }) async {
    try {
      if (!_scrollController.hasClients || !_messageListController.isAttached) {
        return false;
      }
      if (messages.isEmpty) return false;

      revealNavButtons();

      final cursorIndex = _lastJumpUserMessageId == null
          ? -1
          : indexOfId(_lastJumpUserMessageId!);
      final anchor = cursorIndex >= 0
          ? cursorIndex
          : (_firstVisibleMessageBelowTopOverlay() ?? 0);

      final target = anchor + 1;
      if (target >= messages.length) {
        _lastJumpUserMessageId = null;
        return false;
      }

      _lastJumpUserMessageId = messages[target].id;
      await _animateToMessageIndex(index: target, alignment: 0);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Scroll to a specific message by index (from mini map or search).
  ///
  /// Direct index positioning: distant targets do not build or animate
  /// through every intermediate message.
  Future<bool> scrollToMessageId({
    required String targetId,
    required int targetIndex,
    bool Function()? isCurrent,
  }) async {
    try {
      if (!_scrollController.hasClients || !_messageListController.isAttached) {
        return false;
      }
      if (targetIndex < 0) return false;
      if (targetIndex >= _messageListController.numberOfItems) return false;
      _cancelProgrammaticNavigation(stopDrivenScroll: true);
      final request = ++_indexedNavigationRequest;
      _messageListController.jumpToItem(
        index: targetIndex,
        scrollController: _scrollController,
        alignment: 0,
      );
      _correctMessageReveal(targetIndex, 0);
      for (var pass = 0; pass < 3; pass++) {
        await WidgetsBinding.instance.endOfFrame;
        if (request != _indexedNavigationRequest ||
            isCurrent?.call() == false ||
            !_scrollController.hasClients ||
            !_messageListController.isAttached ||
            targetIndex >= _messageListController.numberOfItems) {
          return false;
        }
        _correctMessageReveal(targetIndex, 0);
        final estimated = _messageListController.extentForIndex(targetIndex).$2;
        if (!estimated && pass > 0) break;
      }
      _lastJumpUserMessageId = targetId;
      return true;
    } catch (_) {
      return false;
    }
  }

  void beginSourceNavigation() {
    _cancelProgrammaticNavigation(stopDrivenScroll: true);
    _autoStickToBottom = false;
  }

  /// Center the source line inside the unobscured part of the chat viewport.
  /// Its global geometry is re-read by the caller as lazy block heights settle.
  void scrollToSourceRect(Rect rect, {required double bottomInset}) {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    final box = position.context.storageContext.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    beginSourceNavigation();
    final top = box.localToGlobal(Offset.zero).dy + _currentTopRevealInset();
    final bottom =
        box.localToGlobal(Offset(0, box.size.height)).dy - bottomInset;
    final target = (position.pixels + rect.center.dy - (top + bottom) / 2)
        .clamp(position.minScrollExtent, position.maxScrollExtent);
    if ((target - position.pixels).abs() > .5) position.jumpTo(target);
  }

  Future<void> _animateToMessageIndex({
    required int index,
    required double alignment,
    int? bottomRequest,
  }) async {
    if (!_scrollController.hasClients ||
        !_messageListController.isAttached ||
        index < 0 ||
        index >= _messageListController.numberOfItems) {
      return;
    }
    if (bottomRequest == null) {
      _cancelProgrammaticNavigation(stopDrivenScroll: true);
      _autoStickToBottom = false;
    } else {
      if (bottomRequest != _bottomScrollRequest) return;
      _cancelIndexedNavigation();
    }
    final request = ++_indexedNavigationRequest;
    final position = _scrollController.position;
    final estimatedDistance =
        ((bottomRequest == null
                    ? _messageRevealOffset(index, alignment)
                    : position.maxScrollExtent) -
                position.pixels)
            .abs();
    final duration = estimatedDistance < 320
        ? const Duration(milliseconds: 220)
        : estimatedDistance < 1000
        ? const Duration(milliseconds: 280)
        : const Duration(milliseconds: 360);
    final animationController = AnimationController(
      vsync: position.context.vsync,
      duration: duration,
    );
    _indexedAnimationController = animationController;
    _IndexedScrollActivity? indexedActivity;
    if (position is _AutoFollowScrollPosition) {
      late final _IndexedScrollActivity startedActivity;
      startedActivity = position.beginIndexedAnimation(
        () => _cancelIndexedAnimationFromActivity(startedActivity),
      );
      indexedActivity = startedActivity;
      _indexedScrollActivity = startedActivity;
    }
    final animation = CurvedAnimation(
      parent: animationController,
      curve: Curves.easeOutCubic,
    );
    var previousProgress = 0.0;
    bool movePosition(double value) {
      final activity = indexedActivity;
      if (position is _AutoFollowScrollPosition && activity != null) {
        return position.updateIndexedAnimation(activity, value);
      }
      position.jumpTo(value);
      position.isScrollingNotifier.value = true;
      return true;
    }

    void updatePosition() {
      if (request != _indexedNavigationRequest ||
          (bottomRequest != null && bottomRequest != _bottomScrollRequest) ||
          !_scrollController.hasClients ||
          !_messageListController.isAttached ||
          index >= _messageListController.numberOfItems) {
        animationController.stop(canceled: false);
        return;
      }

      // SuperListView can replace an estimated extent with the real extent
      // while the target enters its cache area. Re-read the indexed offset on
      // every tick so that correction is absorbed by this one continuous
      // animation instead of becoming a visible jump after it.
      final target =
          (bottomRequest == null
                  ? _messageRevealOffset(index, alignment)
                  : position.maxScrollExtent)
              .clamp(position.minScrollExtent, position.maxScrollExtent);
      final progress = animation.value;
      final remainingProgress = 1.0 - previousProgress;
      final stepProgress = remainingProgress <= 0.0001
          ? 1.0
          : ((progress - previousProgress) / remainingProgress).clamp(0.0, 1.0);
      // Interpolate from the current pixels through only the remaining
      // progress. If a lazy extent changes, this spreads the correction over
      // the rest of the animation instead of applying all elapsed progress to
      // the new target in one frame.
      final next = position.pixels + (target - position.pixels) * stepProgress;
      previousProgress = progress;
      if ((next - position.pixels).abs() > 0.01) {
        if (!movePosition(next)) {
          animationController.stop(canceled: false);
        }
      }
    }

    animation.addListener(updatePosition);
    if (indexedActivity == null) position.isScrollingNotifier.value = true;
    try {
      await animationController.forward().orCancel;
    } on TickerCanceled {
      // A new navigation request, user gesture, or detached timeline owns the
      // next position. Cancellation is an expected terminal state.
    } finally {
      animation.removeListener(updatePosition);
      animation.dispose();
      if (identical(_indexedAnimationController, animationController)) {
        _indexedAnimationController = null;
        final activity = indexedActivity;
        if (identical(_indexedScrollActivity, activity)) {
          _indexedScrollActivity = null;
          if (position is _AutoFollowScrollPosition && activity != null) {
            position.finishIndexedAnimation(activity);
          }
        } else if (activity == null) {
          position.isScrollingNotifier.value = false;
        }
        animationController.dispose();
      }
    }
  }

  void _cancelIndexedAnimationFromActivity(
    _IndexedScrollActivity indexedActivity,
  ) {
    if (!identical(_indexedScrollActivity, indexedActivity)) return;
    _indexedScrollActivity = null;
    _indexedNavigationRequest++;
    final animationController = _indexedAnimationController;
    _indexedAnimationController = null;
    animationController?.stop();
    animationController?.dispose();
  }

  void _cancelIndexedNavigationForDetach() {
    _indexedNavigationRequest++;
    // Do not dispatch through a deactivated tree. If this is a reparent,
    // finish the transferred activity once its ScrollPosition is active.
    _indexedScrollActivity?.finishAfterDetach();
    _indexedScrollActivity = null;
    final animationController = _indexedAnimationController;
    _indexedAnimationController = null;
    animationController?.stop();
    animationController?.dispose();
  }

  void _cancelIndexedNavigation() {
    _indexedNavigationRequest++;
    final indexedActivity = _indexedScrollActivity;
    _indexedScrollActivity = null;
    if (indexedActivity != null &&
        _scrollController.hasClients &&
        _scrollController.position is _AutoFollowScrollPosition) {
      (_scrollController.position as _AutoFollowScrollPosition)
          .finishIndexedAnimation(indexedActivity);
    }
    final animationController = _indexedAnimationController;
    _indexedAnimationController = null;
    if (animationController == null) return;
    if (_scrollController.hasClients && indexedActivity == null) {
      _scrollController.position.isScrollingNotifier.value = false;
    }
    animationController.stop();
    animationController.dispose();
  }

  void _cancelProgrammaticNavigation({bool stopDrivenScroll = false}) {
    _releaseOpeningPosition();
    _releaseBottomHold();
    _bottomScrollRequest++;
    _deferredBottomRequest++;
    _scheduledBottomScrollRequest = null;
    _cancelIndexedNavigation();
    _explicitBottomAnimationInProgress = false;
    if (!stopDrivenScroll || !_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position is ScrollPositionWithSingleContext) {
      position.goIdle();
    }
  }

  // ============================================================================
  // State Modifiers
  // ============================================================================

  /// Reset the last jump user message ID (e.g., when starting new navigation).
  void resetLastJumpUserMessageId() {
    _cancelIndexedNavigation();
    _lastJumpUserMessageId = null;
  }

  /// Set auto-stick-to-bottom state.
  void setAutoStickToBottom(bool value) {
    _autoStickToBottom = value;
  }

  /// Reset user scrolling state (e.g., when force scrolling).
  void resetUserScrolling() {
    _isUserScrolling = false;
  }

  // ============================================================================
  // Cleanup
  // ============================================================================

  /// Dispose of resources.
  void dispose() {
    _releaseOpeningPosition();
    _scrollController.removeListener(_onScrollControllerChanged);
    _navButtonsHideTimer?.cancel();
    _bottomHoldTimer?.cancel();
    _cancelIndexedNavigation();
    _messageListController.dispose();
  }
}
