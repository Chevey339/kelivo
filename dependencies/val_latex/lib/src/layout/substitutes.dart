part of 'engine.dart';

// Characters no bundled font has that stand for others: fullwidth and CJK
// punctuation, Roman numerals, vulgar fractions, Arabic mathematical
// letters, archaic Greek letters shaped like Latin ones. And the scripts
// whose words must reach the text engine whole.

/// The script of [cp] when it is a letter (or mark) of a script whose
/// words are shaped as a whole — letters join (Arabic, Syriac, N'Ko,
/// Mongolian), reorder or form conjuncts (the Indic scripts, Thai,
/// Tibetan, Myanmar, Khmer) — as a small number; 0 for anything else
/// (Latin, Greek, Cyrillic, CJK, digits, symbols), which math lays out a
/// character at a time.
int _scriptOf(int cp) {
  if (cp < 0x0590) return 0;
  if (cp < 0x0600) return cp >= 0x05B0 ? 1 : 0; // Hebrew (points, letters)
  if (cp < 0x0700) {
    // Arabic letters and marks; not its digits, separators and punctuation
    // (classed as numbers and punctuation in math).
    if (cp == 0x060C || cp == 0x061B || cp == 0x061F) return 0;
    if (cp >= 0x0660 && cp <= 0x066D) return 0;
    if (cp >= 0x06F0 && cp <= 0x06F9) return 0;
    return 2;
  }
  if (cp < 0x0750) return 3; // Syriac
  if (cp < 0x0780) return 2; // Arabic Supplement
  if (cp < 0x07C0) return 4; // Thaana
  if (cp < 0x0800) return 5; // N'Ko
  if (cp < 0x0870) return 6; // Samaritan, Mandaic, Syriac Supplement
  if (cp < 0x0900) return 2; // Arabic Extended
  if (cp < 0x0E00) {
    // Devanagari to Sinhala, a block of 128 each; not their digits.
    final low = cp & 0x7F;
    if (low >= 0x66 && low <= 0x6F && cp < 0x0D80) return 0;
    return 0x10 + ((cp - 0x0900) >> 7);
  }
  if (cp < 0x0E80) return 0x20; // Thai
  if (cp < 0x0F00) return 0x21; // Lao
  if (cp < 0x1000) return 0x22; // Tibetan
  if (cp < 0x10A0) return 0x23; // Myanmar
  if (cp < 0x1780) return 0;
  if (cp < 0x1800) return 0x24; // Khmer
  if (cp < 0x18B0) return 0x25; // Mongolian
  if (cp < 0xA800) return 0;
  if (cp < 0xAB00) return 0x26; // Syloti Nagri … Myanmar Extended-A
  if (cp < 0xFB1D) return 0;
  if (cp < 0xFB50) return 1; // Hebrew presentation forms
  if (cp < 0xFE00) return 2; // Arabic presentation forms A
  if (cp >= 0xFE70 && cp < 0xFEFF) return 2; // Arabic presentation forms B
  return 0;
}

/// CJK brackets and punctuation drawn as their math counterparts.
const Map<int, int> _cjkForms = {
  0x3001: 0x2C, // 、 ideographic comma
  0x3002: 0x2E, // 。 ideographic full stop
  0x3008: 0x27E8, // 〈 ⟨
  0x3009: 0x27E9, // 〉 ⟩
  0x300A: 0x27EA, // 《 ⟪
  0x300B: 0x27EB, // 》 ⟫
  0x300C: 0x231C, // 「 ⌜
  0x300D: 0x231F, // 」 ⌟
  0x3010: 0x3016, // 【 〖 (Latin Modern has the white lenticular brackets)
  0x3011: 0x3017, // 】 〗
  0x3014: 0x2997, // 〔 ⦗
  0x3015: 0x2998, // 〕 ⦘
  0x3018: 0x27EC, // 〘 ⟬
  0x3019: 0x27ED, // 〙 ⟭
  0x301A: 0x27E6, // 〚 ⟦
  0x301B: 0x27E7, // 〛 ⟧
  0xFF5F: 0x2985, // ｟ ⦅
  0xFF60: 0x2986, // ｠ ⦆
  0xFFE2: 0xAC, // ￢ ¬
  0xFFE4: 0xA6, // ￤ ¦
  0xFFE8: 0x2502, // ￨
  0xFFE9: 0x2190, // ￩ ←
  0xFFEA: 0x2191, // ￪ ↑
  0xFFEB: 0x2192, // ￫ →
  0xFFEC: 0x2193, // ￬ ↓
};

/// The character a fullwidth or CJK form stands for in math, or null.
/// Fullwidth letters are left alone (they are text).
int? _wideForm(int cp) {
  if (cp >= 0xFF01 && cp <= 0xFF5E) {
    final a = cp - 0xFEE0;
    final letter = (a >= 0x41 && a <= 0x5A) || (a >= 0x61 && a <= 0x7A);
    if (letter) return null;
    // Typed in math, `-` is a minus and `*` an asterisk operator.
    return switch (a) {
      0x2D => 0x2212,
      0x2A => 0x2217,
      _ => a,
    };
  }
  return _cjkForms[cp];
}

/// The atom class of a fullwidth or CJK character typed in math: that of
/// the character it stands for (`（` opens, `＋` is binary, `＝` a
/// relation); null when it is not one.
AtomType? _wideAtom(int cp) {
  final form = _wideForm(cp);
  if (form == null) return null;
  return switch (form) {
    0x2212 || 0x2217 => AtomType.bin,
    0x27E8 ||
    0x27EA ||
    0x231C ||
    0x3016 ||
    0x2997 ||
    0x27EC ||
    0x27E6 ||
    0x2985 => AtomType.open,
    0x27E9 ||
    0x27EB ||
    0x231F ||
    0x3017 ||
    0x2998 ||
    0x27ED ||
    0x27E7 ||
    0x2986 => AtomType.close,
    0x2190 || 0x2191 || 0x2192 || 0x2193 => AtomType.rel,
    // 、。 are punctuation.
    _ when cp == 0x3001 || cp == 0x3002 => AtomType.punct,
    _ => atomForCharacter(String.fromCharCode(form)),
  };
}

/// The base letters of the Arabic Mathematical Alphabetic Symbols, in
/// the block's order (each form repeats it, 32 code points apart).
const List<int> _arabicMathLetters = [
  0x0627, 0x0628, 0x062C, 0x062F, 0x0647, 0x0648, 0x0632, 0x062D, //
  0x0637, 0x064A, 0x0643, 0x0644, 0x0645, 0x0646, 0x0633, 0x0639,
  0x0641, 0x0635, 0x0642, 0x0631, 0x0634, 0x062A, 0x062B, 0x062E,
  0x0630, 0x0636, 0x0638, 0x063A, 0x066E, 0x06BA, 0x06A1, 0x066F,
];

/// Roman numerals U+2160–U+217F as the letters they decompose to.
const List<String> _romanNumerals = [
  'I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX', 'X', 'XI', 'XII', //
  'L', 'C', 'D', 'M',
];

/// Whether [cp] is a combining mark (placed on the character before
/// it).
bool _isCombiningMark(int cp) =>
    (cp >= 0x0300 && cp <= 0x036F) ||
    (cp >= 0x1AB0 && cp <= 0x1AFF) ||
    (cp >= 0x1DC0 && cp <= 0x1DFF) ||
    (cp >= 0x20D0 && cp <= 0x20F0) ||
    (cp >= 0xFE20 && cp <= 0xFE2F);

/// Marks drawn through the character rather than above or below it.
bool _isOverlay(int cp) =>
    (cp >= 0x0334 && cp <= 0x0338) ||
    cp == 0x20D2 ||
    cp == 0x20D3 ||
    (cp >= 0x20D8 && cp <= 0x20DA) ||
    cp == 0x20E5 ||
    cp == 0x20E6 ||
    cp == 0x20EA ||
    cp == 0x20EB;

extension on _Engine {
  /// [cp] drawn as the character(s) it stands for, or null.
  Box? _substitute(int cp, SymbolNode node, LayoutContext ctx) {
    final wide = _wideForm(cp);
    if (wide != null) return _glyphOf(node, wide, ctx);
    switch (cp) {
      // Ideographic space: an em.
      case 0x3000:
        return Box.kern(ctx.scale);
      // Roman numerals: their letters, upright.
      case >= 0x2160 && <= 0x217F:
        final letters = _romanNumerals[(cp - 0x2160) % 16];
        return _uprightLetters(
          cp >= 0x2170 ? letters.toLowerCase() : letters,
          node,
          ctx,
        );
      // Vulgar fractions the fonts lack.
      case 0x2150:
        return _vulgarFraction('1', '7', node, ctx);
      case 0x2151:
        return _vulgarFraction('1', '9', node, ctx);
      case 0x2152:
        return _vulgarFraction('1', '10', node, ctx);
      case 0x2189:
        return _vulgarFraction('0', '3', node, ctx);
      case 0x215F:
        return _vulgarFraction('1', '', node, ctx);
      // Reversed C (Claudian letter, Roman numeral) and the Greek
      // reversed lunate sigma; turned digits.
      case 0x2183 || 0x03FD:
        return _reflected(0x43, ctx, node);
      case 0x2184 || 0x037B:
        return _reflected(0x63, ctx, node);
      case 0x218A:
        return _turned(0x32, ctx, node, rotate: true);
      case 0x218B:
        return _turned(0x33, ctx, node, rotate: true);
      // Greek letters drawn like Latin ones: lunate sigma, yot.
      case 0x03F2:
        return _glyphOf(node, 0x63, ctx);
      case 0x03F9:
        return _glyphOf(node, 0x43, ctx);
      case 0x03F3:
        return _glyphOf(node, 0x6A, ctx);
      case 0x037F:
        return _glyphOf(node, 0x4A, ctx);
      // ₔ: a small schwa at the subscript letters' height.
      case 0x2094:
        return _subscriptLetter(0x259, node, ctx);
      // Arabic mathematical letters: the letter as text, in the form the
      // text engine can give it (initial, final for tailed, with a
      // kashida for stretched; looped and double-struck as the plain
      // letter).
      case >= 0x1EE00 && <= 0x1EEBB:
        final letter = _arabicMathLetters[cp & 0x1F];
        final text = switch ((cp - 0x1EE00) >> 5) {
          1 => '${String.fromCharCode(letter)}‍',
          2 => '‍${String.fromCharCode(letter)}',
          3 => '${String.fromCharCode(letter)}ـ',
          _ => String.fromCharCode(letter),
        };
        return _shapeText(text, ctx.textFont, ctx, info(node));
    }
    return null;
  }

  /// [letters] in the math font's upright Latin.
  Box? _uprightLetters(String letters, SymbolNode node, LayoutContext ctx) {
    final boxes = <Box>[];
    for (final r in letters.runes) {
      final g = font.glyph(r);
      if (g == 0) return null;
      boxes.add(stretcher.glyphBox(g, ctx.scale, info: info(node)));
    }
    return Box.hbox(boxes).decorate(color: ctx.color);
  }

  /// A vulgar fraction: small [numerator] raised, a fraction slash, small
  /// [denominator] on the baseline, as the fonts draw ½.
  Box? _vulgarFraction(
    String numerator,
    String denominator,
    SymbolNode node,
    LayoutContext ctx,
  ) {
    final small = 0.6 * ctx.scale;
    Box? digits(String s) {
      final boxes = <Box>[];
      for (final r in s.runes) {
        final g = font.glyph(r);
        if (g == 0) return null;
        boxes.add(stretcher.glyphBox(g, small, info: info(node)));
      }
      return Box.hbox(boxes);
    }

    var slash = font.glyph(0x2044);
    if (slash == 0) slash = font.glyph(0x2F);
    final n = digits(numerator), d = digits(denominator);
    if (n == null || d == null || slash == 0) return null;
    final tuck = -0.08 * ctx.scale;
    return Box.hbox([
      n.raise(0.33 * ctx.scale),
      Box.kern(tuck),
      stretcher.glyphBox(slash, ctx.scale, info: info(node)),
      Box.kern(tuck),
      d,
    ]).decorate(color: ctx.color);
  }

  /// [cp] (from STIX Two Math) at the size and height of the font's
  /// subscript letters (ₐ).
  Box? _subscriptLetter(int cp, SymbolNode node, LayoutContext ctx) {
    final stix = MathFont.stixTwo;
    final g = stix.glyph(cp);
    if (g == 0) return null;
    final model = font.glyph(0x2090);
    final m = stix.metrics(g);
    const size = 0.65;
    final box = Stretcher(stix).glyphBox(g, size * ctx.scale, info: info(node));
    // Its top where the model's is (or a little below the x-height).
    final top = model == 0 ? 0.75 * font.xHeight : font.metrics(model).height;
    return box
        .raise((top - size * m.height) * ctx.scale)
        .decorate(color: ctx.color);
  }

  /// A character with combining marks: each mark above (at the accent
  /// point), below or through it, or round it (U+20DD–U+20E4).
  Box _marked(SymbolNode node, List<int> runes, LayoutContext ctx) {
    var box = _symbol(
      SymbolNode(node.span, String.fromCharCode(runes.first), node.atom),
      ctx,
    );
    final s = ctx.scale;
    for (final mark in runes.skip(1)) {
      if (mark >= 0x20DD && mark <= 0x20E4 && mark != 0x20E1) {
        box = _enclosed(box, mark, node, ctx);
        continue;
      }
      var f = font, g = font.glyph(mark);
      if (g == 0 && !identical(font, MathFont.stixTwo)) {
        f = MathFont.stixTwo;
        g = f.glyph(mark);
      }
      if (g == 0) continue;
      final m = f.metrics(g);
      final markBox = Stretcher(
        f,
      ).glyphBox(g, s, info: info(node)).decorate(color: ctx.color);
      final double dx, dy;
      if (_isOverlay(mark)) {
        dx = box.width / 2 - (m.left + m.right) / 2 * s;
        dy = 0;
      } else {
        dx = box.width / 2 + box.skew - m.topAccentAttachment * s;
        final below = m.height <= 0.05;
        dy = below ? 0 : -math.max(0.0, box.height - f.xHeight * s);
      }
      box = Box(
        box.width,
        math.max(box.height, markBox.height - dy),
        math.max(box.depth, markBox.depth + dy),
        [...box.items, ...markBox.itemsAt(dx, dy)],
        italic: box.italic,
        skew: box.skew,
      );
    }
    return box;
  }

  /// [box] inside an enclosing mark's shape: a circle (U+20DD), square,
  /// diamond, circle with a backslash (the prohibition sign), screen,
  /// keycap, or triangle.
  Box _enclosed(Box box, int mark, SymbolNode node, LayoutContext ctx) {
    final s = ctx.scale;
    final t = ctx.c('fractionRuleThickness');
    final pad = 0.12 * s;
    final w = box.width, h = box.height, d = box.depth;
    final cx = w / 2 + pad, cy = (d - h) / 2;
    final half = math.max(w / 2, (h + d) / 2) + pad;
    final List<PathCommand> path;
    double hw = half, hh = half;
    switch (mark) {
      case 0x20DD || 0x20E0:
        hw = hh = half * 1.1;
        path = [
          ..._circle(cx, cy, hw),
          if (mark == 0x20E0) ...[
            MoveTo(cx - hw * 0.7071, cy - hw * 0.7071),
            LineTo(cx + hw * 0.7071, cy + hw * 0.7071),
          ],
        ];
      case 0x20DF:
        hw = hh = half * 1.4;
        path = [
          MoveTo(cx, cy - hh),
          LineTo(cx + hw, cy),
          LineTo(cx, cy + hh),
          LineTo(cx - hw, cy),
          const ClosePath(),
        ];
      case 0x20E4:
        hw = half * 1.5;
        hh = half * 1.3;
        path = [
          MoveTo(cx, cy - hh),
          LineTo(cx + hw, cy + hh * 0.75),
          LineTo(cx - hw, cy + hh * 0.75),
          const ClosePath(),
        ];
      default:
        // Square; the screen and keycap with rounded corners, the keycap
        // with a deeper lower edge.
        final r = mark == 0x20DE ? 0.0 : 0.25 * half;
        final x0 = cx - half, x1 = cx + half, y0 = cy - half, y1 = cy + half;
        path = [
          MoveTo(x0 + r, y0),
          LineTo(x1 - r, y0),
          if (r > 0) _quarter(x1 - r, y0, x1, y0 + r, horizontalFirst: true),
          LineTo(x1, y1 - r),
          if (r > 0) _quarter(x1, y1 - r, x1 - r, y1, horizontalFirst: false),
          LineTo(x0 + r, y1),
          if (r > 0) _quarter(x0 + r, y1, x0, y1 - r, horizontalFirst: true),
          LineTo(x0, y0 + r),
          if (r > 0) _quarter(x0, y0 + r, x0 + r, y0, horizontalFirst: false),
          const ClosePath(),
          if (mark == 0x20E3) ...[
            MoveTo(x0 + r, y1 - 0.15 * half),
            LineTo(x1 - r, y1 - 0.15 * half),
          ],
        ];
    }
    final width = 2 * (pad + math.max(w / 2, hw - pad) + t);
    final dx = width / 2 - cx;
    return Box(width, math.max(h, -(cy - hh) + t), math.max(d, cy + hh + t), [
      ...box.itemsAt((width - w) / 2, 0),
      PathItem(
        path,
        stroke: t,
        color: ctx.color,
        info: info(node),
      ).translate(dx, 0),
    ]);
  }
}
