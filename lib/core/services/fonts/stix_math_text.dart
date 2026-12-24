import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:val_latex_flutter/val_latex_flutter.dart' as latex;

/// Flutter shapes LaTeX text separately from the renderer's math glyphs.
/// Register the family once, before the first STIX layout caches its metrics.
abstract final class StixMathText {
  static Future<void>? _loading;
  static String? _family;
  static String get family => _family ?? latex.MathTextFonts.latinModern.roman;

  static Future<void> ensureLoaded() {
    if (_family != null) return Future.value();
    return _loading ??= _load();
  }

  static Future<void> _load() async {
    const name = 'KelivoStixMathText';
    try {
      // STIX Two Math only has an upright face. Keep the existing real faces
      // for bold and italic instead of synthesizing them from the regular one.
      final loader = FontLoader(name);
      final bytes = latex.MathFont.stixTwo.font.bytes;
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
      for (final style in ['bold', 'italic', 'bolditalic']) {
        final face = await rootBundle.load(
          'packages/val_latex_flutter/fonts/latin-modern/lmroman10-$style.otf',
        );
        loader.addFont(Future.value(face));
      }
      await loader.load();
      _family = name;
    } catch (error) {
      _family = latex.MathTextFonts.latinModern.roman;
      debugPrint('Could not load STIX math text: $error');
    } finally {
      _loading = null;
    }
  }
}
