import 'dart:math' as math;

import '../ast/values.dart';

/// Named colours: the CSS Color Module Level 4 names, a superset of
/// xcolor's base names.
const Map<String, int> namedColors = {
  'aliceblue': 0xF0F8FF,
  'antiquewhite': 0xFAEBD7,
  'aqua': 0x00FFFF,
  'aquamarine': 0x7FFFD4,
  'azure': 0xF0FFFF,
  'beige': 0xF5F5DC,
  'bisque': 0xFFE4C4,
  'black': 0x000000,
  'blanchedalmond': 0xFFEBCD,
  'blue': 0x0000FF,
  'blueviolet': 0x8A2BE2,
  'brown': 0xA52A2A,
  'burlywood': 0xDEB887,
  'cadetblue': 0x5F9EA0,
  'chartreuse': 0x7FFF00,
  'chocolate': 0xD2691E,
  'coral': 0xFF7F50,
  'cornflowerblue': 0x6495ED,
  'cornsilk': 0xFFF8DC,
  'crimson': 0xDC143C,
  'cyan': 0x00FFFF,
  'darkblue': 0x00008B,
  'darkcyan': 0x008B8B,
  'darkgoldenrod': 0xB8860B,
  'darkgray': 0xA9A9A9,
  'darkgreen': 0x006400,
  'darkgrey': 0xA9A9A9,
  'darkkhaki': 0xBDB76B,
  'darkmagenta': 0x8B008B,
  'darkolivegreen': 0x556B2F,
  'darkorange': 0xFF8C00,
  'darkorchid': 0x9932CC,
  'darkred': 0x8B0000,
  'darksalmon': 0xE9967A,
  'darkseagreen': 0x8FBC8F,
  'darkslateblue': 0x483D8B,
  'darkslategray': 0x2F4F4F,
  'darkslategrey': 0x2F4F4F,
  'darkturquoise': 0x00CED1,
  'darkviolet': 0x9400D3,
  'deeppink': 0xFF1493,
  'deepskyblue': 0x00BFFF,
  'dimgray': 0x696969,
  'dimgrey': 0x696969,
  'dodgerblue': 0x1E90FF,
  'firebrick': 0xB22222,
  'floralwhite': 0xFFFAF0,
  'forestgreen': 0x228B22,
  'fuchsia': 0xFF00FF,
  'gainsboro': 0xDCDCDC,
  'ghostwhite': 0xF8F8FF,
  'gold': 0xFFD700,
  'goldenrod': 0xDAA520,
  'gray': 0x808080,
  'green': 0x008000,
  'greenyellow': 0xADFF2F,
  'grey': 0x808080,
  'honeydew': 0xF0FFF0,
  'hotpink': 0xFF69B4,
  'indianred': 0xCD5C5C,
  'indigo': 0x4B0082,
  'ivory': 0xFFFFF0,
  'khaki': 0xF0E68C,
  'lavender': 0xE6E6FA,
  'lavenderblush': 0xFFF0F5,
  'lawngreen': 0x7CFC00,
  'lemonchiffon': 0xFFFACD,
  'lightblue': 0xADD8E6,
  'lightcoral': 0xF08080,
  'lightcyan': 0xE0FFFF,
  'lightgoldenrodyellow': 0xFAFAD2,
  'lightgray': 0xD3D3D3,
  'lightgreen': 0x90EE90,
  'lightgrey': 0xD3D3D3,
  'lightpink': 0xFFB6C1,
  'lightsalmon': 0xFFA07A,
  'lightseagreen': 0x20B2AA,
  'lightskyblue': 0x87CEFA,
  'lightslategray': 0x778899,
  'lightslategrey': 0x778899,
  'lightsteelblue': 0xB0C4DE,
  'lightyellow': 0xFFFFE0,
  'lime': 0x00FF00,
  'limegreen': 0x32CD32,
  'linen': 0xFAF0E6,
  'magenta': 0xFF00FF,
  'maroon': 0x800000,
  'mediumaquamarine': 0x66CDAA,
  'mediumblue': 0x0000CD,
  'mediumorchid': 0xBA55D3,
  'mediumpurple': 0x9370DB,
  'mediumseagreen': 0x3CB371,
  'mediumslateblue': 0x7B68EE,
  'mediumspringgreen': 0x00FA9A,
  'mediumturquoise': 0x48D1CC,
  'mediumvioletred': 0xC71585,
  'midnightblue': 0x191970,
  'mintcream': 0xF5FFFA,
  'mistyrose': 0xFFE4E1,
  'moccasin': 0xFFE4B5,
  'navajowhite': 0xFFDEAD,
  'navy': 0x000080,
  'oldlace': 0xFDF5E6,
  'olive': 0x808000,
  'olivedrab': 0x6B8E23,
  'orange': 0xFFA500,
  'orangered': 0xFF4500,
  'orchid': 0xDA70D6,
  'palegoldenrod': 0xEEE8AA,
  'palegreen': 0x98FB98,
  'paleturquoise': 0xAFEEEE,
  'palevioletred': 0xDB7093,
  'papayawhip': 0xFFEFD5,
  'peachpuff': 0xFFDAB9,
  'peru': 0xCD853F,
  'pink': 0xFFC0CB,
  'plum': 0xDDA0DD,
  'powderblue': 0xB0E0E6,
  'purple': 0x800080,
  'rebeccapurple': 0x663399,
  'red': 0xFF0000,
  'rosybrown': 0xBC8F8F,
  'royalblue': 0x4169E1,
  'saddlebrown': 0x8B4513,
  'salmon': 0xFA8072,
  'sandybrown': 0xF4A460,
  'seagreen': 0x2E8B57,
  'seashell': 0xFFF5EE,
  'sienna': 0xA0522D,
  'silver': 0xC0C0C0,
  'skyblue': 0x87CEEB,
  'slateblue': 0x6A5ACD,
  'slategray': 0x708090,
  'slategrey': 0x708090,
  'snow': 0xFFFAFA,
  'springgreen': 0x00FF7F,
  'steelblue': 0x4682B4,
  'tan': 0xD2B48C,
  'teal': 0x008080,
  'thistle': 0xD8BFD8,
  'tomato': 0xFF6347,
  'turquoise': 0x40E0D0,
  'violet': 0xEE82EE,
  'wheat': 0xF5DEB3,
  'white': 0xFFFFFF,
  'whitesmoke': 0xF5F5F5,
  'yellow': 0xFFFF00,
  'yellowgreen': 0x9ACD32,
};

/// xcolor's `dvipsnames`: the 68 colours of the dvips driver, which
/// graphics' `drivers.dtx` defines in cmyk, converted to rgb as xcolor
/// converts (`1 − min(1, c + k)`). Their names are case-sensitive, as in
/// LaTeX, and win over the CSS colour spelt with the same letters:
/// `Green` is dvips' #00FF00, `green` CSS's #008000 (as in MathJax, whose
/// capitalised names are the dvips colours).
const Map<String, int> dvipsColors = {
  'GreenYellow': 0xD9FF4F, // cmyk 0.15,0,0.69,0
  'Yellow': 0xFFFF00, // cmyk 0,0,1,0
  'Goldenrod': 0xFFE629, // cmyk 0,0.10,0.84,0
  'Dandelion': 0xFFB529, // cmyk 0,0.29,0.84,0
  'Apricot': 0xFFAD7A, // cmyk 0,0.32,0.52,0
  'Peach': 0xFF804D, // cmyk 0,0.50,0.70,0
  'Melon': 0xFF8A80, // cmyk 0,0.46,0.50,0
  'YellowOrange': 0xFF9400, // cmyk 0,0.42,1,0
  'Orange': 0xFF6321, // cmyk 0,0.61,0.87,0
  'BurntOrange': 0xFF7D00, // cmyk 0,0.51,1,0
  'Bittersweet': 0xC20300, // cmyk 0,0.75,1,0.24
  'RedOrange': 0xFF3B21, // cmyk 0,0.77,0.87,0
  'Mahogany': 0xA60000, // cmyk 0,0.85,0.87,0.35
  'Maroon': 0xAD0000, // cmyk 0,0.87,0.68,0.32
  'BrickRed': 0xB80000, // cmyk 0,0.89,0.94,0.28
  'Red': 0xFF0000, // cmyk 0,1,1,0
  'OrangeRed': 0xFF0080, // cmyk 0,1,0.50,0
  'RubineRed': 0xFF00DE, // cmyk 0,1,0.13,0
  'WildStrawberry': 0xFF0A9C, // cmyk 0,0.96,0.39,0
  'Salmon': 0xFF789E, // cmyk 0,0.53,0.38,0
  'CarnationPink': 0xFF5EFF, // cmyk 0,0.63,0,0
  'Magenta': 0xFF00FF, // cmyk 0,1,0,0
  'VioletRed': 0xFF30FF, // cmyk 0,0.81,0,0
  'Rhodamine': 0xFF2EFF, // cmyk 0,0.82,0,0
  'Mulberry': 0xA314FA, // cmyk 0.34,0.90,0,0.02
  'RedViolet': 0x9600A8, // cmyk 0.07,0.90,0,0.34
  'Fuchsia': 0x7303EB, // cmyk 0.47,0.91,0,0.08
  'Lavender': 0xFF85FF, // cmyk 0,0.48,0,0
  'Thistle': 0xE069FF, // cmyk 0.12,0.59,0,0
  'Orchid': 0xAD5CFF, // cmyk 0.32,0.64,0,0
  'DarkOrchid': 0x9933CC, // cmyk 0.40,0.80,0.20,0
  'Purple': 0x8C24FF, // cmyk 0.45,0.86,0,0
  'Plum': 0x8000FF, // cmyk 0.50,1,0,0
  'Violet': 0x361FFF, // cmyk 0.79,0.88,0,0
  'RoyalPurple': 0x4019FF, // cmyk 0.75,0.90,0,0
  'BlueViolet': 0x190DF5, // cmyk 0.86,0.91,0,0.04
  'Periwinkle': 0x6E73FF, // cmyk 0.57,0.55,0,0
  'CadetBlue': 0x616EC4, // cmyk 0.62,0.57,0.23,0
  'CornflowerBlue': 0x59DEFF, // cmyk 0.65,0.13,0,0
  'MidnightBlue': 0x007091, // cmyk 0.98,0.13,0,0.43
  'NavyBlue': 0x0F75FF, // cmyk 0.94,0.54,0,0
  'RoyalBlue': 0x0080FF, // cmyk 1,0.50,0,0
  'Blue': 0x0000FF, // cmyk 1,1,0,0
  'Cerulean': 0x0FE3FF, // cmyk 0.94,0.11,0,0
  'Cyan': 0x00FFFF, // cmyk 1,0,0,0
  'ProcessBlue': 0x0AFFFF, // cmyk 0.96,0,0,0
  'SkyBlue': 0x61FFE0, // cmyk 0.62,0,0.12,0
  'Turquoise': 0x26FFCC, // cmyk 0.85,0,0.20,0
  'TealBlue': 0x1FFAA3, // cmyk 0.86,0,0.34,0.02
  'Aquamarine': 0x2EFFB2, // cmyk 0.82,0,0.30,0
  'BlueGreen': 0x26FFAB, // cmyk 0.85,0,0.33,0
  'Emerald': 0x00FF80, // cmyk 1,0,0.50,0
  'JungleGreen': 0x03FF7A, // cmyk 0.99,0,0.52,0
  'SeaGreen': 0x4FFF80, // cmyk 0.69,0,0.50,0
  'Green': 0x00FF00, // cmyk 1,0,1,0
  'ForestGreen': 0x00E000, // cmyk 0.91,0,0.88,0.12
  'PineGreen': 0x00BF29, // cmyk 0.92,0,0.59,0.25
  'LimeGreen': 0x80FF00, // cmyk 0.50,0,1,0
  'YellowGreen': 0x8FFF42, // cmyk 0.44,0,0.74,0
  'SpringGreen': 0xBDFF3D, // cmyk 0.26,0,0.76,0
  'OliveGreen': 0x009900, // cmyk 0.64,0,0.95,0.40
  'RawSienna': 0x8C0000, // cmyk 0,0.72,1,0.45
  'Sepia': 0x4D0000, // cmyk 0,0.83,1,0.70
  'Brown': 0x660000, // cmyk 0,0.81,1,0.60
  'Tan': 0xDB9470, // cmyk 0.14,0.42,0.56,0
  'Gray': 0x808080, // cmyk 0,0,0,0.50
  'Black': 0x000000, // cmyk 0,0,0,1
  'White': 0xFFFFFF, // cmyk 0,0,0,0
};

/// Parses a colour written as a name, `#rgb`, `#rrggbb`, `#rrggbbaa`, bare
/// `rrggbb` hex (KaTeX accepts this) or an xcolor expression: a mix
/// (`red!30` is 30 % red and 70 % white, `red!30!blue` 30 % red and 70 %
/// blue, and so on along the chain) or a complement (`-red`). [defined]
/// gives the colours a formula defined (`\definecolor`), which win over
/// the built-in names. Returns null if [text] is not a colour.
LatexColor? parseColor(
  String text, {
  LatexColor? Function(String name)? defined,
}) {
  final t = text.trim();
  if (t.contains('!') || t.startsWith('-')) {
    return _colorExpression(t, defined);
  }
  return _plainColor(t, defined);
}

/// xcolor's `-c1!p1!c2!p2!…`.
LatexColor? _colorExpression(
  String t,
  LatexColor? Function(String name)? defined,
) {
  var complement = false;
  var s = t;
  while (s.startsWith('-')) {
    complement = !complement;
    s = s.substring(1).trim();
  }
  final parts = s.split('!').map((p) => p.trim()).toList();
  var color = _plainColor(parts.first, defined);
  if (color == null) return null;
  for (var i = 1; i < parts.length; i += 2) {
    final p = double.tryParse(parts[i]);
    if (p == null || p < 0 || p > 100) return null;
    final other = i + 1 < parts.length
        ? _plainColor(parts[i + 1], defined)
        : const LatexColor(0xFFFFFFFF);
    if (other == null) return null;
    final f = p / 100;
    int mix(int a, int b) => (a * f + b * (1 - f)).round();
    color = LatexColor.fromARGB(
      mix(color!.alpha, other.alpha),
      mix(color.red, other.red),
      mix(color.green, other.green),
      mix(color.blue, other.blue),
    );
  }
  if (complement) {
    final c = color!;
    color = LatexColor.fromARGB(
      c.alpha,
      255 - c.red,
      255 - c.green,
      255 - c.blue,
    );
  }
  return color;
}

LatexColor? _plainColor(String t, LatexColor? Function(String name)? defined) {
  final own = defined?.call(t);
  if (own != null) return own;
  final dvips = dvipsColors[t];
  if (dvips != null) return LatexColor(0xFF000000 | dvips);
  final named = namedColors[t.toLowerCase()];
  if (named != null) return LatexColor(0xFF000000 | named);
  final hex = t.startsWith('#') ? t.substring(1) : t;
  if (!RegExp(r'^[0-9a-fA-F]+$').hasMatch(hex)) return null;
  switch (hex.length) {
    case 3:
      final r = int.parse(hex[0] * 2, radix: 16);
      final g = int.parse(hex[1] * 2, radix: 16);
      final b = int.parse(hex[2] * 2, radix: 16);
      return LatexColor.fromARGB(0xFF, r, g, b);
    case 6:
      return LatexColor(0xFF000000 | int.parse(hex, radix: 16));
    case 8:
      final v = int.parse(hex, radix: 16);
      return LatexColor(((v & 0xFF) << 24) | (v >> 8));
  }
  return null;
}

/// Parses an xcolor model specification: `\color[rgb]{0.1,0.2,0.3}`.
/// Supported models: `rgb` (0–1), `RGB` (0–255), `HTML` (hex), `gray`
/// (0–1), `cmyk` (0–1, converted as xcolor converts), `named` (a colour
/// name, [defined] giving a formula's own). Of a list of models
/// (`rgb/cmyk` with `1,0,0/0,1,1,0`) the first is used. Returns null if
/// the value is invalid.
LatexColor? parseModelColor(
  String model,
  String value, {
  LatexColor? Function(String name)? defined,
}) {
  if (model.contains('/')) {
    model = model.substring(0, model.indexOf('/')).trim();
    if (value.contains('/')) value = value.substring(0, value.indexOf('/'));
  }
  if (model == 'named') return parseColor(value, defined: defined);
  final parts = value.split(',').map((s) => s.trim()).toList();
  double? unit(String s) {
    final v = double.tryParse(s);
    return v == null || v < 0 || v > 1 ? null : v;
  }

  int byte(double v) => (v * 255).round();
  switch (model) {
    case 'rgb':
      if (parts.length != 3) return null;
      final c = parts.map(unit).toList();
      if (c.contains(null)) return null;
      return LatexColor.fromARGB(0xFF, byte(c[0]!), byte(c[1]!), byte(c[2]!));
    case 'RGB':
      if (parts.length != 3) return null;
      final c = parts.map(int.tryParse).toList();
      if (c.any((v) => v == null || v < 0 || v > 255)) return null;
      return LatexColor.fromARGB(0xFF, c[0]!, c[1]!, c[2]!);
    case 'HTML':
      if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(value.trim())) return null;
      return LatexColor(0xFF000000 | int.parse(value.trim(), radix: 16));
    case 'gray':
      if (parts.length != 1) return null;
      final g = unit(parts[0]);
      if (g == null) return null;
      return LatexColor.fromARGB(0xFF, byte(g), byte(g), byte(g));
    case 'cmyk':
      if (parts.length != 4) return null;
      final c = parts.map(unit).toList();
      if (c.contains(null)) return null;
      // xcolor: cmyk → cmy is min(1, c + k), then rgb = 1 − cmy.
      final k = c[3]!;
      int channel(double v) => byte(1 - math.min(1, v + k));
      return LatexColor.fromARGB(
        0xFF,
        channel(c[0]!),
        channel(c[1]!),
        channel(c[2]!),
      );
  }
  return null;
}
