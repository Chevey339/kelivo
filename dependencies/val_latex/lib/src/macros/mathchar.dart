// TeX's numeric math characters: \mathchar, \mathchardef, \delimiter,
// \mathaccent and \radical, read through the Computer Modern font
// layouts plain TeX loads as families 0 to 3 (cmr: OT1, cmmi: OML,
// cmsy: OMS, cmex: OMX), as tabulated in The TeXbook, Appendix F.

import '../ast/values.dart';
import '../diagnostics.dart';
import '../lexer/token.dart';
import '../source/span.dart';
import '../symbols/symbols.dart';
import 'expander.dart';
import 'macro.dart';
import 'tex.dart';

List<String> _letters(String from, String to) => [
  for (var c = from.codeUnitAt(0); c <= to.codeUnitAt(0); c++)
    String.fromCharCode(c),
];

/// cmr (OT1), positions 0–127; empty where there is nothing to show.
final List<String> _cmr = [
  ...'ΓΔΘΛΞΠΣΥΦΨΩ'.split(''),
  'ﬀ', 'ﬁ', 'ﬂ', 'ﬃ', 'ﬄ', 'ı', 'ȷ', //
  '`', '´', 'ˇ', '˘', '¯', '˚', '¸', 'ß', 'æ', 'œ', 'ø', 'Æ', 'Œ', 'Ø',
  '', '!', '”', '#', r'$', '%', '&', '’', '(', ')', '*', '+', ',', '-', '.',
  '/',
  ..._letters('0', '9'),
  ':', ';', '¡', '=', '¿', '?', '@',
  ..._letters('A', 'Z'),
  '[', '“', ']', 'ˆ', '˙', '‘',
  ..._letters('a', 'z'),
  '–', '—', '˝', '˜', '¨',
];

/// cmmi (OML).
final List<String> _cmmi = [
  ...'ΓΔΘΛΞΠΣΥΦΨΩ'.split(''),
  ...'αβγδϵζηθικλμνξπρστυϕχψωεϑϖϱςφ'.split(''),
  '↼', '↽', '⇀', '⇁', '', '', '▹', '◃', //
  ..._letters('0', '9'),
  '.', ',', '<', '/', '>', '⋆', '∂',
  ..._letters('A', 'Z'),
  '♭', '♮', '♯', '⌣', '⌢', 'ℓ',
  ..._letters('a', 'z'),
  'ı', 'ȷ', '℘', '', '⁀',
];

/// cmsy (OMS); the capitals are the calligraphic alphabet.
final List<String> _cmsy = [
  '−', '⋅', '×', '∗', '÷', '⋄', '±', '∓', '⊕', '⊖', '⊗', '⊘', '⊙', '◯', //
  '∘', '∙', '≍', '≡', '⊆', '⊇', '≤', '≥', '⪯', '⪰', '∼', '≈', '⊂', '⊃', '≪',
  '≫', '≺', '≻', '←', '→', '↑', '↓', '↔', '↗', '↘', '≃', '⇐', '⇒', '⇑', '⇓',
  '⇔', '↖', '↙', '∝', '′', '∞', '∈', '∋', '△', '▽', '', '', '∀', '∃', '¬',
  '∅', 'ℜ', 'ℑ', '⊤', '⊥', 'ℵ',
  ..._letters('A', 'Z'),
  '∪', '∩', '⊎', '∧', '∨', '⊢', '⊣', '⌊', '⌋', '⌈', '⌉', '{', '}', '⟨', '⟩',
  '|', '‖', '↕', '⇕', r'\', '≀', '√', '⨿', '∇', '∫', '⊔', '⊓', '⊑', '⊒', '§',
  '†', '‡', '¶', '♣', '♢', '♡', '♠',
];

/// cmex (OMX): the delimiters' small forms and the large operators.
const Map<int, String> _cmex = {
  0x00: '(', 0x01: ')', 0x02: '[', 0x03: ']', 0x04: '⌊', 0x05: '⌋', //
  0x06: '⌈', 0x07: '⌉', 0x08: '{', 0x09: '}', 0x0A: '⟨', 0x0B: '⟩',
  0x0C: '|', 0x0D: '‖', 0x0E: '/', 0x0F: r'\', 0x46: r'\bigsqcup',
  0x47: r'\bigsqcup', 0x48: r'\oint', 0x49: r'\oint', 0x4A: r'\bigodot',
  0x4B: r'\bigodot', 0x4C: r'\bigoplus', 0x4D: r'\bigoplus',
  0x4E: r'\bigotimes', 0x4F: r'\bigotimes', 0x50: r'\sum', 0x51: r'\prod',
  0x52: r'\int', 0x53: r'\bigcup', 0x54: r'\bigcap', 0x55: r'\biguplus',
  0x56: r'\bigwedge', 0x57: r'\bigvee', 0x58: r'\sum', 0x59: r'\prod',
  0x5A: r'\int', 0x5B: r'\bigcup', 0x5C: r'\bigcap', 0x5D: r'\biguplus',
  0x5E: r'\bigwedge', 0x5F: r'\bigvee', 0x60: r'\coprod', 0x61: r'\coprod',
};

/// Math accents by family and position.
const Map<int, String> _accents = {
  0x012: r'\grave', 0x013: r'\acute', 0x014: r'\check', 0x015: r'\breve', //
  0x016: r'\bar', 0x017: r'\mathring', 0x05E: r'\hat', 0x05F: r'\dot',
  0x07D: r'\H', 0x07E: r'\tilde', 0x07F: r'\ddot', 0x17E: r'\vec',
};

/// The character at [position] of family [family], as source text: a
/// character, a command, or null when unknown.
String? _glyph(int family, int position) {
  if (position < 0 || position > 127) return null;
  final String? s = switch (family) {
    0 => _cmr[position],
    1 => _cmmi[position],
    2 => _cmsy[position],
    3 => _cmex[position],
    _ => null,
  };
  return s == null || s.isEmpty ? null : s;
}

const _classCommands = [
  r'\mathord', r'\mathop', r'\mathbin', r'\mathrel', r'\mathopen', //
  r'\mathclose', r'\mathpunct',
];

/// Tokens typesetting math character [code] (`"7141` and the like).
List<Token> mathCharTokens(int code, SourceSpan at) {
  final cls = (code >> 12) & 0x7;
  final family = (code >> 8) & 0xF;
  final position = code & 0xFF;
  final glyph = _glyph(family, position);
  if (glyph == null) return const [];
  Token char(String c) => Token(
    TokenKind.character,
    c,
    at,
    // Special characters (\mathchar"0266 is `{` in cmsy) are just
    // characters here.
    noexpand: const {
      '{',
      '}',
      r'$',
      '&',
      '#',
      '^',
      '_',
      '~',
      '%',
      r'\',
    }.contains(c),
  );
  final open = Token(TokenKind.character, '{', at);
  final close = Token(TokenKind.character, '}', at);
  if (glyph.startsWith(r'\') && glyph.length > 1) {
    return [Token(TokenKind.controlWord, glyph, at)];
  }
  var body = [char(glyph)];
  final ascii = glyph.length == 1 && glyph.codeUnitAt(0) < 0x80;
  final letter = ascii && RegExp('[A-Za-z]').hasMatch(glyph);
  // Family 0 is upright, family 1 italic (also its Greek capitals), the
  // capitals of family 2 calligraphic.
  String? font;
  if (family == 0 && letter) font = r'\mathrm';
  if (family == 1 && position <= 0x0A) font = r'\mathit';
  if (family == 2 && letter) font = r'\mathcal';
  if (font != null) {
    body = [Token(TokenKind.controlWord, font, at), open, ...body, close];
  }
  final natural = glyph.length == 1 ? atomForCharacter(glyph) : AtomType.ord;
  final wanted = cls == 7 ? AtomType.ord : AtomType.values[cls];
  // An alphabet's group is an ordinary atom already.
  if (natural == wanted || (font != null && wanted == AtomType.ord)) {
    return body;
  }
  return [
    Token(TokenKind.controlWord, _classCommands[cls == 7 ? 0 : cls], at),
    open,
    ...body,
    close,
  ];
}

int? _scan(MacroExpander e) => TexScanner(e).scanInt();

/// `\mathchar`, `\delimiter`, `\mathaccent`, `\radical`.
final Map<String, MacroDefinition> mathCharMacros = {
  r'\mathchar': FunctionMacro((e, call) {
    final code = _scan(e);
    if (code == null) return const [];
    final out = mathCharTokens(code, call.span);
    if (out.isEmpty) _unknown(e, call, code);
    return out;
  }),
  // The small variant; a delimiter after \left is one character.
  r'\delimiter': FunctionMacro((e, call) {
    final code = _scan(e);
    if (code == null) return const [];
    final small = (code >> 12) & 0xFFF;
    final glyph = _glyph(small >> 8, small & 0xFF);
    // Family 0, position 0 is TeX's null delimiter; a character that is no
    // delimiter here is taken as one too.
    if (small == 0 || glyph == null || delimiterText(glyph) == null) {
      if (small != 0) _unknown(e, call, code);
      return [Token(TokenKind.character, '.', call.span)];
    }
    return [Token(TokenKind.character, glyph, call.span, noexpand: true)];
  }),
  r'\mathaccent': FunctionMacro((e, call) {
    final code = _scan(e);
    if (code == null) return const [];
    final accent = _accents[code & 0xFFF];
    if (accent == null) {
      _unknown(e, call, code);
      return const [];
    }
    return [Token(TokenKind.controlWord, accent, call.span)];
  }),
  r'\radical': FunctionMacro((e, call) {
    if (_scan(e) == null) return const [];
    return [Token(TokenKind.controlWord, r'\sqrt', call.span)];
  }),
};

void _unknown(MacroExpander e, Token call, int code) => e.report(
  Diagnostic(
    code: 'unsupportedMathChar',
    message:
        '${call.text}"${code.toRadixString(16).toUpperCase()} is not a '
        'character this renderer knows',
    span: call.span,
    severity: Severity.warning,
  ),
);
