part of 'parser.dart';

// tikz-cd's `tikzcd` and bussproofs' `prooftree`: environments whose
// commands (`\arrow`, `\AxiomC`…) mean something only inside them.

/// An `\arrow` read while its cell was parsed; its labels are parsed as
/// math once the diagram is done.
final class _PendingArrow {
  _PendingArrow(this.call, this.row, this.column, this.options, this.end);

  final Token call;
  final int row, column;

  /// The tokens of `[…]`, then the old forms' `{direction}` and `{label}`.
  final List<Token> options;
  int end;

  /// The old form's `{direction}`.
  List<Token>? direction;

  /// The old form's labels: `[options]{label}`, repeated.
  final List<(List<Token>, List<Token>)> labels = [];
}

/// tikz-cd's separations by name (`row sep=large`), in em.
const Map<String, double> _rowSeps = {
  'tiny': 0.45,
  'small': 0.9,
  'scriptsize': 1.35,
  'normal': 1.8,
  'large': 2.7,
  'huge': 3.6,
};

const Map<String, double> _columnSeps = {
  'tiny': 0.6,
  'small': 1.2,
  'scriptsize': 1.8,
  'normal': 2.4,
  'large': 3.6,
  'huge': 4.8,
};

/// tikz-cd's unit for `shift left=n`: 0.56ex.
const double _shiftUnit = 0.56;

/// Splits `a, b={c, d}, e` at top-level commas, trimmed, empties dropped.
List<String> _splitKeys(String text) {
  final out = <String>[];
  var depth = 0, start = 0;
  var quoted = false;
  for (var k = 0; k <= text.length; k++) {
    final c = k < text.length ? text[k] : ',';
    if (c == '{') depth++;
    if (c == '}') depth--;
    if (c == '"' && depth == 0) quoted = !quoted;
    if (c == ',' && depth <= 0 && !quoted) {
      final item = text.substring(start, k).trim();
      if (item.isNotEmpty) out.add(item);
      start = k + 1;
    }
  }
  return out;
}

/// `key=value` split; the value null when there is no `=`. Braces around
/// the value go.
(String, String?) _keyValue(String item) {
  final eq = item.indexOf('=');
  if (eq < 0) return (item.trim().replaceAll(RegExp(r'\s+'), ' '), null);
  var value = item.substring(eq + 1).trim();
  if (value.startsWith('{') && value.endsWith('}')) {
    value = value.substring(1, value.length - 1).trim();
  }
  return (item.substring(0, eq).trim().replaceAll(RegExp(r'\s+'), ' '), value);
}

/// The text of [tokens], with a space after a control word that a letter
/// follows.
String _tokensText(List<Token> tokens) {
  final b = StringBuffer();
  for (var i = 0; i < tokens.length; i++) {
    final t = tokens[i];
    if (t.kind == TokenKind.space) {
      b.write(' ');
      continue;
    }
    b.write(t.text);
    if (t.kind == TokenKind.controlWord &&
        i + 1 < tokens.length &&
        RegExp(r'^[A-Za-z]').hasMatch(tokens[i + 1].text)) {
      b.write(' ');
    }
  }
  return b.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// [tokens] without spaces at either end.
List<Token> _trimTokens(List<Token> tokens) {
  var a = 0, b = tokens.length;
  while (a < b && tokens[a].kind == TokenKind.space) {
    a++;
  }
  while (b > a && tokens[b - 1].kind == TokenKind.space) {
    b--;
  }
  return tokens.sublist(a, b);
}

/// A dimension for `row sep` and `column sep`: a name of [names] or a
/// length, and whether `between origins` was given.
(Dimension?, bool) _separation(String value, Map<String, double> names) {
  final parts = _splitKeys(value);
  final origins = parts.contains('between origins');
  final first = parts.isEmpty ? '' : parts.first;
  final named = names[first];
  if (named != null) return (Dimension(named, LengthUnit.em), origins);
  return (parseDimension(first), origins);
}

extension _Diagrams on LatexParser {
  // -------------------------------------------------------------------------
  // tikzcd

  /// `\begin{tikzcd}[options] cells & … \\ … \end{tikzcd}`. Inside it,
  /// `\arrow` and `\ar` are defined locally: they take their arguments
  /// and record an arrow for the cell being parsed, wherever they stand
  /// in it.
  DiagramNode _tikzcdNode(Token begin) {
    final optionText = _rawStringArg(optional: true);
    final options = _splitKeys(optionText);
    Dimension? rowSep, columnSep;
    var rowOrigins = false, columnOrigins = false;
    String? ampersand;
    final arrowDefaults = <String>[], labelDefaults = <String>[];
    for (final o in options) {
      final (key, value) = _keyValue(o);
      if (value == null) continue;
      switch (key) {
        case 'row sep':
          (rowSep, rowOrigins) = _separation(value, _rowSeps);
        case 'column sep':
          (columnSep, columnOrigins) = _separation(value, _columnSeps);
        case 'sep':
          (rowSep, rowOrigins) = _separation(value, _rowSeps);
          (columnSep, columnOrigins) = _separation(value, _columnSeps);
        case 'ampersand replacement':
          if (value.startsWith(r'\')) ampersand = value;
        case 'arrows':
          arrowDefaults.addAll(_splitKeys(value));
        case 'labels':
          labelDefaults.addAll(_splitKeys(value));
      }
    }

    final pending = <_PendingArrow>[];
    var row = 0, column = 0;
    // `\arrow[options]`, the old `\arrow[options]{direction}[options]{label}`,
    // and the shortcuts `\rar`, `\dar`, `\drar`… (`\arrow[options]{r}`).
    MacroDefinition arrowMacro(String? fixed) => FunctionMacro((e, call) {
      final opt = e.readOptionalArgument();
      final a = _PendingArrow(
        call,
        row,
        column,
        opt?.tokens ?? const [],
        opt?.end ?? call.span.end,
      );
      if (fixed != null) {
        a.direction = [
          for (final c in fixed.split(''))
            Token(TokenKind.character, c, call.span),
        ];
      } else {
        e.skipRawSpaces();
        if (LatexParser._isChar(e.peekRaw(), '{')) {
          final dir = e.readArgument();
          a
            ..direction = dir.tokens
            ..end = dir.end;
        }
      }
      if (a.direction != null) {
        while (true) {
          e.skipRawSpaces();
          var labelOptions = const <Token>[];
          if (LatexParser._isChar(e.peekRaw(), '[')) {
            final o = e.readOptionalArgument()!;
            labelOptions = o.tokens;
            a.end = o.end;
            e.skipRawSpaces();
          }
          if (!LatexParser._isChar(e.peekRaw(), '{')) break;
          final label = e.readArgument();
          a.labels.add((labelOptions, label.tokens));
          a.end = label.end;
        }
      }
      pending.add(a);
      return const [];
    });

    final savedMode = _mode;
    _setMode(Mode.math);
    _macros.beginGroup();
    final rows = <List<MathNode>>[];
    var incomplete = false;
    var end = begin.span.end;
    try {
      _macros
        ..set(r'\arrow', arrowMacro(null))
        ..set(r'\ar', arrowMacro(null));
      for (final d in const ['r', 'l', 'd', 'u', 'ur', 'ul', 'dr', 'dl']) {
        _macros.set('\\${d}ar', arrowMacro(d));
      }
      if (ampersand != null) {
        _macros.set(
          ampersand,
          FunctionMacro(
            (e, call) => [Token(TokenKind.character, '&', call.span)],
          ),
        );
      }
      const stops = _Stops(cells: true);
      while (true) {
        final cells = <MathNode>[];
        column = 0;
        Token stop;
        while (true) {
          _macros.beginGroup();
          final (cell, cellStop) = _parseRow(stops);
          _macros.endGroup();
          stop = cellStop;
          _countAtom(stop);
          cells.add(cell);
          if (LatexParser._isChar(stop, '&')) {
            _pop();
            column++;
            continue;
          }
          break;
        }
        var last = false;
        if (stop.isEof) {
          _incomplete(r'\end{tikzcd}', stop.span);
          incomplete = true;
          end = source.text.length;
          last = true;
        } else if (stop.isControl && stop.text == r'\end') {
          _pop();
          final endName = _rawStringArg().trim();
          end = _x.peekRaw().span.start;
          if (_rawCutOff) {
            incomplete = true;
          } else if (endName != 'tikzcd') {
            _error(
              'mismatchedEnvironment',
              '\\begin{tikzcd} ended by \\end{$endName}',
              stop.span,
            );
          }
          last = true;
        } else {
          // \\ (with an ignored [gap]), \cr.
          _pop();
          if (stop.text == r'\\') _optionalGap();
          end = stop.span.end;
        }
        rows.add(cells);
        if (last) break;
        row++;
      }
    } finally {
      _macros.endGroup();
    }

    // A trailing \\ leaves an empty last row with no arrows: drop it.
    if (rows.length > 1 &&
        rows.last.length == 1 &&
        rows.last.single is RowNode &&
        (rows.last.single as RowNode).nodes.isEmpty &&
        !pending.any((a) => a.row == rows.length - 1)) {
      rows.removeLast();
    }

    try {
      final arrows = [
        for (final p in pending) _diagramArrow(p, arrowDefaults, labelDefaults),
      ];
      return DiagramNode(
        _spanFrom(begin, end),
        rows,
        arrows: arrows,
        options: options,
        rowSep: rowSep,
        columnSep: columnSep,
        rowSepBetweenOrigins: rowOrigins,
        columnSepBetweenOrigins: columnOrigins,
        incomplete: incomplete,
      );
    } finally {
      _setMode(savedMode);
    }
  }

  /// Parses [tokens] as a math argument: a label.
  MathNode _labelMath(List<Token> tokens, SourceSpan open, SourceSpan close) {
    final brace = Token(TokenKind.character, '{', open);
    _x.pushAll([brace, ...tokens, Token(TokenKind.character, '}', close)]);
    final node = _mathArgument(brace);
    return node is RowNode && node.braced
        ? RowNode(node.span, node.nodes)
        : node;
  }

  /// Resolves an `\arrow`'s options into a [DiagramArrow].
  DiagramArrow _diagramArrow(
    _PendingArrow p,
    List<String> arrowDefaults,
    List<String> labelDefaults,
  ) {
    final items = <List<Token>>[];
    var depth = 0;
    var quoted = false;
    var item = <Token>[];
    for (final t in p.options) {
      if (t.kind == TokenKind.character) {
        if (t.text == '{') depth++;
        if (t.text == '}') depth--;
        if (t.text == '"' && depth == 0) quoted = !quoted;
        if (t.text == ',' && depth == 0 && !quoted) {
          items.add(item);
          item = [];
          continue;
        }
      }
      item.add(t);
    }
    items.add(item);

    var direction = '';
    final options = <String>[];
    final labels = <DiagramLabel>[];
    final rawLabels = <(List<Token>, SourceSpan, SourceSpan, List<String>)>[];
    for (final raw in items) {
      final tokens = _trimTokens(raw);
      if (tokens.isEmpty) continue;
      if (LatexParser._isChar(tokens.first, '"')) {
        // "label" and its options.
        var close = tokens.length;
        var d = 0;
        for (var k = 1; k < tokens.length; k++) {
          final t = tokens[k];
          if (t.kind != TokenKind.character) continue;
          if (t.text == '{') d++;
          if (t.text == '}') d--;
          if (t.text == '"' && d == 0) {
            close = k;
            break;
          }
        }
        final body = tokens.sublist(1, close);
        final rest = close < tokens.length
            ? _tokensText(tokens.sublist(close + 1))
            : '';
        final mods = <String>[];
        var r = rest;
        if (r.startsWith("'")) {
          mods.add("'");
          r = r.substring(1).trim();
        }
        if (r.startsWith('{') && r.endsWith('}')) {
          r = r.substring(1, r.length - 1);
        }
        mods.addAll(_splitKeys(r));
        rawLabels.add((
          body,
          tokens.first.span,
          close < tokens.length ? tokens[close].span : tokens.last.span,
          mods,
        ));
        continue;
      }
      final text = _tokensText(tokens);
      if (direction.isEmpty && RegExp(r'^[rlud]+$').hasMatch(text)) {
        direction = text;
        continue;
      }
      options.add(text);
    }
    final dirTokens = p.direction;
    if (dirTokens != null) {
      final text = _tokensText(dirTokens);
      if (RegExp(r'^[rlud]*$').hasMatch(text)) {
        if (text.isNotEmpty) direction = text;
      } else {
        options.add(text);
      }
    }
    for (final (labelOptions, label) in p.labels) {
      final at = label.isEmpty ? p.call.span : label.first.span;
      rawLabels.add((
        label,
        at,
        label.isEmpty ? at : label.last.span,
        _splitKeys(_tokensText(labelOptions)),
      ));
    }

    var fromRow = p.row, fromColumn = p.column;
    int? toRow, toColumn;
    var head = DiagramTip.arrow, tail = DiagramTip.none;
    var doubleLine = false;
    var line = DiagramLine.solid;
    var drawn = true, phantom = false, crossing = false;
    var bend = 0.0;
    Dimension? shift;
    LatexColor? color;
    // Keys that place labels (TikZ's `pos`, `swap`) given to the arrow
    // apply to all its labels.
    final forLabels = [...labelDefaults];
    // `to=2-3` (row-column) or `to=dr` (a direction from the arrow's cell).
    (int, int)? cellOf(String value) {
      final m = RegExp(r'^(\d+)-(\d+)$').firstMatch(value);
      if (m != null) return (int.parse(m[1]!) - 1, int.parse(m[2]!) - 1);
      if (RegExp(r'^[rlud]+$').hasMatch(value)) {
        int count(String c) => c.allMatches(value).length;
        return (
          p.row + count('d') - count('u'),
          p.column + count('r') - count('l'),
        );
      }
      return null;
    }

    void tips(DiagramTip start, DiagramTip end, {bool? double}) {
      tail = start;
      head = end;
      if (double != null) doubleLine = double;
    }

    const none = DiagramTip.none, to = DiagramTip.arrow;
    for (final o in [...arrowDefaults, ...options]) {
      final (key, value) = _keyValue(o);
      switch (key) {
        case 'to' || 'from' when value != null:
          final at = cellOf(value);
          if (at == null) break;
          if (key == 'to') {
            (toRow, toColumn) = at;
          } else {
            (fromRow, fromColumn) = at;
          }
        // tikz-cd's arrow styles: each sets the tips it names.
        case 'rightarrow' || '->':
          tips(none, to);
        case 'leftarrow' || '<-':
          tips(to, none);
        case 'leftrightarrow' || '<->':
          tips(to, to);
        case 'dash' || '-':
          tips(none, none);
        case 'to head':
          head = to;
        case 'no head':
          head = none;
        case 'no tail':
          tail = none;
        case 'maps to':
          tail = DiagramTip.bar;
        case 'Rightarrow' || '=>':
          tips(none, to, double: true);
        case 'Leftarrow' || '<=':
          tips(to, none, double: true);
        case 'Leftrightarrow' || '<=>':
          tips(to, to, double: true);
        case 'equal' || 'equals':
          tips(none, none, double: true);
        case 'double line':
          doubleLine = true;
        case 'mapsto' || '|->':
          tips(DiagramTip.bar, to);
        case 'mapsfrom' || '<-|':
          tips(to, DiagramTip.bar);
        case 'Mapsto':
          tips(DiagramTip.bar, to, double: true);
        case 'Mapsfrom':
          tips(to, DiagramTip.bar, double: true);
        case 'hook':
          tail = DiagramTip.hook;
        case "hook'":
          tail = DiagramTip.hookOpposite;
        case 'hookrightarrow':
          tips(DiagramTip.hook, to);
        case 'hookleftarrow':
          tips(to, DiagramTip.hook);
        case 'two heads':
          head = DiagramTip.twoHeads;
        case 'twoheadrightarrow' || '->>':
          tips(none, DiagramTip.twoHeads);
        case 'twoheadleftarrow' || '<<-':
          tips(DiagramTip.twoHeads, none);
        case 'tail':
          tail = DiagramTip.tail;
        case 'rightarrowtail' || '>->':
          tips(DiagramTip.tail, to);
        case 'leftarrowtail' || '<-<':
          tips(to, DiagramTip.tail);
        case 'harpoon':
          head = DiagramTip.harpoon;
        case "harpoon'":
          head = DiagramTip.harpoonOpposite;
        case 'rightharpoonup':
          tips(none, DiagramTip.harpoon);
        case 'rightharpoondown':
          tips(none, DiagramTip.harpoonOpposite);
        case 'leftharpoonup':
          tips(DiagramTip.harpoon, none);
        case 'leftharpoondown':
          tips(DiagramTip.harpoonOpposite, none);
        case 'dashrightarrow':
          tips(none, to);
          line = DiagramLine.dashed;
        case 'dashleftarrow':
          tips(to, none);
          line = DiagramLine.dashed;
        case 'dashed' || 'densely dashed' || 'loosely dashed' || 'dash pattern':
          line = DiagramLine.dashed;
        case 'dotted' || 'densely dotted' || 'loosely dotted':
          line = DiagramLine.dotted;
        case 'solid':
          line = DiagramLine.solid;
        // Squiggly arrows are drawn straight.
        case 'rightsquigarrow':
          tips(none, to);
        case 'leftsquigarrow':
          tips(to, none);
        case 'leftrightsquigarrow':
          tips(to, to);
        case 'bend left' || 'bend right':
          final angle = value == null ? 30.0 : double.tryParse(value);
          if (angle != null) bend = key == 'bend left' ? angle : -angle;
        case 'shift left' || 'shift right':
          // A number counts 0.56ex units; a length is a length.
          final v = value ?? '1';
          final n = double.tryParse(v);
          final d = n != null
              ? Dimension(n * _shiftUnit, LengthUnit.ex)
              : parseDimension(v);
          if (d != null) shift = key == 'shift left' ? d : -d;
        case 'phantom':
          drawn = false;
          phantom = true;
        case 'draw' when value == 'none':
          drawn = false;
        case 'crossing over':
          crossing = true;
        case "'" ||
            'swap' ||
            'near start' ||
            'near end' ||
            'very near start' ||
            'very near end' ||
            'at start' ||
            'at end' ||
            'midway' ||
            'pos':
          forLabels.add(o);
        case 'color' || 'draw' when value != null:
          final c = namedColors[value.toLowerCase()];
          if (c != null) color = LatexColor(0xFF000000 | c);
        default:
          final c = value == null ? namedColors[key.toLowerCase()] : null;
          if (c != null) color = LatexColor(0xFF000000 | c);
      }
    }
    if (toRow == null || toColumn == null) {
      final down = 'd'.allMatches(direction).length;
      final up = 'u'.allMatches(direction).length;
      final right = 'r'.allMatches(direction).length;
      final left = 'l'.allMatches(direction).length;
      toRow = fromRow + down - up;
      toColumn = fromColumn + right - left;
    }

    for (final (body, open, close, mods) in rawLabels) {
      var swap = false;
      var position = 0.5;
      var placement = phantom
          ? DiagramLabelPlacement.center
          : DiagramLabelPlacement.auto;
      LatexColor? labelColor;
      for (final m in [...forLabels, ...mods]) {
        final (key, value) = _keyValue(m);
        switch (key) {
          case "'" || 'swap':
            swap = !swap;
          case 'description':
            placement = DiagramLabelPlacement.description;
          case 'marking':
            placement = DiagramLabelPlacement.center;
          case 'above' || 'below' || 'left' || 'right':
            placement = DiagramLabelPlacement.values.byName(key);
          case 'near start':
            position = 0.25;
          case 'near end':
            position = 0.75;
          case 'very near start':
            position = 0.125;
          case 'very near end':
            position = 0.875;
          case 'at start':
            position = 0;
          case 'at end':
            position = 1;
          case 'midway':
            position = 0.5;
          case 'pos' when value != null:
            position = (double.tryParse(value) ?? position).clamp(0, 1);
          case 'color' when value != null:
            final c = namedColors[value.toLowerCase()];
            if (c != null) labelColor = LatexColor(0xFF000000 | c);
          default:
            final c = value == null ? namedColors[key.toLowerCase()] : null;
            if (c != null) labelColor = LatexColor(0xFF000000 | c);
        }
      }
      labels.add(
        DiagramLabel(
          _labelMath(body, open, close),
          options: mods,
          swap: swap,
          position: position,
          placement: placement,
          color: labelColor,
        ),
      );
    }

    return DiagramArrow(
      SourceSpan(p.call.span.start, math.max(p.end, p.call.span.end)),
      row: p.row,
      column: p.column,
      fromRow: fromRow,
      fromColumn: fromColumn,
      toRow: toRow,
      toColumn: toColumn,
      direction: direction,
      labels: labels,
      options: options,
      head: head,
      tail: tail,
      doubleLine: doubleLine,
      line: line,
      drawn: drawn,
      bend: bend,
      shift: shift,
      crossingOver: crossing,
      color: color,
    );
  }

  // -------------------------------------------------------------------------
  // prooftree

  /// `\begin{prooftree} \AxiomC{…} \UnaryInfC{…} … \end{prooftree}`: each
  /// axiom pushes a tree on a stack; each inference pops its premises and
  /// pushes the tree they make with its conclusion (bussproofs).
  ProofTreeNode _proofTreeNode(Token begin) {
    final stack = <ProofStep>[];
    MathNode? leftLabel, rightLabel;
    ProofRule? rule;
    DiagramLine? ruleStyle;
    var defaultRule = ProofRule.single;
    var defaultStyle = DiagramLine.solid;
    var rootAtTop = false;
    var incomplete = false;
    var end = begin.span.end;
    final savedMode = _mode;
    _setMode(Mode.math);
    _macros.beginGroup();
    try {
      while (true) {
        _skipSpaces();
        final t = _peek();
        if (t.isEof) {
          _incomplete(r'\end{prooftree}', t.span);
          incomplete = true;
          end = source.text.length;
          break;
        }
        if (t.isControl && t.text == r'\end') {
          _pop();
          final endName = _rawStringArg().trim();
          end = _x.peekRaw().span.start;
          if (_rawCutOff) {
            incomplete = true;
          } else if (endName != 'prooftree') {
            _error(
              'mismatchedEnvironment',
              '\\begin{prooftree} ended by \\end{$endName}',
              t.span,
            );
          }
          break;
        }
        final premises = t.isControl ? _proofPremises[t.text] : null;
        if (premises != null) {
          _pop();
          MathNode conclusion;
          MathNode? before;
          var stepEnd = t.span.end;
          if (!t.text.endsWith('C')) {
            (before, conclusion) = _centredFormula(t);
          } else {
            final body = _textArgument(t);
            conclusion = TextGroupNode(body.span, _asRow(body));
          }
          stepEnd = math.max(stepEnd, conclusion.span.end);
          final take = math.min(premises, stack.length);
          if (take < premises) {
            _report(
              Diagnostic(
                code: 'proofStackUnderflow',
                message:
                    '${t.text} needs $premises premises; '
                    '${take == 0 ? 'none are' : 'only $take'} available',
                span: t.span,
                severity: Severity.warning,
              ),
            );
          }
          final above = stack.sublist(stack.length - take);
          stack.removeRange(stack.length - take, stack.length);
          stack.add(
            ProofStep(
              SourceSpan(t.span.start, stepEnd),
              t.text,
              conclusion,
              premises: above,
              beforeCenter: before,
              leftLabel: premises == 0 ? null : leftLabel,
              rightLabel: premises == 0 ? null : rightLabel,
              rule: premises == 0 ? ProofRule.single : rule ?? defaultRule,
              ruleStyle: premises == 0
                  ? DiagramLine.solid
                  : ruleStyle ?? defaultStyle,
            ),
          );
          if (premises > 0) {
            leftLabel = rightLabel = null;
            rule = null;
            ruleStyle = null;
          }
          end = stepEnd;
          continue;
        }
        if (t.isControl) {
          var known = true;
          switch (t.text) {
            case r'\LeftLabel' || r'\LL':
              _pop();
              final body = _textArgument(t);
              leftLabel = TextGroupNode(body.span, _asRow(body));
              continue;
            case r'\RightLabel' || r'\RL':
              _pop();
              final body = _textArgument(t);
              rightLabel = TextGroupNode(body.span, _asRow(body));
              continue;
            case r'\singleLine':
              rule = ProofRule.single;
            case r'\doubleLine':
              rule = ProofRule.double;
            case r'\noLine':
              rule = ProofRule.none;
            case r'\solidLine':
              ruleStyle = DiagramLine.solid;
            case r'\dashedLine':
              ruleStyle = DiagramLine.dashed;
            case r'\dottedLine':
              ruleStyle = DiagramLine.dotted;
            case r'\alwaysSingleLine':
              defaultRule = ProofRule.single;
            case r'\alwaysDoubleLine':
              defaultRule = ProofRule.double;
            case r'\alwaysNoLine':
              defaultRule = ProofRule.none;
            case r'\alwaysSolidLine':
              defaultStyle = DiagramLine.solid;
            case r'\alwaysDashedLine':
              defaultStyle = DiagramLine.dashed;
            case r'\alwaysDottedLine':
              defaultStyle = DiagramLine.dotted;
            case r'\rootAtTop' || r'\alwaysRootAtTop':
              rootAtTop = true;
            case r'\rootAtBottom' || r'\alwaysRootAtBottom':
              rootAtTop = false;
            case r'\DisplayProof' ||
                r'\DP' ||
                r'\EnableBpAbbreviations' ||
                r'\centerAlignProof' ||
                r'\normalAlignProof' ||
                r'\bottomAlignProof':
              break;
            case r'\kernHyps' || r'\insertBetweenHyps':
              // Spacing adjustments: read and not applied.
              _pop();
              _rawStringArg();
              continue;
            default:
              known = false;
          }
          if (known) {
            _pop();
            continue;
          }
          if (const {r'\\', r'\cr', r'\par'}.contains(t.text)) {
            _pop();
            continue;
          }
        }
        if (LatexParser._isChar(t, '&')) {
          _pop();
          continue;
        }
        // A bussproofs command still being typed (`\Ax` of `\AxiomC`) is
        // incomplete, not undefined.
        if (_typedAtEnd(t) &&
            _proofCommandNames.any(
              (name) => name.length > t.text.length && name.startsWith(t.text),
            )) {
          _pop();
          incomplete = true;
          end = source.text.length;
          break;
        }
        // Anything else has no place in a proof tree: parsed (so its
        // arguments go too) and left out.
        final stray = _parseAtom(const _Stops(cells: true));
        if (stray == null && _peek() == t) _pop();
        if (stray != null && stray is! ErrorNode) {
          _report(
            Diagnostic(
              code: 'unexpectedInProof',
              message: 'Only bussproofs commands belong in a prooftree',
              span: stray.span,
              severity: Severity.warning,
            ),
          );
        }
      }
    } finally {
      _macros.endGroup();
      _setMode(savedMode);
    }
    return ProofTreeNode(
      _spanFrom(begin, end),
      stack,
      rootAtTop: rootAtTop,
      incomplete: incomplete,
    );
  }

  /// The `$…$` argument of `\Axiom`, `\UnaryInf`…: math, split at
  /// `\fCenter` (null before when there is none).
  (MathNode?, MathNode) _centredFormula(Token command) {
    _x.skipRawSpaces();
    final open = _x.peekRaw();
    if (!LatexParser._isChar(open, r'$')) {
      // Not the documented form: one argument, as the C forms take.
      final body = _mathArgument(command);
      return (null, body);
    }
    _x.popRaw();
    const marker = '';
    // bussproofs typesets \fCenter (\relax unless the user defines it, as
    // `\def\fCenter{\ \vdash\ }`) at the end of the left part.
    final own = _macros.hasUserDefinition(r'\fCenter')
        ? _macros[r'\fCenter']
        : null;
    const saved = r'\bp@fCenter';
    _macros.beginGroup();
    try {
      if (own != null) _macros.set(saved, own);
      _macros.set(
        r'\fCenter',
        FunctionMacro(
          (e, call) => [
            if (own != null) Token(TokenKind.controlWord, saved, call.span),
            Token(TokenKind.character, marker, call.span),
          ],
        ),
      );
      const stops = _Stops(island: r'$', stopChar: marker);
      final (first, stop) = _parseRow(stops);
      if (LatexParser._isChar(stop, marker)) {
        _pop();
        final (second, close) = _parseRow(stops);
        if (LatexParser._isChar(close, r'$')) {
          _pop();
        } else {
          _incomplete(r'$', close.span);
        }
        return (first, second);
      }
      if (LatexParser._isChar(stop, r'$')) {
        _pop();
      } else {
        _incomplete(r'$', stop.span);
      }
      return (null, first);
    } finally {
      _macros.endGroup();
    }
  }
}

/// The bussproofs commands that make an inference, and their premise
/// counts.
const Map<String, int> _proofPremises = {
  r'\AxiomC': 0,
  r'\AXC': 0,
  r'\UnaryInfC': 1,
  r'\UIC': 1,
  r'\BinaryInfC': 2,
  r'\BIC': 2,
  r'\TrinaryInfC': 3,
  r'\TIC': 3,
  r'\QuaternaryInfC': 4,
  r'\QuinaryInfC': 5,
  r'\Axiom': 0,
  r'\AX': 0,
  r'\UnaryInf': 1,
  r'\UI': 1,
  r'\BinaryInf': 2,
  r'\BI': 2,
  r'\TrinaryInf': 3,
  r'\TI': 3,
  r'\QuaternaryInf': 4,
  r'\QuinaryInf': 5,
};

/// Every command a prooftree reads, for recognising one still being typed.
const Set<String> _proofCommandNames = {
  r'\AxiomC',
  r'\AXC',
  r'\UnaryInfC',
  r'\UIC',
  r'\BinaryInfC',
  r'\BIC',
  r'\TrinaryInfC',
  r'\TIC',
  r'\QuaternaryInfC',
  r'\QuinaryInfC',
  r'\Axiom',
  r'\AX',
  r'\UnaryInf',
  r'\UI',
  r'\BinaryInf',
  r'\BI',
  r'\TrinaryInf',
  r'\TI',
  r'\QuaternaryInf',
  r'\QuinaryInf',
  r'\LeftLabel',
  r'\LL',
  r'\RightLabel',
  r'\RL',
  r'\singleLine',
  r'\doubleLine',
  r'\noLine',
  r'\solidLine',
  r'\dashedLine',
  r'\dottedLine',
  r'\alwaysSingleLine',
  r'\alwaysDoubleLine',
  r'\alwaysNoLine',
  r'\alwaysSolidLine',
  r'\alwaysDashedLine',
  r'\alwaysDottedLine',
  r'\rootAtTop',
  r'\alwaysRootAtTop',
  r'\rootAtBottom',
  r'\alwaysRootAtBottom',
  r'\DisplayProof',
  r'\DP',
  r'\EnableBpAbbreviations',
  r'\centerAlignProof',
  r'\normalAlignProof',
  r'\bottomAlignProof',
  r'\kernHyps',
  r'\insertBetweenHyps',
};
