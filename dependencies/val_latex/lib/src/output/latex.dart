import '../ast/nodes.dart';
import '../ast/values.dart';
import '../parser/result.dart';
import '../symbols/accents.dart';
import '../symbols/symbols.dart';

/// Writes a parsed formula back as LaTeX.
///
/// The output parses to a formula that lays out the same as the input
/// (same glyphs, same positions); it is not always the same text (spacing
/// is normalised, `x²` becomes `x^{2}`, colours become `#rrggbb`).
///
/// With [ascii], Unicode math characters typed directly (`≤`, `∑`, `α`)
/// are written as their commands (`\le`, `\sum`, `\alpha`), for tools
/// that only read ASCII TeX.
String toLatex(ParseResult result, {bool ascii = false}) {
  final w = _Writer(ascii: ascii);
  final form = result.tagForm;
  if (form != null) {
    w
      ..command(r'\newtagform')
      ..raw('{${form.name}}');
    if (form.format != null) w.optional(form.format!);
    w
      ..group(() => w.textRow(form.left))
      ..group(() => w.textRow(form.right))
      ..command(r'\usetagform')
      ..raw('{${form.name}}');
  }
  w.node(result.root, top: true);
  final tag = result.tag;
  if (tag != null) w._tag(tag);
  if (result.label != null) {
    w
      ..command(r'\label')
      ..raw('{${result.label}}');
  }
  if (result.noNumber) w.command(r'\notag');
  return _trimmed(w.toString());
}

/// [s] without surrounding whitespace, keeping the space of a final
/// control space (`a\ `).
String _trimmed(String s) {
  final t = s.trim();
  final slashes = t.length - t.replaceFirst(RegExp(r'\\+$'), '').length;
  return slashes.isOdd && t.length < s.trimLeft().length ? '$t ' : t;
}

/// Writes one node as LaTeX (see [toLatex]).
String nodeToLatex(MathNode node) =>
    _trimmed((_Writer()..node(node, top: true)).toString());

final class _Writer {
  _Writer({this.ascii = false});

  /// Write Unicode symbols as commands.
  final bool ascii;

  final StringBuffer _b = StringBuffer();

  @override
  String toString() => _b.toString();

  bool get _endsWithControlWord {
    final s = _b.toString();
    final m = RegExp(r'\\[a-zA-Z@]+\*?$').firstMatch(s);
    return m != null;
  }

  /// Appends [text], separating it from a preceding control word when it
  /// starts with a letter.
  void raw(String text) {
    if (text.isEmpty) return;
    final first = text.codeUnitAt(0);
    final letter =
        (first >= 0x41 && first <= 0x5A) ||
        (first >= 0x61 && first <= 0x7A) ||
        first == 0x2A; // a '*' would turn \foo into \foo*
    if (letter && _endsWithControlWord) _b.write(' ');
    _b.write(text);
  }

  void command(String c) => raw(c);

  void group(void Function() body) {
    _b.write('{');
    body();
    _b.write('}');
  }

  void arg(MathNode n) => group(() => node(n, inArg: true));

  /// An optional argument; braced when a `]` in it would end it early.
  void optional(String s) {
    var depth = 0;
    var bare = false;
    for (final c in s.split('')) {
      if (c == '{') depth++;
      if (c == '}') depth--;
      if (c == ']' && depth == 0) bare = true;
    }
    raw(bare ? '[{$s}]' : '[$s]');
  }

  // -------------------------------------------------------------------------

  void node(MathNode n, {bool top = false, bool inArg = false}) {
    switch (n) {
      case RowNode(:final nodes, :final braced):
        // Children that write their own braces.
        final only = nodes.length == 1 ? nodes.single : null;
        final selfGrouping =
            (only is ArrayNode &&
                (only.arrayStretch != null ||
                    only.columnSep != null ||
                    only.jot != null)) ||
            (only is EncloseNode && _frameRegisters(only)) ||
            (only is FracNode && _infix.contains(only.command));
        if (braced && !top && !inArg && !selfGrouping) {
          group(() => nodes.forEach(node));
        } else {
          nodes.forEach(node);
        }
      case SymbolNode():
        _symbol(n);
      case TextNode(:final text):
        // Text outside a text group (a text symbol in math).
        raw(r'\text');
        group(() => raw(_escapeText(text)));
      case SpaceNode():
        _space(n);
      case RuleNode(:final width, :final height, :final shift):
        command(r'\rule');
        if (shift != null) optional('$shift');
        raw('{$width}{$height}');
      case VerbNode(:final text, :final starred):
        final delim = const [
          '|',
          '!',
          '+',
          '/',
          '"',
          "'",
          '=',
        ].firstWhere((d) => !text.contains(d), orElse: () => '|');
        command(starred ? r'\verb*' : r'\verb');
        _b.write('$delim$text$delim');
      case GraphicsNode():
        command(r'\includegraphics');
        final opts = [
          if (n.width != null) 'width=${n.width}',
          if (n.height != null) 'height=${n.height}',
          if (n.totalHeight != null) 'totalheight=${n.totalHeight}',
          if (n.alt != null) 'alt=${n.alt}',
        ];
        if (opts.isNotEmpty) optional(opts.join(','));
        raw('{${n.source}}');
      case FracNode():
        _frac(n);
      case ScriptsNode(base: OpNode(smashLimits: final sides?) && final op):
        command(r'\smashoperator');
        if (sides != 'lr') optional(sides);
        group(
          () => _scripts(
            ScriptsNode(
              n.span,
              base: OpNode(
                op.span,
                op.body,
                isSymbol: op.isSymbol,
                limitsByDefault: op.limitsByDefault,
                limits: op.limits,
                command: op.command,
              ),
              sub: n.sub,
              sup: n.sup,
              preSub: n.preSub,
              preSup: n.preSup,
            ),
          ),
        );
      case ScriptsNode():
        _scripts(n);
      case SqrtNode(:final body, :final index):
        command(r'\sqrt');
        if (index != null) {
          _b.write('[');
          node(index, inArg: true);
          _b.write(']');
        }
        arg(body);
      case OpNode():
        _op(n);
      // empheq's delimiters around its inner box.
      case LeftRightNode() when _empheqParts(n) != null:
        final parts = _empheqParts(n)!;
        _empheq(
          parts.array,
          innerBox: parts.innerBox,
          left: parts.left,
          right: parts.right,
        );
      case LeftRightNode(:final left, :final right, :final body):
        command(r'\left');
        _delim(left);
        node(body, inArg: true);
        command(r'\right');
        _delim(right);
      case MiddleNode(:final delim):
        command(r'\middle');
        _delim(delim);
      case DelimSizeNode(:final delim, :final size, :final atom):
        final base = const ['', r'\big', r'\Big', r'\bigg', r'\Bigg'][size];
        final suffix = switch (atom) {
          AtomType.open => 'l',
          AtomType.close => 'r',
          AtomType.rel => 'm',
          _ => '',
        };
        command('$base$suffix');
        _delim(delim);
      case AccentNode():
        _accent(n);
      case LineNode(:final body, :final over):
        command(over ? r'\overline' : r'\underline');
        arg(body);
      case BraceNode(:final body, :final brace):
        final cmd = braces.entries
            .firstWhere(
              (e) => e.value.$1 == brace,
              orElse: () => const MapEntry(r'\overbrace', ('⏞', true)),
            )
            .key;
        command(cmd);
        arg(body);
      case OverUnderNode():
        _overUnder(n);
      case ExtArrowNode(:final command, :final above, :final below):
        this.command(command);
        if (below != null) {
          _b.write('[');
          node(below, inArg: true);
          _b.write(']');
        }
        group(() {
          if (above != null) node(above, inArg: true);
        });
      case ArrayNode():
        _array(n);
      case CdArrowNode():
        _cdArrow(n);
      case DiagramNode():
        _diagram(n);
      case ProofTreeNode():
        _proofTree(n);
      case MultiRowNode(
        :final count,
        :final position,
        :final width,
        :final move,
        :final body,
      ):
        command(r'\multirow');
        if (position != null) optional(position);
        raw('{$count}{${width ?? '*'}}');
        if (move != null) optional('$move');
        _textArg(body);
      case MultiColumnNode(
        :final count,
        body: SpaceNode(command: r'\hdotsfor', :final width),
      ):
        command(r'\hdotsfor');
        final factor = width?.value ?? 1;
        if (factor != 1) {
          optional(
            factor == factor.roundToDouble() ? '${factor.toInt()}' : '$factor',
          );
        }
        raw('{$count}');
      case MultiColumnNode(:final count, :final columns, :final body):
        // Row-wide directives precede a span; directives inside its argument
        // apply to the merged cell only.
        final rowFills = body is RowNode
            ? body.nodes.whereType<CellColorNode>().where((n) => n.wholeRow)
            : const <CellColorNode>[];
        for (final fill in rowFills) {
          node(fill);
        }
        command(r'\multicolumn');
        raw('{$count}{${columns.map(_column).join()}}');
        if (body is RowNode && rowFills.isNotEmpty) {
          arg(
            RowNode(body.span, [
              for (final child in body.nodes)
                if (child is! CellColorNode || !child.wholeRow) child,
            ]),
          );
        } else {
          arg(body);
        }
      case CellColorNode(:final color, :final target):
        command(
          target == TableColorTarget.spanRow
              ? r'\rowcolor'
              : '\\${target.name}color',
        );
        raw('{${_color(color)}}');
      case StyleNode(cramped: true, :final style, :final body):
        command(r'\cramped');
        if (!n.inheritStyle) {
          optional(switch (style) {
            MathStyle.display => r'\displaystyle',
            MathStyle.text => r'\textstyle',
            MathStyle.script => r'\scriptstyle',
            MathStyle.scriptScript => r'\scriptscriptstyle',
          });
        }
        arg(body);
      case StyleNode(:final style, :final body):
        command(switch (style) {
          MathStyle.display => r'\displaystyle',
          MathStyle.text => r'\textstyle',
          MathStyle.script => r'\scriptstyle',
          MathStyle.scriptScript => r'\scriptscriptstyle',
        });
        _b.write(' ');
        node(body, inArg: true);
      case SizeNode(:final size, :final body):
        command(
          const [
            '',
            r'\tiny',
            r'\sixptsize',
            r'\scriptsize',
            r'\footnotesize',
            r'\small',
            r'\normalsize',
            r'\large',
            r'\Large',
            r'\LARGE',
            r'\huge',
            r'\Huge',
          ][size],
        );
        _b.write(' ');
        node(body, inArg: true);
      case FontNode():
        _font(n);
      case ColorNode(:final color, :final body):
        if (body is RowNode && !body.braced) {
          command(r'\color');
          raw('{${_color(color)}}');
          node(body, inArg: true);
        } else {
          command(r'\textcolor');
          raw('{${_color(color)}}');
          arg(body);
        }
      case TextGroupNode(:final body, :final command):
        this.command(command ?? r'\text');
        group(() => textRow(body));
      case ClassNode(:final atom, :final body):
        command(switch (atom) {
          AtomType.ord => r'\mathord',
          AtomType.op => r'\mathop',
          AtomType.bin => r'\mathbin',
          AtomType.rel => r'\mathrel',
          AtomType.open => r'\mathopen',
          AtomType.close => r'\mathclose',
          AtomType.punct => r'\mathpunct',
          AtomType.inner => r'\mathinner',
        });
        arg(body);
      case MathChoiceNode():
        command(r'\mathchoice');
        arg(n.display);
        arg(n.text);
        arg(n.script);
        arg(n.scriptScript);
      case EncloseNode(:final padding, :final ruleWidth, :final shadowSize)
          when _frameRegisters(n):
        // The lengths were set before the box: set them again, in a group.
        group(() {
          if (padding != null) {
            command(r'\setlength\fboxsep');
            raw('{$padding}');
          }
          if (ruleWidth != null) {
            command(r'\setlength\fboxrule');
            raw('{$ruleWidth}');
          }
          if (shadowSize != null) {
            command(r'\setlength\shadowsize');
            raw('{$shadowSize}');
          }
          _enclose(n);
        });
      case EncloseNode():
        _enclose(n);
      case PhantomNode(:final body, :final keepWidth, :final keepHeight):
        command(
          keepWidth && keepHeight
              ? r'\phantom'
              : (keepWidth ? r'\hphantom' : r'\vphantom'),
        );
        arg(body);
      case SmashNode(:final body, :final height, :final depth):
        command(r'\smash');
        if (!(height && depth)) optional(height ? 't' : 'b');
        arg(body);
      case LapNode(:final body, :final side, :final command):
        final math = body is! TextGroupNode;
        final letter = switch (side) {
          'left' => 'l',
          'right' => 'r',
          _ => 'c',
        };
        this.command(
          command ?? (math ? '\\math${letter}lap' : '\\${letter}lap'),
        );
        if (body is TextGroupNode && !math) {
          group(() => textRow(body.body));
        } else {
          arg(body);
        }
      case ReflectNode(:final body, :final command):
        this.command(command);
        if (body is TextGroupNode && command == r'\reflectbox') {
          group(() => textRow(body.body));
        } else {
          arg(body);
        }
      case RaiseNode(:final body):
        final lift = _lift(n);
        if (body is TextGroupNode) {
          command(r'\raisebox');
          raw('{$lift}');
          group(() => textRow(body.body));
        } else {
          command(r'\raisebox');
          raw('{$lift}');
          group(() {
            raw(r'$');
            node(body, inArg: true);
            raw(r'$');
          });
        }
      case VCenterNode(:final body):
        command(r'\vcenter');
        arg(body);
      case TagNode(:final body, :final starred):
        command(starred ? r'\tag*' : r'\tag');
        group(() => textRow(body));
      case RefNode(:final name, :final parenthesized):
        command(parenthesized ? r'\eqref' : r'\ref');
        raw('{$name}');
      case LinkNode(:final url, :final body):
        command(r'\href');
        raw('{${_escapeUrl(url)}}');
        arg(body);
      case HtmlNode(:final attribute, :final value, :final body):
        command(switch (attribute) {
          'class' => r'\htmlClass',
          'id' => r'\htmlId',
          'style' => r'\htmlStyle',
          _ => r'\htmlData',
        });
        raw('{$value}');
        arg(body);
      case LineBreakNode(:final gap, command: final c):
        if (c != null) {
          command(c);
        } else {
          raw(r'\\');
          if (gap != null) _b.write('[$gap]');
        }
        _b.write(' ');
      case BreakNode(:final penalty, :final command):
        switch (command) {
          case r'\allowbreak' || r'\nobreak' || r'\*':
            this.command(command!);
          case r'\linebreak' || r'\nolinebreak':
            this.command(command!);
            final level = const {0: 0, 51: 1, 151: 2, 301: 3}[penalty.abs()];
            if (level != null) optional('$level');
          default:
            this.command(r'\penalty');
            raw('$penalty ');
        }
      case ErrorNode(:final raw):
        this.raw(raw);
        _b.write(' ');
      case IncompleteNode(:final partial):
        raw(partial);
    }
  }

  /// Text-mode content of a text group.
  void textRow(RowNode row) {
    for (final n in row.nodes) {
      switch (n) {
        case TextNode(:final text):
          raw(_escapeText(text));
        case RowNode(:final braced, :final nodes):
          // \boldmath and \unboldmath write their own group.
          final selfGrouping =
              nodes.length == 1 &&
              nodes.single is FontNode &&
              const {
                'boldsymbol',
                'mathnormal',
              }.contains((nodes.single as FontNode).font);
          if (braced && !selfGrouping) {
            group(() => textRow(n));
          } else if (braced) {
            textRow(n);
          } else {
            raw(r'$');
            nodes.forEach(node);
            raw(r'$');
          }
        // \boldmath, \unboldmath in text: switches for the math after.
        case FontNode(font: 'boldsymbol' || 'mathnormal', :final body):
          group(() {
            command(n.font == 'boldsymbol' ? r'\boldmath' : r'\unboldmath');
            _b.write(' ');
            if (body is RowNode) {
              textRow(body);
            } else {
              node(body, inArg: true);
            }
          });
        case FontNode(:final font, :final body):
          final cmd = _textFontCommand(font);
          command(cmd);
          group(() {
            if (body is RowNode) {
              textRow(body);
            } else if (body is TextGroupNode) {
              textRow(body.body);
            } else {
              node(body, inArg: true);
            }
          });
        case SpaceNode():
          _space(n);
        // \llap, \rlap, \clap in text (as \makebox builds them): their
        // body is text too.
        case LapNode(:final body, :final side, :final command)
            when body is RowNode:
          final letter = switch (side) {
            'left' => 'l',
            'right' => 'r',
            _ => 'c',
          };
          this.command(command ?? '\\${letter}lap');
          group(() => textRow(body));
        // \reflectbox in text: its body is text too.
        case ReflectNode(:final body, :final command) when body is RowNode:
          this.command(command);
          group(() => textRow(body));
        default:
          node(n);
      }
    }
  }

  static String _textFontCommand(String font) => switch (font) {
    'mathrm' || 'textrm' => r'\textrm',
    'mathsf' || 'textsf' => r'\textsf',
    'mathtt' || 'texttt' => r'\texttt',
    'mathbf' || 'textbf' => r'\textbf',
    'mathit' || 'textit' => r'\textit',
    'textsl' => r'\textsl',
    'emph' => r'\emph',
    _ => '\\$font',
  };

  // -------------------------------------------------------------------------

  void _symbol(SymbolNode n) {
    final c = n.command;
    if (c == "'") {
      _b.write("'");
      return;
    }
    if (c != null) {
      command(c);
      return;
    }
    // Literals that the parser replaced.
    final back = switch (n.text) {
      '−' => '-',
      '∗' => '*',
      _ => n.text,
    };
    switch (back) {
      case '{' || '}' || '#' || r'$' || '%' || '&' || '_' || '^' || '~':
        raw('\\$back');
      case r'\':
        command(r'\backslash');
      default:
        // A typed √, ∛ or ∜ takes the next atom as its radicand; their
        // commands (\surd, \cuberoot, \fourthroot) do not, so they stay
        // characters.
        final named =
            ascii &&
                !const {'√', '∛', '∜'}.contains(back) &&
                back.runes.any((r) => r > 0x7E)
            ? _commandFor(back, n.atom, n.variant)
            : null;
        named == null ? raw(back) : command(named);
    }
  }

  static final Map<(String, AtomType, bool), String> _commands = () {
    final m = <(String, AtomType, bool), String>{};
    mathSymbols.forEach((command, info) {
      final key = (info.text, info.atom, info.variant);
      final existing = m[key];
      // The shortest name wins (`\le` over `\leq`); LaTeX's own names win
      // over unicode-math's.
      final core = coreMathSymbols.containsKey(command);
      if (existing == null ||
          (core && !coreMathSymbols.containsKey(existing)) ||
          (core == coreMathSymbols.containsKey(existing) &&
              command.length < existing.length)) {
        m[key] = command;
      }
    });
    return m;
  }();

  static String? _commandFor(String text, AtomType atom, bool variant) =>
      _commands[(text, atom, variant)];

  void _space(SpaceNode n) {
    switch (n.spaceKind) {
      case SpaceKind.interword:
        raw(r'\ ');
      case SpaceKind.nonBreaking:
        raw('~');
      case SpaceKind.fixed when n.command == r'\vspace':
        command(r'\vspace');
        raw('{${n.width ?? Dimension.zero}}');
      case SpaceKind.fixed
          when n.command == r'\leftroot' || n.command == r'\uproot':
        command(n.command!);
        raw('{${n.width?.value.round() ?? 0}}');
      case SpaceKind.fixed:
        final c = n.command;
        if (c != null &&
            c != r'\hspace' &&
            c != r'\kern' &&
            c != r'\mkern' &&
            c != r'\mskip' &&
            c != r'\hskip') {
          command(c);
          return;
        }
        final w = n.width ?? Dimension.zero;
        if (c == r'\mkern' || c == r'\mskip' || w.unit == LengthUnit.mu) {
          command(r'\mkern');
          raw('$w ');
        } else {
          command(r'\hspace');
          raw('{$w}');
        }
    }
  }

  static const _infix = {
    r'\over',
    r'\atop',
    r'\choose',
    r'\brace',
    r'\brack',
    r'\above',
  };

  void _frac(FracNode n) {
    final cmd = n.command;
    switch (cmd) {
      case r'\over' ||
          r'\atop' ||
          r'\choose' ||
          r'\brace' ||
          r'\brack' ||
          r'\above':
        group(() {
          node(n.numerator, inArg: true);
          command(cmd!);
          if (cmd == r'\above') raw('{${n.barThickness ?? Dimension.zero}}');
          _b.write(' ');
          node(n.denominator, inArg: true);
        });
        return;
      case r'\cfrac':
        command(r'\cfrac');
        if (n.numeratorAlign != null) optional(n.numeratorAlign!);
        arg(n.numerator);
        arg(n.denominator);
        return;
      case r'\frac' ||
          r'\dfrac' ||
          r'\tfrac' ||
          r'\binom' ||
          r'\dbinom' ||
          r'\tbinom':
        command(cmd!);
        arg(n.numerator);
        arg(n.denominator);
        return;
    }
    // \genfrac or anything else: spell out every property.
    command(r'\genfrac');
    raw('{${n.leftDelim == null ? '' : _delimText(n.leftDelim!)}}');
    raw('{${n.rightDelim == null ? '' : _delimText(n.rightDelim!)}}');
    raw('{${n.hasBar ? (n.barThickness?.toString() ?? '') : '0pt'}}');
    raw(
      '{${switch (n.style) {
        MathStyle.display => '0',
        MathStyle.text => '1',
        MathStyle.script => '2',
        MathStyle.scriptScript => '3',
        null => '',
      }}}',
    );
    arg(n.numerator);
    arg(n.denominator);
  }

  void _scripts(ScriptsNode n) {
    final base = n.base;
    if (n.preSub != null || n.preSup != null) {
      if (n.sub == null && n.sup == null && base is! OpNode) {
        command(r'\prescript');
        group(() {
          if (n.preSup != null) node(n.preSup!, inArg: true);
        });
        group(() {
          if (n.preSub != null) node(n.preSub!, inArg: true);
        });
        if (base != null) arg(base);
        return;
      }
      command(r'\sideset');
      group(() {
        if (n.preSub != null) {
          _b.write('_');
          arg(n.preSub!);
        }
        if (n.preSup != null) {
          _b.write('^');
          arg(n.preSup!);
        }
      });
      group(() {
        if (n.sub != null) {
          _b.write('_');
          arg(n.sub!);
        }
        if (n.sup != null) {
          _b.write('^');
          arg(n.sup!);
        }
      });
      if (base is OpNode) {
        // \sideset forces limits beside; write the bare operator.
        command(base.command ?? '');
        if (base.command == null) node(base.body, inArg: true);
      } else if (base != null) {
        node(base);
      }
      return;
    }
    if (base == null) {
      raw('{}');
    } else if (base is ScriptsNode ||
        base is FracNode && base.command == r'\over') {
      group(() => node(base, inArg: true));
    } else {
      node(base);
    }
    var sup = n.sup;
    if (sup is RowNode &&
        !sup.braced &&
        sup.nodes.isNotEmpty &&
        sup.nodes.first is SymbolNode &&
        (sup.nodes.first as SymbolNode).command == "'") {
      var rest = sup.nodes;
      while (rest.isNotEmpty &&
          rest.first is SymbolNode &&
          (rest.first as SymbolNode).command == "'") {
        _b.write("'");
        rest = rest.sublist(1);
      }
      sup = rest.isEmpty ? null : RowNode(sup.span, rest);
    }
    if (n.sub != null) {
      _b.write('_');
      arg(n.sub!);
    }
    if (sup != null) {
      _b.write('^');
      arg(sup);
    }
  }

  void _op(OpNode n) {
    final c = n.command;
    if (c == r'\operatorname' || c == r'\operatornamewithlimits') {
      command(n.limitsByDefault ? r'\operatorname*' : r'\operatorname');
      arg(n.body);
    } else if (c == r'\mathop') {
      command(r'\mathop');
      arg(n.body);
    } else if (c != null) {
      command(c);
    } else {
      node(n.body);
    }
    switch (n.limits) {
      case LimitsMode.limits:
        command(r'\limits');
      case LimitsMode.noLimits:
        command(r'\nolimits');
      case LimitsMode.displayLimits:
        command(r'\displaylimits');
      case LimitsMode.auto:
        break;
    }
  }

  void _accent(AccentNode n) {
    final c =
        n.command ??
        accents.entries
            .where(
              (e) =>
                  e.value.accent == n.accent &&
                  e.value.stretchy == n.stretchy &&
                  e.value.under == n.under &&
                  e.value.math,
            )
            .map((e) => e.key)
            .firstOrNull;
    if (c == null) {
      // A combining mark on a letter (x̂): write it back as typed.
      node(n.base);
      return;
    }
    if (n.skew != 0) {
      command(r'\skew');
      final s = n.skew;
      raw('{${s == s.roundToDouble() ? s.round() : s}}');
      group(() => command(c));
      arg(n.base);
      return;
    }
    command(c);
    arg(n.base);
  }

  void _overUnder(OverUnderNode n) {
    final over = n.over, under = n.under;
    if (n.atom == AtomType.rel && over != null && under == null) {
      command(r'\stackrel');
      arg(over);
      arg(n.base);
      return;
    }
    if (over != null) {
      command(r'\overset');
      arg(over);
      if (under != null) {
        group(() {
          command(r'\underset');
          arg(under);
          arg(n.base);
        });
      } else {
        arg(n.base);
      }
      return;
    }
    command(r'\underset');
    arg(under!);
    arg(n.base);
  }

  static bool _frameRegisters(EncloseNode n) =>
      n.command != r'\bbox' &&
      (n.padding != null || n.ruleWidth != null || n.shadowSize != null);

  void _enclose(EncloseNode n) {
    final c = n.command;
    if (c == r'\ooalign') {
      final lines = <MathNode>[];
      MathNode m = n;
      while (m is EncloseNode && m.command == r'\ooalign') {
        lines.insert(0, m.target!);
        m = m.body;
      }
      lines.insert(0, m);
      command(r'\ooalign');
      group(() {
        for (final (i, line) in lines.indexed) {
          if (i > 0) raw(r'\cr ');
          // Its lines are text, as \oalign's.
          _textCell(line);
        }
      });
      return;
    }
    // empheq's box around an alignment.
    if (c == null && _empheqParts(n.body) != null) {
      final parts = _empheqParts(n.body)!;
      _empheq(
        parts.array,
        box: _empheqBox(n),
        innerBox: parts.innerBox,
        before: parts.before,
        after: parts.after,
        left: parts.left,
        right: parts.right,
      );
      return;
    }
    if (c == r'\colorbox' && n.background != null) {
      command(c!);
      raw('{${_color(n.background!)}}');
      _textArg(n.body);
      return;
    }
    if (c == r'\fcolorbox') {
      command(c!);
      raw('{${_color(n.borderColor ?? const LatexColor(0xFF000000))}}');
      raw('{${_color(n.background ?? const LatexColor(0xFFFFFFFF))}}');
      _textArg(n.body);
      return;
    }
    if (c == r'\cancelto') {
      command(c!);
      arg(n.target!);
      arg(n.body);
      return;
    }
    if (c == r'\centerOver') {
      command(c!);
      arg(n.body);
      arg(n.target!);
      return;
    }
    if (c == r'\bbox') {
      command(c!);
      final options = [
        if (n.padding != null) n.padding.toString(),
        if (n.background != null) _color(n.background!),
        if (n.notations.contains('box'))
          'border:${n.ruleWidth == null ? '' : '${n.ruleWidth} '}solid ${_color(n.borderColor ?? const LatexColor(0xFF000000))}',
      ];
      if (options.isNotEmpty) raw('[${options.join(',')}]');
      arg(n.body);
      return;
    }
    if (c == r'\boxed') {
      command(c!);
      final body = n.body;
      arg(body is StyleNode ? body.body : body);
      return;
    }
    if (c == r'\fbox' ||
        c == r'\textcircled' ||
        c == r'\shadowbox' ||
        c == r'\doublebox') {
      command(c!);
      _textArg(n.body);
      return;
    }
    if (c != null && c != r'\enclose') {
      command(c);
      arg(n.body);
      return;
    }
    command(r'\enclose');
    raw('{${(n.notations.toList()..sort()).join(',')}}');
    arg(n.body);
  }

  void _textArg(MathNode body) {
    if (body is TextGroupNode) {
      group(() => textRow(body.body));
    } else if (body is RowNode) {
      group(() => textRow(body));
    } else {
      arg(body);
    }
  }

  void _font(FontNode n) {
    final body = n.body;
    // \textbf{…} and friends: the font wraps its text group.
    if (body is TextGroupNode && body.command == '\\${n.font}') {
      node(body);
      return;
    }
    if (body is RowNode && !body.braced) {
      // A switch (\bf) applying to the rest of the group.
      final sw = const {
        'mathrm': r'\rm',
        'mathsf': r'\sf',
        'mathtt': r'\tt',
        'mathbf': r'\bf',
        'mathit': r'\it',
        'mathcal': r'\cal',
        'textrm': r'\rmfamily',
        'textsf': r'\sffamily',
        'texttt': r'\ttfamily',
        'textbf': r'\bfseries',
        'textmd': r'\mdseries',
        'textit': r'\itshape',
        'textsl': r'\slshape',
        'textup': r'\upshape',
        'textsc': r'\scshape',
        'textnormal': r'\normalfont',
        'emph': r'\em',
      }[n.font];
      if (sw != null) {
        command(sw);
        _b.write(' ');
        node(body, inArg: true);
        return;
      }
    }
    command('\\${n.font}');
    arg(body);
  }

  void _array(ArrayNode n) {
    final colsep = n.columnSep, jot = n.jot;
    if (colsep != null || jot != null) {
      // Lengths set before the array: set again, in a group.
      group(() {
        if (colsep != null) {
          command(
            _textTables.contains(n.environment)
                ? r'\setlength\tabcolsep'
                : r'\setlength\arraycolsep',
          );
          raw('{$colsep}');
        }
        if (jot != null) {
          command(r'\setlength\jot');
          raw('{$jot}');
        }
        _array(
          ArrayNode(
            n.span,
            n.environment,
            n.arrayKind,
            n.rows,
            columns: n.columns,
            linesBelow: n.linesBelow,
            leftDelim: n.leftDelim,
            rightDelim: n.rightDelim,
            style: n.style,
            arrayStretch: n.arrayStretch,
            incomplete: n.incomplete,
            container: n.container,
            position: n.position,
          ),
        );
      });
      return;
    }
    final stretch = n.arrayStretch;
    if (stretch != null) {
      // \arraystretch is a macro read when the array is built: scope it.
      group(() {
        command(r'\def\arraystretch');
        raw('{$stretch}');
        _arrayBody(n);
      });
      return;
    }
    _arrayBody(n);
  }

  void _arrayBody(ArrayNode n) {
    final container = n.container;
    if (container != null) {
      command(r'\begin');
      raw('{$container}');
      _b.write(' ');
      _arrayBody(
        ArrayNode(
          n.span,
          n.environment,
          n.arrayKind,
          n.rows,
          columns: n.columns,
          linesBelow: n.linesBelow,
          leftDelim: n.leftDelim,
          rightDelim: n.rightDelim,
          style: n.style,
          arrayStretch: n.arrayStretch,
          incomplete: n.incomplete,
          position: n.position,
        ),
      );
      command(r'\end');
      raw('{$container}');
      return;
    }
    if (n.environment == r'\substack') {
      command(r'\substack');
      group(() => _rows(n));
      return;
    }
    if (n.environment.startsWith(r'\')) {
      _plainArray(n);
      return;
    }
    if (n.environment == 'minipage') {
      command(r'\begin');
      raw('{minipage}');
      if (n.position != null) raw('[${n.position}]');
      final w = n.columns.whereType<AlignColumn>().firstOrNull?.width;
      raw('{${w ?? '10em'}}');
      _b.write(' ');
      for (final (i, row) in n.rows.indexed) {
        if (i > 0) raw(r' \\ ');
        if (row.cells.isNotEmpty) _textCell(row.cells.first);
      }
      command(r'\end');
      raw('{minipage}');
      return;
    }
    if (const {'itemize', 'enumerate', 'description'}.contains(n.environment)) {
      _list(n);
      return;
    }
    if (n.environment == 'proof') {
      _proof(n);
      return;
    }
    // Delimiters around an alignment come from empheq.
    if ((n.leftDelim != null || n.rightDelim != null) && _isAlignment(n)) {
      _empheq(n);
      return;
    }
    command(r'\begin');
    raw('{${n.environment}}');
    if (n.position != null) raw('[${n.position}]');
    final env = n.environment;
    if (env == 'multlined') {
      final w = n.columns.whereType<AlignColumn>().firstOrNull?.width;
      if (w != null) raw('[c][$w]');
    }
    // The left-hand side was written before the environment.
    if (env == 'numcases' || env == 'subnumcases') raw('{}');
    // Every environment of the array kind takes its column specification
    // (array, darray, subarray, crampedsubarray, tabular…).
    if (n.arrayKind == ArrayKind.array) {
      raw('{${n.columns.map(_column).join()}}');
    } else if (env.startsWith('alignedat') ||
        env.startsWith('alignat') ||
        env.startsWith('xalignat') ||
        env == 'xxalignat') {
      final cols = n.rows.fold(
        0,
        (m, r) => r.cells.length > m ? r.cells.length : m,
      );
      raw('{${(cols + 1) ~/ 2}}');
    } else if (env.endsWith('*') &&
        n.columns.length == 1 &&
        n.arrayKind == ArrayKind.matrix) {
      optional(n.columns.single.toString());
    }
    _b.write(' ');
    _rows(n);
    command(r'\end');
    raw('{$env}');
  }

  /// `\tag{…}`, `\tag*{…}`, or plain TeX's `\eqno`/`\leqno` and math.
  void _tag(TagNode tag) {
    final island = tag.body.nodes.length == 1 ? tag.body.nodes.single : null;
    if (tag.left && island is RowNode && !island.braced) {
      command(r'\leqno');
      _b.write(' ');
      node(RowNode(island.span, island.nodes), inArg: true);
      return;
    }
    command(
      tag.left
          ? r'\leqno\text'
          : tag.starred
          ? r'\tag*'
          : r'\tag',
    );
    group(() => textRow(tag.body));
  }

  static const _textTables = {
    'tabular', 'tabular*', 'tabularx', 'longtable', 'center', 'minipage', //
    'flushleft', 'flushright',
  };

  /// A text cell's content, without the text group the parser wrapped it in.
  void _textCell(MathNode cell) {
    if (cell case RowNode(nodes: [TextGroupNode(:final body)])) {
      textRow(body);
    } else {
      node(cell, inArg: true);
    }
  }

  /// plain TeX's alignments and boxes: `\matrix{a&b\cr c&d}`,
  /// `\hbox to 3em{…}`, `\vbox{\hbox{…}…}`.
  void _plainArray(ArrayNode n) {
    final env = n.environment;
    command(env);
    switch (env) {
      case r'\hbox':
        final w = n.columns.whereType<AlignColumn>().firstOrNull?.width;
        raw(' to $w');
        group(() {
          if (n.rows.isNotEmpty && n.rows.first.cells.isNotEmpty) {
            _textCell(n.rows.first.cells.first);
          }
        });
        return;
      case r'\vbox' || r'\vtop':
        group(() {
          for (final row in n.rows) {
            if (row.cells.isEmpty) continue;
            command(r'\hbox');
            group(() => _textCell(row.cells.first));
          }
        });
        return;
    }
    group(() {
      for (var r = 0; r < n.rows.length; r++) {
        final row = n.rows[r];
        for (final line in row.linesAbove) {
          raw(_hline(line));
          _b.write(' ');
        }
        for (var c = 0; c < row.cells.length; c++) {
          if (c > 0) raw(' & ');
          // \oalign's and \ooalign's cells and \cases's second column
          // are text.
          if (env == r'\oalign' ||
              env == r'\ooalign' ||
              (env == r'\cases' && c == 1)) {
            _textCell(row.cells[c]);
          } else {
            node(row.cells[c], inArg: true);
          }
        }
        // \eqalignno's number: the third column.
        final tag = row.tag;
        if (tag != null) {
          raw(' & ');
          final body = tag.body.nodes.length == 1
              ? tag.body.nodes.single
              : null;
          node(
            body is RowNode ? RowNode(body.span, body.nodes) : tag.body,
            inArg: true,
          );
        }
        if (r < n.rows.length - 1) raw(r' \cr ');
      }
      if (n.linesBelow.isNotEmpty) {
        raw(r' \cr ');
        for (final line in n.linesBelow) {
          raw(_hline(line));
          _b.write(' ');
        }
      }
    });
  }

  /// A \raisebox lift, with the box's own dimensions when it has them.
  static String _lift(RaiseNode n) {
    if (n.byHeight == 0 && n.byDepth == 0 && n.byWidth == 0) {
      return '${n.shift}';
    }
    String num(double v) => v == v.roundToDouble() ? '${v.toInt()}' : '$v';
    final parts = [
      if (n.shift.value != 0) '${n.shift}',
      if (n.byHeight != 0) '${num(n.byHeight)}\\height',
      if (n.byDepth != 0) '${num(n.byDepth)}\\depth',
      if (n.byWidth != 0) '${num(n.byWidth)}\\width',
    ];
    if (parts.length == 1) return parts.single;
    return '\\dimexpr ${parts.join(' + ')}\\relax';
  }

  /// amsthm's proof: the title only when typed, the text without the
  /// heading and box the parser added (empty source spans).
  void _proof(ArrayNode n) {
    command(r'\begin');
    raw('{proof}');
    final cell = n.rows.isEmpty ? null : n.rows.first.cells.firstOrNull;
    if (cell case RowNode(
      nodes: [TextGroupNode(body: RowNode(:final nodes))],
    )) {
      var parts = nodes;
      if (parts case [FontNode(body: TextGroupNode(body: final title)), ...]) {
        if (title.span.start != title.span.end) {
          _b.write('[');
          textRow(title);
          _b.write(']');
        }
        parts = parts.sublist(1);
      }
      parts = [
        for (final p in parts)
          if (!(p is TextNode && p.span.start == p.span.end)) p,
      ];
      _b.write(' ');
      textRow(RowNode(n.span, parts));
    }
    command(r'\end');
    raw('{proof}');
  }

  static bool _isAlignment(ArrayNode n) =>
      n.arrayKind == ArrayKind.aligned ||
      n.arrayKind == ArrayKind.gathered ||
      n.arrayKind == ArrayKind.equation;

  /// The box option of an empheq frame.
  String _empheqBox(EncloseNode n) {
    final bg = n.background, border = n.borderColor;
    return bg != null && n.notations.contains('box')
        ? '{\\fcolorbox{${_color(border ?? const LatexColor(0xFF000000))}}'
              '{${_color(bg)}}}'
        : bg != null
        ? '{\\colorbox{${_color(bg)}}}'
        : n.notations.contains('roundedbox')
        ? r'\ovalbox'
        : r'\fbox';
  }

  /// What the parser made of an empheq inside its outer box (if any):
  /// material, delimiters, an inner box, the alignment. Null when [n] is
  /// not one.
  ({
    ArrayNode array,
    String? innerBox,
    List<MathNode> before,
    List<MathNode> after,
    String? left,
    String? right,
  })?
  _empheqParts(MathNode n) {
    var before = const <MathNode>[], after = const <MathNode>[];
    var core = n;
    if (n is RowNode && !n.braced) {
      final i = n.nodes.indexWhere((c) => _empheqParts(c) != null);
      if (i < 0 || n.nodes.length > 3) return null;
      before = n.nodes.sublist(0, i);
      after = n.nodes.sublist(i + 1);
      if (before.length > 1 || after.length > 1) return null;
      core = n.nodes[i];
    }
    if (core is ArrayNode && _isAlignment(core)) {
      return (
        array: core,
        innerBox: null,
        before: before,
        after: after,
        left: core.leftDelim,
        right: core.rightDelim,
      );
    }
    String? delim(String d) => d == '.' ? null : d;
    var left = '.', right = '.';
    if (core case LeftRightNode(body: RowNode(nodes: [final only]))) {
      left = core.left;
      right = core.right;
      core = only;
    }
    if (core case EncloseNode(
      command: null,
      body: final ArrayNode array,
    ) when _isAlignment(array) && array.leftDelim == null) {
      return (
        array: array,
        innerBox: _empheqBox(core),
        before: before,
        after: after,
        left: delim(left),
        right: delim(right),
      );
    }
    return null;
  }

  /// empheq around [n]: its delimiters, material and boxes.
  void _empheq(
    ArrayNode n, {
    String? box,
    String? innerBox,
    List<MathNode> before = const [],
    List<MathNode> after = const [],
    String? left,
    String? right,
  }) {
    String? name(String? d) => switch (d) {
      '{' || '}' => 'brace',
      '[' || ']' => 'brack',
      '(' || ')' => 'paren',
      '∣' => 'vert',
      '∥' => 'Vert',
      '⟨' || '⟩' => 'angle',
      '⌊' || '⌋' => 'floor',
      '⌈' || '⌉' => 'ceil',
      _ => null,
    };
    String material(List<MathNode> nodes) {
      final w = _Writer(ascii: ascii);
      for (final m in nodes) {
        w.node(m, inArg: true);
      }
      return w.toString().trim();
    }

    final l = name(left ?? n.leftDelim);
    final r = name(right ?? n.rightDelim);
    String side(String material, String? delim) =>
        switch ((material.isEmpty, delim)) {
          (true, null) => '',
          (true, final d?) => d,
          (false, null) => '{$material}',
          (false, final d?) => '{$material$d}',
        };
    final leftSide = side(material(before), l == null ? null : '\\empheql$l');
    final rightSide = r == null
        ? side(material(after), null)
        : (after.isEmpty ? '\\empheqr$r' : '{\\empheqr$r ${material(after)}}');
    command(r'\begin');
    raw('{empheq}');
    optional(
      [
        if (box != null) 'box=$box',
        if (innerBox != null) 'innerbox=$innerBox',
        if (leftSide.isNotEmpty) 'left=$leftSide',
        if (rightSide.isNotEmpty) 'right=$rightSide',
      ].join(', '),
    );
    final env = n.environment;
    if (env.startsWith('alignat') || env.startsWith('xalignat')) {
      // {alignat=2}: the number of column pairs.
      final cols = n.rows.fold(
        0,
        (m, r) => r.cells.length > m ? r.cells.length : m,
      );
      raw('{$env=${(cols + 1) ~/ 2}}');
    } else {
      raw('{$env}');
    }
    _b.write(' ');
    _rows(n);
    command(r'\end');
    raw('{empheq}');
  }

  /// A list: `\item[label] text` per row; labels the parser made (empty
  /// source span) are left to LaTeX.
  void _list(ArrayNode n) {
    RowNode? text(MathNode cell) {
      var c = cell is RowNode && cell.nodes.length == 1
          ? cell.nodes.single
          : cell;
      if (c is FontNode) c = c.body;
      return c is TextGroupNode ? c.body : (c is RowNode ? c : null);
    }

    command(r'\begin');
    raw('{${n.environment}}');
    for (final row in n.rows) {
      // A row with no label continues the item before it (after a nested
      // list).
      if (row.cells case [RowNode(nodes: []), final rest]) {
        final body = text(rest);
        _b.write(' ');
        if (body != null) textRow(body);
        continue;
      }
      command(r'\item');
      final label = row.cells.isNotEmpty ? text(row.cells.first) : null;
      final generated =
          label != null &&
          label.nodes.length == 1 &&
          label.nodes.single is TextNode &&
          label.span.start == label.span.end;
      if (label != null && !generated) {
        _b.write('[');
        textRow(label);
        _b.write(']');
      }
      _b.write(' ');
      final body = row.cells.length > 1 ? text(row.cells[1]) : null;
      if (body != null) textRow(body);
    }
    command(r'\end');
    raw('{${n.environment}}');
  }

  String _column(ColumnSpec c) => switch (c) {
    // The cells already hold what `>{…}` and `<{…}` put in them; only a
    // math column's `$…$` is kept, as its cells are written as math.
    AlignColumn(:final isMathColumn) when !isMathColumn => AlignColumn(
      c.align,
      width: c.width,
    ).toString(),
    SpacerColumn(:final content) =>
      '@{${(_Writer()..node(content, inArg: true)).toString()}}',
    _ => c.toString(),
  };

  void _rows(ArrayNode n) {
    final numberedEnv =
        !n.environment.endsWith('*') &&
        const {
          'align',
          'alignat',
          'gather',
          'equation',
          'eqnarray',
          'flalign',
        }.contains(n.environment);
    for (var r = 0; r < n.rows.length; r++) {
      final row = n.rows[r];
      for (final line in row.linesAbove) {
        raw(_hline(line));
        _b.write(' ');
      }
      for (var c = 0; c < row.cells.length; c++) {
        // CD rows have no &: cells and @-arrows follow each other (two
        // cells in a row were separated by one).
        if (c > 0) {
          raw(
            n.arrayKind == ArrayKind.cd &&
                    (row.cells[c] is CdArrowNode ||
                        row.cells[c - 1] is CdArrowNode)
                ? ' '
                : ' & ',
          );
        }
        // Cells of text environments (tabular, center…) are text.
        if (_textTables.contains(n.environment)) {
          _textCell(row.cells[c]);
        } else {
          node(row.cells[c], inArg: true);
        }
      }
      if (row.tag != null) _tag(row.tag!);
      if (row.label != null) {
        command(r'\label');
        raw('{${row.label}}');
      }
      // \intertext sits between rows: no \notag, and no \\ after it.
      final cell = row.cells.length == 1 ? row.cells.single : null;
      if (cell case RowNode(
        nodes: [TextGroupNode(command: r'\intertext' || r'\shortintertext')],
      )) {
        _b.write(' ');
        continue;
      }
      if (numberedEnv && !row.numbered && row.tag == null) command(r'\notag');
      if (r < n.rows.length - 1) {
        raw(r' \\');
        if (row.gap != null) _b.write('[${row.gap}]');
        _b.write(' ');
      }
    }
    if (n.linesBelow.isNotEmpty) {
      raw(r' \\ ');
      for (final line in n.linesBelow) {
        raw(_hline(line));
        _b.write(' ');
      }
    }
  }

  static String _hline(HLine l) {
    final command = l.command;
    if (command == null && l.thickness == 0) {
      // \noalign{\vskip…}: space between rows.
      return '\\noalign{\\vskip${l.spaceAbove}em}';
    }
    if (command != null) {
      return l.fromColumn == null
          ? command
          : '$command{${l.fromColumn}-${l.toColumn}}';
    }
    if (l.fromColumn != null) return '\\cline{${l.fromColumn}-${l.toColumn}}';
    return l.style == LineStyle.solid ? r'\hline' : r'\hdashline';
  }

  void _cdArrow(CdArrowNode n) {
    switch (n.direction) {
      case 'equals':
        raw('@=');
      case 'vequals':
        raw('@|');
      case 'none':
        raw('@.');
      default:
        final c = const {
          'right': '>',
          'left': '<',
          'up': 'A',
          'down': 'V',
        }[n.direction]!;
        _b.write('@$c');
        if (n.first != null) node(n.first!, inArg: true);
        _b.write(c);
        if (n.second != null) node(n.second!, inArg: true);
        _b.write(c);
    }
  }

  void _delim(String d) {
    final t = _delimText(d);
    raw(t);
  }

  static String _delimText(String d) {
    const commands = {
      '{': r'\{',
      '}': r'\}',
      '⟨': r'\langle',
      '⟩': r'\rangle',
      '∣': '|',
      '∥': r'\|',
      r'\': r'\backslash',
      '⌊': r'\lfloor',
      '⌋': r'\rfloor',
      '⌈': r'\lceil',
      '⌉': r'\rceil',
      '⟦': r'\llbracket',
      '⟧': r'\rrbracket',
      '⟮': r'\lgroup',
      '⟯': r'\rgroup',
      '⎰': r'\lmoustache',
      '⎱': r'\rmoustache',
      '⦃': r'\lBrace',
      '⦄': r'\rBrace',
      '⌜': r'\ulcorner',
      '⌝': r'\urcorner',
      '⌞': r'\llcorner',
      '⌟': r'\lrcorner',
      '↑': r'\uparrow',
      '↓': r'\downarrow',
      '↕': r'\updownarrow',
      '⇑': r'\Uparrow',
      '⇓': r'\Downarrow',
      '⇕': r'\Updownarrow',
      '⎪': r'\bracevert',
    };
    return commands[d] ?? d;
  }

  static String _color(LatexColor c) => c.toString();

  static String _escapeText(String s) => s
      .replaceAll(r'\', r'\textbackslash ')
      .replaceAll('{', r'\{')
      .replaceAll('}', r'\}')
      .replaceAll(r'$', r'\$')
      .replaceAll('&', r'\&')
      .replaceAll('#', r'\#')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_')
      .replaceAll('^', r'\textasciicircum ')
      .replaceAll('~', r'\textasciitilde ')
      // Straight quotes: typed, they would become curly.
      .replaceAll("'", r'\textquotesingle ')
      .replaceAll('`', r'\textasciigrave ')
      .replaceAll('\u00A0', '~');

  static String _escapeUrl(String s) => s
      .replaceAll('%', r'\%')
      .replaceAll('#', r'\#')
      .replaceAll('&', r'\&')
      .replaceAll('_', r'\_');
}

/// tikz-cd diagrams and bussproofs proof trees.
extension on _Writer {
  void _diagram(DiagramNode n) {
    command(r'\begin{tikzcd}');
    // `&` separates the cells written back, so the replacement goes.
    final options = [
      for (final o in n.options)
        if (!o.startsWith('ampersand replacement')) o,
    ];
    if (options.isNotEmpty) raw('[${options.join(', ')}]');
    for (var r = 0; r < n.rows.length; r++) {
      if (r > 0) raw(r' \\ ');
      final cells = n.rows[r];
      for (var c = 0; c < cells.length; c++) {
        if (c > 0) raw(' & ');
        node(cells[c]);
        for (final a in n.arrows) {
          if (a.row == r && a.column == c) _diagramArrow(a);
        }
      }
    }
    command(r'\end{tikzcd}');
  }

  void _diagramArrow(DiagramArrow a) {
    final parts = <String>[
      if (a.direction.isNotEmpty) a.direction,
      for (final l in a.labels) _diagramLabel(l),
      ...a.options,
    ];
    raw(' ');
    command(r'\arrow');
    raw('[${parts.join(', ')}]');
  }

  String _diagramLabel(DiagramLabel l) {
    var body = (_Writer(ascii: ascii)..node(l.body, inArg: true)).toString();
    var depth = 0;
    var bare = true;
    for (final ch in body.split('')) {
      if (ch == '{') depth++;
      if (ch == '}') depth--;
      if (depth == 0 && (ch == ',' || ch == '"' || ch == ']')) bare = false;
    }
    if (!bare) body = '{$body}';
    final b = StringBuffer('"$body"');
    final rest = [
      for (final o in l.options)
        if (o != "'") o,
    ];
    if (l.options.contains("'")) b.write("'");
    if (rest.length == 1) b.write(' ${rest.single}');
    if (rest.length > 1) b.write('{${rest.join(', ')}}');
    return b.toString();
  }

  void _proofTree(ProofTreeNode n) {
    command(r'\begin{prooftree}');
    if (n.rootAtTop) command(r'\rootAtTop');
    void step(ProofStep s) {
      s.premises.forEach(step);
      if (s.leftLabel != null) {
        command(r'\LeftLabel');
        _textArg(s.leftLabel!);
      }
      if (s.rightLabel != null) {
        command(r'\RightLabel');
        _textArg(s.rightLabel!);
      }
      if (!s.isAxiom) {
        switch (s.rule) {
          case ProofRule.single:
            break;
          case ProofRule.double:
            command(r'\doubleLine');
          case ProofRule.none:
            command(r'\noLine');
        }
        switch (s.ruleStyle) {
          case DiagramLine.solid:
            break;
          case DiagramLine.dashed:
            command(r'\dashedLine');
          case DiagramLine.dotted:
            command(r'\dottedLine');
        }
      }
      command(s.command);
      if (s.isMath) {
        raw(r'$');
        if (s.beforeCenter != null) {
          node(s.beforeCenter!);
          command(r'\fCenter');
        }
        node(s.conclusion);
        raw(r'$');
      } else {
        _textArg(s.conclusion);
      }
    }

    n.roots.forEach(step);
    command(r'\end{prooftree}');
  }
}
