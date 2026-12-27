import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../../core/services/provider_balance_refresh.dart';

/// Observes only mounted, foreground surfaces. The chat composer also needs
/// updates while its warning is empty (and has no painted area).
class UsageVisibility extends StatefulWidget {
  const UsageVisibility({
    super.key,
    required this.entries,
    required this.child,
    this.composer = false,
  });
  final List<ProviderBalanceEntry> entries;
  final Widget child;
  final bool composer;

  @override
  State<UsageVisibility> createState() => _UsageVisibilityState();
}

class _UsageVisibilityState extends State<UsageVisibility> {
  final _key = UniqueKey();
  bool _painted = false;
  bool _current = false;
  final _detach = <VoidCallback>[];

  void _stop() {
    for (final stop in _detach) {
      stop();
    }
    _detach.clear();
  }

  void _sync() {
    if (_current && (_painted || widget.composer)) {
      if (_detach.isEmpty) {
        for (final entry in widget.entries) {
          _detach.add(entry.attachVisibleBadge());
        }
      }
    } else {
      _stop();
    }
  }

  @override
  void didUpdateWidget(UsageVisibility oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(widget.entries, oldWidget.entries)) _stop();
  }

  @override
  void dispose() {
    VisibilityDetectorController.instance.forget(_key);
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _current =
        (ModalRoute.isCurrentOf(context) ?? true) &&
        TickerMode.valuesOf(context).enabled;
    _sync();
    if (widget.composer) return widget.child;
    return VisibilityDetector(
      key: _key,
      onVisibilityChanged: (info) {
        if (!mounted) return;
        _painted = info.visibleFraction > 0;
        _sync();
      },
      child: widget.child,
    );
  }
}
