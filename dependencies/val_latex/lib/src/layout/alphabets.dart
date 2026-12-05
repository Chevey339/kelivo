/// A math alphabet style (Unicode Mathematical Alphanumeric Symbols).
enum MathVariant {
  /// Upright (`\mathrm`, digits, Greek capitals by default).
  normal,

  /// Italic (default for Latin letters and lower-case Greek).
  italic,

  /// Bold (`\mathbf`).
  bold,

  /// Bold italic (`\boldsymbol` on letters).
  boldItalic,

  /// Script / calligraphic (`\mathcal`, `\mathscr`).
  script,

  /// Bold script.
  boldScript,

  /// Fraktur (`\mathfrak`).
  fraktur,

  /// Bold fraktur.
  boldFraktur,

  /// Double-struck (`\mathbb`).
  doubleStruck,

  /// Sans serif (`\mathsf`).
  sans,

  /// Sans serif bold.
  sansBold,

  /// Sans serif italic (`\mathsfit`).
  sansItalic,

  /// Sans serif bold italic.
  sansBoldItalic,

  /// Monospace (`\mathtt`).
  monospace,

  /// Double-struck italic (unicode-math's `\mathbbit`): only ⅅ ⅆ ⅇ ⅈ ⅉ
  /// exist.
  doubleStruckItalic,
}

const _latinBase = {
  MathVariant.bold: 0x1D400,
  MathVariant.italic: 0x1D434,
  MathVariant.boldItalic: 0x1D468,
  MathVariant.script: 0x1D49C,
  MathVariant.boldScript: 0x1D4D0,
  MathVariant.fraktur: 0x1D504,
  MathVariant.doubleStruck: 0x1D538,
  MathVariant.boldFraktur: 0x1D56C,
  MathVariant.sans: 0x1D5A0,
  MathVariant.sansBold: 0x1D5D4,
  MathVariant.sansItalic: 0x1D608,
  MathVariant.sansBoldItalic: 0x1D63C,
  MathVariant.monospace: 0x1D670,
};

/// Letters that were encoded before the math block (Letterlike Symbols).
const _latinHoles = {
  MathVariant.italic: {'h': 0x210E},
  MathVariant.script: {
    'B': 0x212C, 'E': 0x2130, 'F': 0x2131, 'H': 0x210B, 'I': 0x2110, //
    'L': 0x2112, 'M': 0x2133, 'R': 0x211B, 'e': 0x212F, 'g': 0x210A,
    'o': 0x2134,
  },
  MathVariant.fraktur: {
    'C': 0x212D, 'H': 0x210C, 'I': 0x2111, 'R': 0x211C, 'Z': 0x2128, //
  },
  MathVariant.doubleStruck: {
    'C': 0x2102, 'H': 0x210D, 'N': 0x2115, 'P': 0x2119, 'Q': 0x211A, //
    'R': 0x211D, 'Z': 0x2124,
  },
  MathVariant.doubleStruckItalic: {
    'D': 0x2145, 'd': 0x2146, 'e': 0x2147, 'i': 0x2148, 'j': 0x2149, //
  },
};

const _digitBase = {
  MathVariant.bold: 0x1D7CE,
  MathVariant.boldItalic: 0x1D7CE,
  MathVariant.doubleStruck: 0x1D7D8,
  MathVariant.sans: 0x1D7E2,
  MathVariant.sansItalic: 0x1D7E2,
  MathVariant.sansBold: 0x1D7EC,
  MathVariant.sansBoldItalic: 0x1D7EC,
  MathVariant.monospace: 0x1D7F6,
};

const _greekBase = {
  MathVariant.bold: 0x1D6A8,
  MathVariant.italic: 0x1D6E2,
  MathVariant.boldItalic: 0x1D71C,
  MathVariant.sansBold: 0x1D756,
  MathVariant.sansBoldItalic: 0x1D790,
};

/// Index of a Greek character inside each 58-character math Greek block.
int? _greekIndex(int cp) {
  if (cp >= 0x391 && cp <= 0x3A1) return cp - 0x391;
  if (cp == 0x3F4) return 17; // ϴ
  if (cp >= 0x3A3 && cp <= 0x3A9) return cp - 0x391;
  if (cp == 0x2207) return 25; // ∇
  if (cp >= 0x3B1 && cp <= 0x3C9) return 26 + cp - 0x3B1;
  return switch (cp) {
    0x2202 => 51, // ∂
    0x3F5 => 52, // ϵ
    0x3D1 => 53, // ϑ
    0x3F0 => 54, // ϰ
    0x3D5 => 55, // ϕ
    0x3F1 => 56, // ϱ
    0x3D6 => 57, // ϖ
    _ => null,
  };
}

/// The code point of [cp] in [variant], or [cp] itself when the variant
/// has no form for it.
int styledCodePoint(int cp, MathVariant variant) {
  if (variant == MathVariant.normal) return cp;
  final isUpper = cp >= 0x41 && cp <= 0x5A;
  final isLower = cp >= 0x61 && cp <= 0x7A;
  if (isUpper || isLower) {
    final hole = _latinHoles[variant]?[String.fromCharCode(cp)];
    if (hole != null) return hole;
    final base = _latinBase[variant];
    if (base == null) return cp;
    return base + (isUpper ? cp - 0x41 : 26 + cp - 0x61);
  }
  if (cp >= 0x30 && cp <= 0x39) {
    final base = _digitBase[variant];
    return base == null ? cp : base + cp - 0x30;
  }
  if (cp == 0x131 && variant == MathVariant.italic) return 0x1D6A4; // 𝚤
  if (cp == 0x237 && variant == MathVariant.italic) return 0x1D6A5; // 𝚥
  final g = _greekIndex(cp);
  if (g != null) {
    final base = _greekBase[variant];
    if (base != null) return base + g;
  }
  return cp;
}

/// The variant TeX uses for [cp] when no font command applies: italic
/// Latin letters and lower-case Greek, everything else upright.
MathVariant defaultVariant(int cp) {
  if ((cp >= 0x41 && cp <= 0x5A) || (cp >= 0x61 && cp <= 0x7A)) {
    return MathVariant.italic;
  }
  if (cp == 0x131 || cp == 0x237) return MathVariant.italic;
  final g = _greekIndex(cp);
  if (g != null && g >= 26) return MathVariant.italic;
  return MathVariant.normal;
}

/// The variant a font command selects for [cp]: the classic alphabets
/// (`\mathbf`…) and unicode-math's (`\mathbfup`, `\symbf`…) with its
/// default options (`math-style=TeX`, `bold-style=TeX`,
/// `sans-style=upright`: `\symbf` and `\symsf` are upright).
MathVariant variantFor(String font, int cp) {
  final g = _greekIndex(cp);
  final isGreekCapital = g != null && g < 26;
  final isDigit = cp >= 0x30 && cp <= 0x39;
  return switch (font) {
    'mathrm' || 'mathup' || 'textrm' || 'textup' => MathVariant.normal,
    'symup' || 'symrm' || 'symliteral' => MathVariant.normal,
    'mathit' || 'symit' => MathVariant.italic,
    'mathbf' || 'mathbfup' || 'symbf' || 'symbfup' => MathVariant.bold,
    'mathbfit' || 'symbfit' => MathVariant.boldItalic,
    'boldsymbol' || 'bm' =>
      isDigit || isGreekCapital ? MathVariant.bold : MathVariant.boldItalic,
    'mathcal' || 'mathscr' || 'symcal' || 'symscr' => MathVariant.script,
    'mathbfcal' ||
    'mathbfscr' ||
    'symbfcal' ||
    'symbfscr' => MathVariant.boldScript,
    'mathfrak' || 'symfrak' => MathVariant.fraktur,
    'mathbffrak' || 'symbffrak' => MathVariant.boldFraktur,
    'mathbb' || 'symbb' => MathVariant.doubleStruck,
    // unicode-math maps only D d e i j; other characters keep their style.
    'mathbbit' || 'symbbit' =>
      _latinHoles[MathVariant.doubleStruckItalic]!.containsKey(
            String.fromCharCode(cp),
          )
          ? MathVariant.doubleStruckItalic
          : defaultVariant(cp),
    'mathsf' => g != null ? MathVariant.sansBold : MathVariant.sans,
    // Unicode has sans-serif Greek only in bold: unicode-math leaves Greek
    // as it is.
    'mathsfup' ||
    'symsf' ||
    'symsfup' => g != null ? defaultVariant(cp) : MathVariant.sans,
    'mathsfit' || 'symsfit' => MathVariant.sansItalic,
    'mathbfsf' ||
    'mathbfsfup' ||
    'symbfsf' ||
    'symbfsfup' => MathVariant.sansBold,
    'mathbfsfit' || 'symbfsfit' => MathVariant.sansBoldItalic,
    'mathtt' || 'symtt' => MathVariant.monospace,
    'mathnormal' || 'symnormal' => defaultVariant(cp),
    _ => defaultVariant(cp),
  };
}
