import '../options.dart';
import 'background_sync.dart'
    if (dart.library.isolate) 'background_isolate.dart'
    as impl;
import 'engine.dart';
import 'options.dart';

/// Parses and lays out [source] away from the calling isolate: on native
/// platforms in a long-lived worker isolate (the font is parsed there
/// once), on the web synchronously (no isolates there).
///
/// Text runs are measured by the pure-Dart shaper in the worker, so
/// `\text{…}` widths are estimates; math glyphs are exact. Layouts use the
/// bundled Latin Modern Math.
Future<MathLayout> layoutInBackground(
  String source, {
  ParseOptions parseOptions = const ParseOptions(),
  LayoutOptions layoutOptions = const LayoutOptions(),
}) => impl.layoutInBackground(source, parseOptions, layoutOptions);

/// Stops the worker isolate (a new one starts on the next call).
void stopBackgroundLayout() => impl.stopBackgroundLayout();
