import '../font/math_font.dart';
import '../options.dart';
import '../parser/parser.dart';
import 'engine.dart';
import 'options.dart';

/// Without isolates (the web): lays out right away.
Future<MathLayout> layoutInBackground(
  String source,
  ParseOptions parseOptions,
  LayoutOptions layoutOptions,
) async => layoutFormula(
  LatexParser(source, options: parseOptions).parse(),
  options: layoutOptions,
  font: MathFont.latinModern,
);

/// Nothing to stop.
void stopBackgroundLayout() {}
