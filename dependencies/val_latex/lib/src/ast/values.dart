/// TeX's math atom classes (TeXbook ch. 17), which decide spacing.
enum AtomType {
  /// Ordinary: letters, digits, most symbols.
  ord,

  /// Large operator: `\sum`, `\int`, `\lim`.
  op,

  /// Binary operation: `+`, `\times`.
  bin,

  /// Relation: `=`, `<`, `\to`.
  rel,

  /// Opening delimiter: `(`, `\langle`.
  open,

  /// Closing delimiter: `)`, `\rangle`.
  close,

  /// Punctuation: `,`, `;`.
  punct,

  /// Inner: fractions and `\left…\right` groups.
  inner,
}

/// The four TeX math styles.
enum MathStyle {
  /// `\displaystyle`.
  display,

  /// `\textstyle`.
  text,

  /// `\scriptstyle`.
  script,

  /// `\scriptscriptstyle`.
  scriptScript,
}

/// A unit of length.
enum LengthUnit {
  /// TeX point, 1/72.27 in.
  pt,

  /// Millimetre.
  mm,

  /// Centimetre.
  cm,

  /// Inch.
  inch,

  /// Big (PostScript) point, 1/72 in.
  bp,

  /// Pica, 12 pt.
  pc,

  /// Didot point.
  dd,

  /// Cicero, 12 dd.
  cc,

  /// New Didot point.
  nd,

  /// New cicero, 12 nd.
  nc,

  /// Scaled point, 1/65536 pt.
  sp,

  /// Pixel (KaTeX extension); same size as [bp].
  px,

  /// Width of an `M` in the current font: the font size.
  em,

  /// x-height of the current font.
  ex,

  /// Math unit, 1/18 em of the math font (only in math mode).
  mu;

  /// The TeX spelling.
  String get texName => this == inch ? 'in' : name;

  /// Parses a TeX unit name.
  static LengthUnit? parse(String name) {
    for (final u in values) {
      if (u.texName == name) return u;
    }
    return null;
  }

  /// Whether the unit is absolute (convertible to points without a font).
  bool get isAbsolute => this != em && this != ex && this != mu;

  /// Points per unit for absolute units.
  double get points => switch (this) {
    pt => 1,
    mm => 7227 / 2540,
    cm => 7227 / 254,
    inch => 72.27,
    bp => 803 / 800,
    pc => 12,
    dd => 1238 / 1157,
    cc => 14856 / 1157,
    nd => 685 / 642,
    nc => 1370 / 107,
    sp => 1 / 65536,
    px => 803 / 800,
    em || ex || mu => double.nan,
  };
}

/// A length such as `-1.5em`.
final class Dimension {
  /// Creates a length.
  const Dimension(this.value, this.unit);

  /// Zero points.
  static const zero = Dimension(0, LengthUnit.pt);

  /// The number.
  final double value;

  /// The unit.
  final LengthUnit unit;

  /// This length with the value negated.
  Dimension operator -() => Dimension(-value, unit);

  @override
  bool operator ==(Object other) =>
      other is Dimension && other.value == value && other.unit == unit;

  @override
  int get hashCode => Object.hash(value, unit);

  /// As TeX reads it: plain decimal digits, never an exponent (`1e+20`)
  /// or a wrapped-around integer, whatever the value's size.
  @override
  String toString() {
    final String v;
    if (!value.isFinite) {
      // No such length in TeX: its largest, \maxdimen.
      return '${value.isNegative ? '-' : ''}16383.99999pt';
    } else if (value == value.roundToDouble()) {
      v = BigInt.from(value).toString();
    } else if (value.abs() < 1e-4) {
      // Below TeX's precision (1sp is 1.5e-5pt): five decimals at most.
      v = _trimZeros(value.toStringAsFixed(5));
    } else {
      v = value.toString();
    }
    return '$v${unit.texName}';
  }

  static String _trimZeros(String s) {
    if (!s.contains('.')) return s;
    s = s.replaceFirst(RegExp(r'0+$'), '');
    s = s.endsWith('.') ? s.substring(0, s.length - 1) : s;
    return s == '-0' ? '0' : s;
  }
}

/// A colour, 8 bits per channel with alpha.
final class LatexColor {
  /// Creates a colour from a 32-bit `0xAARRGGBB` value.
  const LatexColor(this.argb);

  /// Creates a colour from components.
  const LatexColor.fromARGB(int a, int r, int g, int b)
    : argb = (a << 24) | (r << 16) | (g << 8) | b;

  /// The colour as `0xAARRGGBB`.
  final int argb;

  /// Alpha, 0–255.
  int get alpha => (argb >> 24) & 0xFF;

  /// Red, 0–255.
  int get red => (argb >> 16) & 0xFF;

  /// Green, 0–255.
  int get green => (argb >> 8) & 0xFF;

  /// Blue, 0–255.
  int get blue => argb & 0xFF;

  @override
  bool operator ==(Object other) => other is LatexColor && other.argb == argb;

  @override
  int get hashCode => argb.hashCode;

  @override
  String toString() {
    final hex = (argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
    return alpha == 0xFF
        ? '#$hex'
        : '#$hex${alpha.toRadixString(16).padLeft(2, '0')}';
  }
}
