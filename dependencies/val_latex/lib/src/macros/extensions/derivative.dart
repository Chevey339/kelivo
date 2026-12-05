part of 'extensions.dart';

// The derivative package (v1.4, 2024/02/08), transcribed from
// derivative.sty: the derivatives \odv \pdv \mdv \fdv \adv \jdv
// (`s o m t/ t! m e{_^}`), the differentials \odif \pdif \mdif \fdif
// \adif (`s o m`) and \slashfrac, with the package's defaults (upright
// d and D) and the keys of its optional argument that change what is
// drawn (style-, scale-, delims-, sep-, switch-, sort- keys, fun, frac,
// var, order, mixed-order and implicit orders). \derivset and the
// commands that define new variants are not provided.
//
// physics defines \pdv and \fdv too, with other arguments. Without the
// physics extension, \pdv and \fdv read their arguments as derivative
// does, except where only physics' syntax fits: one argument
// (`\pdv{x}`, ∂/∂x) or, for \pdv, three (`\pdv{f}{x}{y}`, ∂²f/∂x∂y).
// The two agree on `\pdv{f}{x}` and `\pdv[n]{f}{x}` (an implicit order).
// With the physics extension on, physics' commands apply, as when the
// package is loaded.

/// A derivative's settings: the package's defaults, a variant's and the
/// keys given.
final class _DvSettings {
  _DvSettings(this.infNum, this.infDen);

  String infNum, infDen;
  String frac = r'\frac', fracSlash = r'\slashfrac';
  String styleVar = 'single', styleVarSlash = 'single';
  String styleVarCompact = 'multiple', styleVarSlashCompact = 'single';
  final scale = <String, String>{};
  final delims = <String, (String, String)>{
    'eval': ('.', r'\rvert'),
    'eval_slash': ('.', r'\rvert'),
    'eval_compact': ('.', r'\rvert'),
    'fun': ('(', ')'),
    'var': ('(', ')'),
    'var_compact': ('(', ')'),
    'frac': ('(', ')'),
    'frac_slash': ('(', ')'),
  };
  final sep = <String, String>{
    'var_inf': r'\mathop{}\!',
    'ord_inf': r'\mathop{}\!',
    'ord_ord': ',',
    'var_var': ',',
  };
  bool switchStar = false, switchSlash = false, switchCompact = false;
  bool switchSort = true;
  List<String> sortMethod = const ['sign', 'symbol', 'abs'];
  String sortNumerical = 'auto';
  final reverse = <String>{};
  bool fun = false, fracDelims = false;
  List<String> vars = const ['none'];
  List<String> order = const ['1'];
  String mixedOrder = '1';
}

/// A differential's settings.
final class _DifSettings {
  _DifSettings(this.inf);

  String inf;
  String styleVar = 'multiple', styleVarStar = 'single';
  final scale = <String, String>{};
  final delims = <String, (String, String)>{
    'var': ('(', ')'),
    'var_star': ('(', ')'),
  };
  final sep = <String, String>{
    'begin': r'\mathop{}\!',
    'var_inf': r'\mathop{}\!',
    'var_var': ',',
    'ord_ord': ',',
  };
  bool switchStar = false;
  List<String> vars = const ['none'];
  List<String> order = const ['1'];
}

/// Items of a comma-separated list, trimmed, empty ones dropped, commas
/// inside braces kept.
List<String> _clist(String s) {
  final items = <String>[];
  var depth = 0, start = 0;
  for (var i = 0; i <= s.length; i++) {
    final c = i < s.length ? s[i] : ',';
    if (c == '{') depth++;
    if (c == '}') depth--;
    if (c == ',' && depth <= 0) {
      var item = s.substring(start, i).trim();
      item = _unbrace(item);
      if (item.isNotEmpty) items.add(item);
      start = i + 1;
    }
  }
  return items;
}

/// [s] without one pair of braces around all of it.
String _unbrace(String s) {
  if (s.length < 2 || !s.startsWith('{') || !s.endsWith('}')) return s;
  var depth = 0;
  for (var i = 0; i < s.length; i++) {
    if (s[i] == '{') depth++;
    if (s[i] == '}') depth--;
    if (depth == 0 && i < s.length - 1) return s;
  }
  return s.substring(1, s.length - 1);
}

/// `key=value` pairs (a key alone has a null value).
List<(String, String?)> _keyvals(String s) => [
  for (final item in _clist(s))
    if (_topLevelEquals(item) case final eq when eq > 0)
      (item.substring(0, eq).trim(), _unbrace(item.substring(eq + 1).trim()))
    else
      (item, null),
];

int _topLevelEquals(String s) {
  var depth = 0;
  for (var i = 0; i < s.length; i++) {
    if (s[i] == '{') depth++;
    if (s[i] == '}') depth--;
    if (s[i] == '=' && depth == 0) return i;
  }
  return -1;
}

/// A `sep-` value: up to three numbers are a math skip
/// (`1,2` → `\mskip 1mu plus 2mu`), 0 nothing, anything else itself.
String _rubber(String v) {
  final m = RegExp(r'^-?\d+(?:,\d+){0,2}$').firstMatch(v.replaceAll(' ', ''));
  if (m == null) return v;
  final n = v.replaceAll(' ', '').split(',');
  if (n.every((x) => int.parse(x) == 0)) return '';
  final words = ['', ' plus ', ' minus '];
  return '\\mskip ${[for (final (i, x) in n.indexed) '${words[i]}${x}mu'].join()}';
}

/// The two delimiters of a `delims-` value (`()`, `.\rvert`, `\{\}`).
(String, String)? _delimPair(String v) {
  final items = <String>[];
  for (final t in _lexed(v)) {
    if (t.isEof || t.kind == TokenKind.space) continue;
    items.add(t.text);
  }
  return items.length == 2 ? (items[0], items[1]) : null;
}

bool _bool(String? v) => v == null || v.trim() == 'true';

const _scales = {'auto', 'none', 'big', 'Big', 'bigg', 'Bigg'};

/// Sets [key] of a derivative to [value]; false when it is no such key.
bool _setDvKey(_DvSettings s, String key, String? value) {
  final v = value ?? '';
  String name(String k) => k
      .replaceAll('-/!', '_slash_compact')
      .replaceAll('-!', '_compact')
      .replaceAll('-/', '_slash')
      .replaceAll('-', '_');
  switch (key) {
    case 'style-inf':
      s.infNum = s.infDen = v;
    case 'style-inf-num':
      s.infNum = v;
    case 'style-inf-den':
      s.infDen = v;
    case 'style-frac':
      s.frac = v;
    case 'style-frac-/':
      s.fracSlash = v;
    case 'style-var' when v == 'single' || v == 'multiple':
      s.styleVar = v;
    case 'style-var-/' when v == 'single' || v == 'multiple':
      s.styleVarSlash = v;
    case 'style-var-!' when const {'single', 'multiple', 'mixed'}.contains(v):
      s.styleVarCompact = v;
    case 'style-var-/!' when const {'single', 'multiple', 'mixed'}.contains(v):
      s.styleVarSlashCompact = v;
    case 'switch-*':
      s.switchStar = _bool(value);
    case 'switch-/':
      s.switchSlash = _bool(value);
    case 'switch-!':
      s.switchCompact = _bool(value);
    case 'switch-sort':
      s.switchSort = _bool(value);
    case 'sort-method':
      s.sortMethod = _clist(v).take(3).toList();
    case 'sort-numerical':
      s.sortNumerical = v;
    case 'fun':
      s.fun = _bool(value);
    case 'frac':
      s.fracDelims = _bool(value);
    case 'var':
      s.vars = value == null ? const ['all'] : _clist(v);
    case 'order' || 'ord':
      s.order = _clist(v);
    case 'mixed-order' || 'mixord':
      s.mixedOrder = v;
    case _ when key.startsWith('scale-') && _scales.contains(v):
      s.scale[name(key.substring(6))] = v;
    case _ when key.startsWith('delims-'):
      final pair = _delimPair(v);
      if (pair != null) s.delims[name(key.substring(7))] = pair;
    case _ when key.startsWith('sep-'):
      s.sep[name(key.substring(4))] = _rubber(v);
    case _
        when key.startsWith('sort-') &&
            key.endsWith('-reverse') &&
            (value == null || value == 'true' || value == 'false'):
      final what = key.substring(5, key.length - 8);
      _bool(value) ? s.reverse.add(what) : s.reverse.remove(what);
    default:
      return false;
  }
  return true;
}

/// Sets [key] of a differential to [value]; false when it is no such key.
bool _setDifKey(_DifSettings s, String key, String? value) {
  final v = value ?? '';
  String name(String k) => k.replaceAll('-*', '_star').replaceAll('-', '_');
  switch (key) {
    case 'style-inf':
      s.inf = v;
    case 'style-var' when const {'single', 'multiple', 'mixed'}.contains(v):
      s.styleVar = v;
    case 'style-var-*' when const {'single', 'multiple', 'mixed'}.contains(v):
      s.styleVarStar = v;
    case 'switch-*':
      s.switchStar = _bool(value);
    case 'var':
      s.vars = value == null ? const ['all'] : _clist(v);
    case 'order' || 'ord':
      s.order = _clist(v);
    case _ when key.startsWith('scale-') && _scales.contains(v):
      s.scale[name(key.substring(6))] = v;
    case _ when key.startsWith('delims-'):
      final pair = _delimPair(v);
      if (pair != null) s.delims[name(key.substring(7))] = pair;
    case _ when key.startsWith('sep-'):
      s.sep[name(key.substring(4))] = _rubber(v);
    default:
      return false;
  }
  return true;
}

/// Applies a key list: keys the package does not know are orders
/// (`\pdv[n+2, \alpha]{f}{x,y,z}`), the first replacing the default.
void _applyKeys(
  String keys,
  bool Function(String key, String? value) set,
  void Function(List<String> order) setOrder,
) {
  List<String>? implicit;
  for (final (key, value) in _keyvals(keys)) {
    if (set(key, value)) continue;
    if (value != null) continue;
    (implicit ??= []).add(key);
  }
  if (implicit != null) setOrder(implicit);
}

// ---------------------------------------------------------------------------
// The mixed order: the orders added up, as the package does
// (\__deriv_mixed_order:NNn): numbers summed, like symbolic terms
// gathered, sorted by sign, symbol length and size.

/// A term: an integer coefficient over a denominator, times a symbol
/// over a symbol.
final class _Term {
  _Term(this.top, this.bottom, this.num, this.den);
  final String top, bottom;
  int num, den;
}

int _gcd(int a, int b) => b == 0 ? a.abs() : _gcd(b, a % b);

/// Splits `2a` into (2, 'a'), `-x` into (-1, 'x'), `3` into (3, '').
(int, String) _extract(String item) {
  var i = 0;
  while (i < item.length && '123456789-0'.contains(item[i])) {
    i++;
  }
  final digits = item.substring(0, i);
  final n = switch (digits) {
    '' => 1,
    '-' => -1,
    _ => int.tryParse(digits) ?? 1,
  };
  return (n, item.substring(i));
}

/// The number of items TeX would count in [s] (a control word or a
/// braced group is one).
int _itemCount(String s) {
  var n = 0, depth = 0;
  for (final t in _lexed(s)) {
    if (t.isEof || t.kind == TokenKind.space) continue;
    if (t.kind == TokenKind.character && t.text == '}') {
      depth--;
      continue;
    }
    if (depth == 0) n++;
    if (t.kind == TokenKind.character && t.text == '{') depth++;
  }
  return n;
}

String _mixedOrder(List<String> orders, _DvSettings s) {
  var input = orders.join(',').replaceAll(' ', '');
  input = input
      .replaceAll('--', ',')
      .replaceAll('-', ',-')
      .replaceAll('+', ',');
  final terms = <_Term>[];
  for (final item in input.split(',')) {
    if (item.isEmpty) continue;
    String top, bottom;
    int num, den;
    final slash = item.indexOf('/');
    if (slash >= 0) {
      (num, top) = _extract(item.substring(0, slash));
      var d = item.substring(slash + 1);
      if (d.startsWith('(') && d.endsWith(')')) {
        d = d.substring(1, d.length - 1);
      }
      (den, bottom) = _extract(d);
      if (top == bottom) top = bottom = '';
    } else {
      (num, top) = _extract(item);
      bottom = '';
      den = 1;
    }
    final same = terms.where((t) => t.top == top && t.bottom == bottom);
    if (same.isNotEmpty) {
      final t = same.first;
      t.num = t.num * den + num * t.den;
      t.den *= den;
    } else {
      terms.add(_Term(top, bottom, num, den));
    }
  }
  var numerical = '';
  final symbols = <String>[];
  final numbers = <int>[];
  for (final t in terms) {
    if (t.num == 0) continue;
    var (n, d) = (t.num, t.den);
    if (n == d) {
      n = d = 1;
    } else {
      if (d < 0) (n, d) = (-n, -d);
      final g = _gcd(n, d);
      if (g > 1) (n, d) = (n ~/ g, d ~/ g);
    }
    String symbol;
    if (t.top.isEmpty && t.bottom.isEmpty) {
      if (s.sortNumerical != 'symbolic') {
        numerical = d == 1 ? '$n' : '$n/$d';
        continue;
      }
      symbol = d == 1 ? '' : '/$d';
    } else if (t.top.isEmpty) {
      symbol = d == 1 ? '/${t.bottom}' : '/($d${t.bottom})';
    } else if (t.bottom.isEmpty) {
      symbol = d == 1 ? t.top : '${t.top}/$d';
    } else {
      symbol = d == 1 ? '${t.top}/${t.bottom}' : '${t.top}/($d${t.bottom})';
    }
    symbols.add(symbol);
    numbers.add(n);
  }
  final order = [for (var i = 0; i < symbols.length; i++) i];
  if (s.switchSort) {
    int compare(int a, int b) {
      for (final method in s.sortMethod) {
        // Positive: a first ("same"); negative: b first ("swapped").
        var c = switch (method) {
          'sign' =>
            (numbers[a] < 0) == (numbers[b] < 0)
                ? 0
                : (numbers[b] < 0 ? 1 : -1),
          'symbol' => _itemCount(symbols[a]).compareTo(_itemCount(symbols[b])),
          'abs' => numbers[a].abs().compareTo(numbers[b].abs()),
          'number' => numbers[a].compareTo(numbers[b]),
          'lexical' => symbols[b].compareTo(symbols[a]),
          _ => 0,
        };
        if (c != 0) {
          if (s.reverse.contains(method)) c = -c;
          return -c;
        }
      }
      return 0;
    }

    // A stable sort, as the package's merge sort.
    for (var i = 1; i < order.length; i++) {
      final x = order[i];
      var j = i - 1;
      while (j >= 0 && compare(order[j], x) > 0) {
        order[j + 1] = order[j];
        j--;
      }
      order[j + 1] = x;
    }
  }
  final sorted = <String>[
    for (final i in order)
      if (symbols[i].isEmpty)
        '${numbers[i]}'
      else if (symbols[i].startsWith('/'))
        '${numbers[i]}${symbols[i]}'
      else
        switch (numbers[i]) {
          1 => symbols[i],
          -1 => '-${symbols[i]}',
          _ => '${numbers[i]}${symbols[i]}',
        },
  ];
  var out = sorted.join('+');
  if (numerical.isNotEmpty) {
    if (out.isEmpty) {
      out = numerical;
    } else if (s.sortNumerical == 'first') {
      out = '$numerical+$out';
    } else if (s.sortNumerical == 'last' || !out.startsWith('-')) {
      out = '$out+$numerical';
    } else {
      out = '$numerical$out';
    }
  }
  out = out.replaceAll('+-', '-');
  return out.isEmpty ? '0' : out;
}

// ---------------------------------------------------------------------------
// Building the output

/// Variable [i] of [vars] split at its commas, the last one cut off when
/// the argument is.
List<MacroArgument> _splitVariables(MacroArgument a) {
  final out = <MacroArgument>[];
  var current = <Token>[];
  var depth = 0;
  void add() {
    while (current.isNotEmpty && current.first.kind == TokenKind.space) {
      current.removeAt(0);
    }
    while (current.isNotEmpty && current.last.kind == TokenKind.space) {
      current.removeLast();
    }
    out.add(MacroArgument(current, a.end));
    current = [];
  }

  for (final t in a.tokens) {
    if (t.kind == TokenKind.character) {
      if (t.text == '{') depth++;
      if (t.text == '}') depth--;
      if (t.text == ',' && depth == 0) {
        add();
        continue;
      }
    }
    current.add(t);
  }
  add();
  out.removeWhere((v) => v.tokens.isEmpty);
  if (out.isEmpty) out.add(MacroArgument(const [], a.end));
  if (a.incomplete) {
    out.last = MacroArgument(out.last.tokens, a.end, incomplete: true);
  }
  return out;
}

/// `\__deriv_handle_double_sp:n`: a variable that already ends in a
/// superscript is braced before an order is put on it.
List<Object> _variable(MacroArgument v) {
  final items = <String>[];
  var depth = 0;
  for (final t in v.tokens) {
    if (t.kind == TokenKind.space) continue;
    if (t.kind == TokenKind.character && t.text == '}') {
      depth--;
      continue;
    }
    if (depth == 0) items.add(t.text);
    if (t.kind == TokenKind.character && t.text == '{') depth++;
  }
  final n = items.length;
  if ((n >= 2 && items[n - 2] == '^') || (n >= 4 && items[n - 4] == '^')) {
    return ['{', v, '}'];
  }
  return [v];
}

/// The variable flags `var=…` sets: all, none or the listed positions.
List<bool> _varFlags(List<String> vars, int count) => [
  for (var i = 1; i <= count; i++)
    vars.contains('all') || (!vars.contains('none') && vars.contains('$i')),
];

/// Delimiters [pair] around [code], scaled as [scale] says.
List<Object> _withDelims(
  (String, String) pair,
  String scale,
  List<Object> code,
) {
  final (l, r) = pair;
  switch (scale) {
    case 'none':
      return [if (l != '.') l, '{', ...code, '}', if (r != '.') r];
    case 'big' || 'Big' || 'bigg' || 'Bigg':
      return ['\\${scale}l$l{', ...code, '}\\${scale}r$r'];
    default:
      return ['\\left$l{', ...code, '}\\right$r'];
  }
}

/// `^{…}` with [sep] first.
List<Object> _sp(String sep, List<Object> order) => [
  '^{',
  if (sep.isNotEmpty) '$sep ',
  ...order,
  '}',
];

/// A differential's variables in [style] (`\__deriv_i_build_var_…`).
/// [seps], [delims] and [scale] are the command's, [inf] its symbol.
List<Object> _differentials({
  required String style,
  required List<MacroArgument> vars,
  required List<String> orders,
  required List<bool> flags,
  required String inf,
  required Map<String, String> seps,
  required (String, String) delims,
  required String scale,
}) {
  String sep(String name) {
    final v = seps[name] ?? '';
    return v.isEmpty ? '' : '$v ';
  }

  List<Object> variable(int i) =>
      flags[i] ? _withDelims(delims, scale, [vars[i]]) : _variable(vars[i]);
  final out = <Object>[];
  if (style == 'single') {
    // Trailing orders of 1 are dropped.
    final ords = orders.take(vars.length).toList();
    while (ords.isNotEmpty && ords.last == '1') {
      ords.removeLast();
    }
    out.add('$inf _{${sep('inf_var')}');
    for (var i = 0; i < vars.length; i++) {
      if (i > 0) out.add(sep('var_var'));
      out.addAll(variable(i));
    }
    out.add('}');
    if (ords.isNotEmpty) {
      out.add('^{${sep('inf_ord')}${ords.join(sep('ord_ord'))}}');
    }
    return out;
  }
  final ords = [
    for (var i = 0; i < vars.length; i++) i < orders.length ? orders[i] : '1',
  ];
  for (var i = 0; i < vars.length; i++) {
    out.add('$inf ');
    final shown = ords[i] != '1';
    if (style == 'multiple') {
      if (shown) {
        out.add('^{${sep('inf_ord')}${ords[i]}}${sep('ord_var')}');
      } else {
        out.add(sep('inf_var'));
      }
      out.addAll(variable(i));
    } else {
      if (shown) out.add('^{${sep('inf_ord')}${ords[i]}}');
      out.addAll(['_{${sep('inf_var')}', ...variable(i), '}']);
    }
    if (i < vars.length - 1) out.add(sep('var_inf'));
  }
  return out;
}

/// A derivative, `\odv`…: [s] its settings with the keys applied.
List<Object> _dvBuild(
  _DvSettings s, {
  required bool star,
  required bool slash,
  required bool compact,
  required MacroArgument function,
  required MacroArgument variables,
  MacroArgument? below,
  MacroArgument? above,
}) {
  String sep(String name) {
    final v = s.sep[name] ?? '';
    return v.isEmpty ? '' : '$v ';
  }

  String scale(String name) => s.scale[name] ?? 'auto';
  final vars = _splitVariables(variables);
  final fn = function.tokens.isEmpty && !function.incomplete ? null : function;

  /// The function after [sepName]: in delimiters with `fun`.
  List<Object> insertFun(String sepName) => fn == null
      ? const []
      : [
          sep(sepName),
          if (s.fun)
            ..._withDelims(s.delims['fun']!, scale('fun'), [fn])
          else
            fn,
        ];

  /// The point of evaluation around [code] (`_{…}^{…}`).
  List<Object> evaluation(String name, List<Object> code) {
    bool given(MacroArgument? a) =>
        a != null && a.tokens.any((t) => t.kind != TokenKind.space);
    if (!given(below) && !given(above)) return code;
    return [
      ..._withDelims(s.delims[name]!, scale(name), code),
      if (given(below)) ...['_{', sep('eval_sb'), below!, '}'],
      if (given(above)) ...['^{', sep('eval_sp'), above!, '}'],
    ];
  }

  if (compact != s.switchCompact) {
    final slashed = slash != s.switchSlash;
    final style = slashed ? s.styleVarSlashCompact : s.styleVarCompact;
    final den = _differentials(
      style: style,
      vars: vars,
      orders: s.order,
      flags: _varFlags(s.vars, vars.length),
      inf: s.infNum,
      seps: s.sep,
      delims: s.delims['var_compact']!,
      scale: scale('var_compact'),
    );
    return evaluation('eval_compact', [...den, ...insertFun('inf_fun')]);
  }

  final slashed = slash != s.switchSlash;
  final style = slashed ? s.styleVarSlash : s.styleVar;
  final flags = _varFlags(s.vars, vars.length);
  final den = <Object>[];
  var mixed = s.mixedOrder;
  if (style == 'multiple') {
    final ords = [
      for (var i = 0; i < vars.length; i++)
        i < s.order.length ? s.order[i] : '1',
    ];
    if (mixed == '1') mixed = _mixedOrder(ords, s);
    for (var i = 0; i < vars.length; i++) {
      den.addAll(['${s.infDen} ', sep('inf_var')]);
      den.addAll(
        flags[i]
            ? _withDelims(s.delims['var']!, scale('var'), [vars[i]])
            : _variable(vars[i]),
      );
      final last = i == vars.length - 1;
      if (ords[i] != '1') {
        den.addAll(_sp(sep('var_ord'), [ords[i]]));
        if (!last) den.add(sep('ord_inf'));
      } else if (!last) {
        den.add(sep('var_inf'));
      }
    }
  } else {
    // One variable: the list as typed, its orders as one.
    final joined = <Object>[];
    for (var i = 0; i < vars.length; i++) {
      if (i > 0) joined.add(sep('var_var'));
      joined.add(vars[i]);
    }
    final ords = s.order.join(sep('ord_ord'));
    den.addAll(['${s.infDen} ', sep('inf_var')]);
    if (flags.isNotEmpty && flags.first) {
      den.addAll(_withDelims(s.delims['var']!, scale('var'), joined));
    } else if (vars.length == 1) {
      den.addAll(_variable(vars.single));
    } else {
      den.addAll(joined);
    }
    if (ords != '1') den.addAll(_sp(sep('var_ord'), [ords]));
    if (mixed == '1') mixed = ords;
  }

  final starred = star != s.switchStar;
  final numerator = <Object>[
    '${s.infNum} ',
    if (mixed != '1') ..._sp(sep('inf_ord'), [mixed]),
    if (!starred) ...insertFun(mixed != '1' ? 'ord_fun' : 'inf_fun'),
  ];
  final fraction = [
    slashed ? s.fracSlash : s.frac,
    '{',
    ...numerator,
    '}{',
    ...den,
    '}',
  ];
  final delimited = s.fracDelims
      ? _withDelims(
          s.delims[slashed ? 'frac_slash' : 'frac']!,
          scale(slashed ? 'frac_slash' : 'frac'),
          fraction,
        )
      : fraction;
  return evaluation(slashed ? 'eval_slash' : 'eval', [
    ...delimited,
    if (starred) ...insertFun('frac_fun'),
  ]);
}

/// Raw tokens read for a command, kept so that they can be put back.
final class _Reader {
  _Reader(this.e);
  final MacroExpander e;
  final taken = <Token>[];

  Token _pop() {
    final t = e.popRaw();
    if (!t.isEof) taken.add(t);
    return t;
  }

  void _skipSpaces() {
    while (e.peekRaw().kind == TokenKind.space) {
      _pop();
    }
  }

  bool char(String c) {
    _skipSpaces();
    final t = e.peekRaw();
    if (t.kind == TokenKind.character && t.text == c) {
      _pop();
      return true;
    }
    return false;
  }

  bool nextIs(String c) {
    _skipSpaces();
    final t = e.peekRaw();
    return t.kind == TokenKind.character && t.text == c;
  }

  MacroArgument _until(String close, Token open) {
    final tokens = <Token>[];
    var depth = 0;
    while (true) {
      final t = _pop();
      if (t.isEof) return MacroArgument(tokens, t.span.end, incomplete: true);
      if (t.kind == TokenKind.character) {
        if (t.text == '{') depth++;
        if (t.text == '}') {
          if (depth == 0 && close == '}') {
            return MacroArgument(tokens, t.span.end);
          }
          depth--;
        }
        if (t.text == close && depth == 0 && close != '}') {
          return MacroArgument(tokens, t.span.end);
        }
      }
      tokens.add(t);
    }
  }

  MacroArgument? optional() {
    _skipSpaces();
    final t = e.peekRaw();
    if (!(t.kind == TokenKind.character && t.text == '[')) return null;
    return _until(']', _pop());
  }

  MacroArgument argument() {
    _skipSpaces();
    final t = e.peekRaw();
    if (t.isEof) return MacroArgument(const [], t.span.end, incomplete: true);
    if (t.kind == TokenKind.character && t.text == '}') {
      return MacroArgument(const [], t.span.start);
    }
    _pop();
    if (t.kind == TokenKind.character && t.text == '{') return _until('}', t);
    return MacroArgument([t], t.span.end);
  }

  /// Puts back everything read.
  void unread() => e.pushAll(taken);
}

/// The settings of the derivative [name] with [keys] applied.
_DvSettings _dvSettings(String name, MacroArgument? keys) {
  final s = switch (name) {
    'pdv' || 'jdv' => _DvSettings(r'\partial', r'\partial'),
    'mdv' => _DvSettings(r'\mathrm{D}', r'\mathrm{D}'),
    'fdv' => _DvSettings(r'\delta', r'\delta'),
    'adv' => _DvSettings(r'\Delta', r'\Delta'),
    _ => _DvSettings(r'\mathrm{d}', r'\mathrm{d}'),
  };
  if (name == 'jdv') {
    s.fun = true;
    s.vars = const ['1'];
  }
  if (name == 'pdv') {
    s.styleVar = s.styleVarSlash = 'multiple';
    s.styleVarCompact = 'mixed';
    s.styleVarSlashCompact = 'multiple';
    s.delims['eval'] = s.delims['eval_slash'] = s.delims['eval_compact'] = (
      '(',
      ')',
    );
  }
  if (keys != null) {
    _applyKeys(
      _text(keys.tokens),
      (k, v) => _setDvKey(s, k, v),
      (o) => s.order = o,
    );
  }
  return s;
}

/// A derivative command of the package (`\odv`…). [physics]: physics'
/// command of the same name, used where only its syntax fits (see the
/// top of this file); [physicsThree]: physics' three-argument form too.
FunctionMacro _dvCommand(
  String name, {
  MacroDefinition? physics,
  bool physicsThree = false,
}) => FunctionMacro((e, call) {
  final r = _Reader(e);
  final star = r.char('*');
  final keys = r.optional();
  final function = r.argument();
  if (physics is FunctionMacro && !function.incomplete) {
    final next = r.nextIs('{');
    var physicsForm = !next && !r.nextIs('/') && !r.nextIs('!');
    if (next && physicsThree) {
      // \pdv{f}{x}{y}: physics' mixed derivative.
      final mark = r.taken.length;
      r.argument();
      physicsForm = r.nextIs('{');
      if (!physicsForm) {
        // Not physics': read the variables again below.
        final back = r.taken.sublist(mark);
        r.taken.removeRange(mark, r.taken.length);
        e.pushAll(back);
      }
    }
    if (physicsForm) {
      r.unread();
      return physics.expand(e, call);
    }
  }
  final slash = r.char('/');
  final compact = r.char('!');
  final variables = function.incomplete
      ? MacroArgument(const [], function.end, incomplete: true)
      : r.argument();
  MacroArgument? below, above;
  var end = variables.end;
  if (!variables.incomplete) {
    for (var k = 0; k < 2; k++) {
      if (below == null && r.char('_')) {
        below = r.argument();
        end = below.end;
        if (below.incomplete) break;
      } else if (above == null && r.char('^')) {
        above = r.argument();
        end = above.end;
        if (above.incomplete) break;
      }
    }
  }
  if (keys?.incomplete ?? false) return _out(call, keys!.end, const ['{']);
  final s = _dvSettings(name, keys);
  final out = _dvBuild(
    s,
    star: star,
    slash: slash,
    compact: compact,
    function: function,
    variables: variables,
    below: below,
    above: above,
  );
  final cut =
      function.incomplete ||
      variables.incomplete ||
      (below?.incomplete ?? false) ||
      (above?.incomplete ?? false);
  return _out(call, end, cut ? ['{', ...out] : ['{', ...out, '}']);
});

/// A differential command of the package (`\odif`…).
FunctionMacro _difCommand(String name) => FunctionMacro((e, call) {
  final r = _Reader(e);
  final star = r.char('*');
  final keys = r.optional();
  final variables = r.argument();
  if (keys?.incomplete ?? false) return _out(call, keys!.end, const ['{']);
  final s = switch (name) {
    'pdif' => _DifSettings(r'\partial'),
    'mdif' => _DifSettings(r'\mathrm{D}'),
    'fdif' => _DifSettings(r'\delta'),
    'adif' => _DifSettings(r'\Delta'),
    _ => _DifSettings(r'\mathrm{d}'),
  };
  if (name == 'pdif' || name == 'mdif') {
    s.styleVar = 'mixed';
    s.styleVarStar = 'multiple';
  }
  if (keys != null) {
    _applyKeys(
      _text(keys.tokens),
      (k, v) => _setDifKey(s, k, v),
      (o) => s.order = o,
    );
  }
  final starred = star != s.switchStar;
  final vars = _splitVariables(variables);
  String sep(String name) {
    final v = s.sep[name] ?? '';
    return v.isEmpty ? '' : '$v ';
  }

  final body = _differentials(
    style: starred ? s.styleVarStar : s.styleVar,
    vars: vars,
    orders: s.order,
    flags: _varFlags(s.vars, vars.length),
    inf: s.inf,
    seps: s.sep,
    delims: s.delims[starred ? 'var_star' : 'var']!,
    scale: s.scale[starred ? 'var_star' : 'var'] ?? 'auto',
  );
  final out = ['{', sep('begin'), ...body, sep('end')];
  return _out(call, variables.end, variables.incomplete ? out : [...out, '}']);
});

/// The derivative package's commands. \pdv and \fdv fall back to
/// physics' forms that derivative cannot read (see the top of the file).
final Map<String, MacroDefinition> _derivativeMacros = {
  r'\odv': _dvCommand('odv'),
  r'\pdv': _dvCommand('pdv', physics: _physics[r'\pdv'], physicsThree: true),
  r'\mdv': _dvCommand('mdv'),
  r'\fdv': _dvCommand('fdv', physics: _physics[r'\fdv']),
  r'\adv': _dvCommand('adv'),
  r'\jdv': _dvCommand('jdv'),
  r'\odif': _difCommand('odif'),
  r'\pdif': _difCommand('pdif'),
  r'\mdif': _difCommand('mdif'),
  r'\fdif': _difCommand('fdif'),
  r'\adif': _difCommand('adif'),
  // \slashfrac[scale]{a}{b}: a/b with the slash sized to both.
  r'\slashfrac': _xparse('o m m', (a) {
    final scale = a.has(0) ? _text(a[0].tokens).trim() : 'auto';
    return switch (scale) {
      'auto' => [r'\left.{', a[1], r'}\middle/{', a[2], r'}\right.'],
      'none' => ['{', a[1], '}/{', a[2], '}'],
      _ => ['\\${scale}l.{', a[1], '}\\$scale/{', a[2], '}\\${scale}r.'],
    };
  }),
};
