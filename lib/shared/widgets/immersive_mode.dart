import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Hide the system bars only while the requesting mobile route is on top.
class ImmersiveMode extends StatefulWidget {
  const ImmersiveMode({super.key, this.enabled = true, required this.child});

  final bool enabled;
  final Widget child;

  @override
  State<ImmersiveMode> createState() => _ImmersiveModeState();
}

class _ImmersiveModeState extends State<ImmersiveMode>
    with WidgetsBindingObserver {
  // A popped image viewer can dispose after the reader underneath has
  // reclaimed the window. Never retain either route in the shared token.
  static Object? _owner;
  final _token = Object();
  bool _current = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _current =
        ModalRoute.isCurrentOf(context) != false && Visibility.of(context);
    _sync(_current && widget.enabled);
  }

  @override
  void didUpdateWidget(ImmersiveMode oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled != oldWidget.enabled) _sync(_current && widget.enabled);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Android also reapplies its window policy when the engine gains a host.
    if (state == AppLifecycleState.resumed && _owner == _token) _apply(true);
  }

  void _sync(bool hidden) {
    if (hidden == (_owner == _token)) return;
    final wasHidden = _owner != null;
    _owner = hidden ? _token : null;
    if (hidden != wasHidden) _apply(hidden);
  }

  void _apply(bool hidden) {
    if (defaultTargetPlatform == TargetPlatform.android) {
      // The shared engine can outlive its Activity and channel.
      const bars = OptionalMethodChannel('app.system_bars');
      unawaited(bars.invokeMethod<void>('setImmersive', hidden));
    } else if (defaultTargetPlatform == TargetPlatform.iOS) {
      unawaited(
        SystemChrome.setEnabledSystemUIMode(
          hidden ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
        ),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sync(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
