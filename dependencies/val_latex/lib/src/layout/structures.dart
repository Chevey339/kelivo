part of 'engine.dart';

/// Spacing accent characters mapped to the combining marks math fonts
/// carry (with horizontal variants).
const Map<String, int> _combining = {
  '^': 0x302,
  'ˇ': 0x30C,
  '~': 0x303,
  '´': 0x301,
  '`': 0x300,
  '˙': 0x307,
  '¨': 0x308,
  '⃛': 0x20DB,
  '⃜': 0x20DC,
  '˘': 0x306,
  'ˉ': 0x304,
  '⃗': 0x20D7,
  '˚': 0x30A,
  '˝': 0x30B,
  '¸': 0x327,
  '˛': 0x328,
  '.': 0x323,
  'ˍ': 0x331,
  '_': 0x332,
};

/// Delimiter characters mapped to the code points math fonts stretch.
int _delimiterCodePoint(String d) => switch (d) {
  '∣' => 0x7C,
  '∥' => 0x2016,
  '⟨' => 0x27E8,
  '⟩' => 0x27E9,
  _ => d.runes.first,
};

extension on _Engine {
  // -------------------------------------------------------------------------
  // Operators

  /// Whether [op] takes limits above and below in [ctx].
  bool _limitsApply(OpNode op, LayoutContext ctx) => switch (op.limits) {
    LimitsMode.limits => true,
    LimitsMode.noLimits => false,
    LimitsMode.displayLimits => ctx.isDisplay,
    LimitsMode.auto => op.limitsByDefault && ctx.isDisplay,
  };

  Box _op(OpNode n, LayoutContext ctx) {
    if (n.isSymbol) {
      final sym = n.body is SymbolNode
          ? n.body as SymbolNode
          : ((n.body as RowNode).nodes.single as SymbolNode);
      // An empty symbol (\textcompwordmark) has no glyph.
      if (sym.text.isEmpty) return _symbol(sym, ctx);
      final cp = sym.text.runes.first;
      // The math font, else the first fallback with the operator (STIX
      // Two Math has the integrals and n-ary operators Latin Modern
      // lacks, with their display sizes).
      var opFont = font;
      var g = font.glyph(cp);
      if (g == 0) {
        for (final f in [...fallbackFonts, MathFont.stixTwo]) {
          g = f.glyph(cp);
          if (g != 0) {
            opFont = f;
            break;
          }
        }
        // Drawn operators (\bignplus) size themselves.
        if (g == 0) return _symbol(sym, ctx);
      }
      if (ctx.isDisplay) {
        final stretch = opFont.verticalStretch(g);
        // The math font's minimum, so a STIX operator matches its Latin
        // Modern neighbours.
        final min = font.constant('displayOperatorMinHeight');
        if (stretch != null) {
          for (final (v, advance) in stretch.variants) {
            if (advance >= min) {
              g = v;
              break;
            }
            g = v;
          }
        }
      }
      var box = (identical(opFont, font) ? stretcher : Stretcher(opFont))
          .glyphBox(g, ctx.scale, info: info(n), mirrorable: true)
          .decorate(color: ctx.color);
      // A large operator drawn with an ordinary-size glyph and no larger
      // sizes (\bigcurlyvee is ⋎): scaled to a large operator's size,
      // that of \bigsqcap.
      final m = opFont.metrics(g);
      final ink = m.height + m.depth;
      if ((n.command?.startsWith(r'\big') ?? false) &&
          ink > 0 &&
          ink < 0.8 &&
          opFont.verticalStretch(g) == null) {
        final k = (ctx.isDisplay ? 1.4 : 1.0) / ink;
        final s = ctx.scale;
        final em = opFont.unitsPerEm;
        box = Box(m.advance * k * s, m.height * k * s, m.depth * k * s, [
          PathItem.glyph(
            GlyphSource(opFont, g, Affine(k * s / em, 0, 0, -k * s / em, 0, 0)),
            color: ctx.color,
            info: info(n),
          ),
        ]);
      }
      return _centerOnAxis(box, ctx);
    }
    // Named operator: a localised name, or upright letters kept left to
    // right in right-to-left math.
    final localised = options.operatorNames[n.command];
    if (localised != null) {
      return _shapeText(
        localised,
        TextFont.roman,
        ctx,
        info(n),
      ).decorate(color: ctx.color);
    }
    return nodeBox(n.body, _withFont(ctx, 'mathrm')).island(++_islands);
  }

  // -------------------------------------------------------------------------
  // Scripts (TeXbook rule 18, with OpenType MATH constants)

  /// Scripts on [n]'s base, or on [baseBox] when given (the closing
  /// delimiter of a `\left…\right` broken across lines).
  _Atom _scripts(ScriptsNode n, LayoutContext ctx, {Box? baseBox}) {
    final base = baseBox == null ? n.base : null;
    if (base is OpNode &&
        _limitsApply(base, ctx) &&
        n.preSub == null &&
        n.preSup == null) {
      return _Atom(_limits(n, base, ctx), AtomType.op, ctx);
    }
    if (base is BraceNode) {
      return _Atom(_braceWithLabel(n, base, ctx), AtomType.op, ctx);
    }

    final type = base == null ? AtomType.ord : _typeOf(base, ctx);
    baseBox ??= base == null ? const Box.empty() : nodeBox(base, ctx);
    final isChar = base is SymbolNode || (base is OpNode && base.isSymbol);
    final italic = baseBox.italic;

    // Primes are ordinary glyphs at the base size in OpenType math fonts;
    // only what follows them is a real superscript.
    var sup = n.sup;
    if (sup != null && _isPrime(sup)) sup = RowNode(sup.span, [sup]);
    if (sup is RowNode && sup.nodes.isNotEmpty && _isPrime(sup.nodes.first)) {
      final primes = <MathNode>[];
      var rest = sup.nodes;
      while (rest.isNotEmpty && _isPrime(rest.first)) {
        primes.add(rest.first);
        rest = rest.sublist(1);
      }
      final primeBox = row(primes, ctx);
      baseBox = Box.hbox([baseBox, if (isChar) Box.kern(italic), primeBox]);
      sup = rest.isEmpty ? null : RowNode(sup.span, rest);
    }

    final supBox = sup == null ? null : nodeBox(sup, ctx.sup);
    final subBox = n.sub == null ? null : nodeBox(n.sub!, ctx.sub);
    final preSupBox = n.preSup == null ? null : nodeBox(n.preSup!, ctx.sup);
    final preSubBox = n.preSub == null ? null : nodeBox(n.preSub!, ctx.sub);

    // Shifts: u raises superscripts, v lowers subscripts.
    final charBase = base is SymbolNode && sup == n.sup;
    var u = charBase
        ? 0.0
        : baseBox.height - ctx.c('superscriptBaselineDropMax');
    var v = charBase ? 0.0 : baseBox.depth + ctx.c('subscriptBaselineDropMin');
    if (u < 0) u = 0;
    if (v < 0) v = 0;

    final Box? anySup = supBox ?? preSupBox;
    final Box? anySub = subBox ?? preSubBox;
    double supDepth() => math.max(supBox?.depth ?? 0, preSupBox?.depth ?? 0);
    double subHeight() => math.max(subBox?.height ?? 0, preSubBox?.height ?? 0);

    if (anySup != null) {
      u = math.max(
        u,
        ctx.cramped
            ? ctx.c('superscriptShiftUpCramped')
            : ctx.c('superscriptShiftUp'),
      );
      u = math.max(u, supDepth() + ctx.c('superscriptBottomMin'));
    }
    if (anySub != null) {
      v = math.max(v, ctx.c('subscriptShiftDown'));
      if (anySup == null) {
        v = math.max(v, subHeight() - ctx.c('subscriptTopMax'));
      }
    }
    if (anySup != null && anySub != null) {
      final gap = (u - supDepth()) - (subHeight() - v);
      final minGap = ctx.c('subSuperscriptGapMin');
      if (gap < minGap) v += minGap - gap;
      final psi = ctx.c('superscriptBottomMaxWithSubscript') - (u - supDepth());
      if (psi > 0) {
        u += psi;
        v -= psi;
      }
    }

    final after = ctx.c('spaceAfterScript');
    final children = <(Box, double, double)>[];
    var x = 0.0;
    // Prescripts.
    if (preSupBox != null || preSubBox != null) {
      final w = math.max(preSupBox?.width ?? 0, preSubBox?.width ?? 0);
      if (preSupBox != null) {
        children.add((preSupBox, -u, w - preSupBox.width));
      }
      if (preSubBox != null) {
        children.add((preSubBox, v, w - preSubBox.width));
      }
      x = w + after;
    }
    children.add((baseBox, 0, x));
    final baseEnd = x + baseBox.width;
    var width = baseEnd;
    if (supBox != null) {
      final kern = base is SymbolNode
          ? _mathKern(base, MathKernCorner.topRight, u, ctx)
          : 0.0;
      // Ordinary characters: the italic correction moves the superscript
      // right. Large operators already include it in their advance.
      final isOp = base is OpNode && base.isSymbol;
      final dx =
          baseEnd + (isChar && !isOp && sup == n.sup ? italic : 0) + kern;
      children.add((supBox, -u, dx));
      width = math.max(width, dx + supBox.width);
    }
    if (subBox != null) {
      // Large operators (integrals) pull the subscript back under them.
      final back = base is OpNode && base.isSymbol ? italic : 0.0;
      final kern = base is SymbolNode
          ? _mathKern(base, MathKernCorner.bottomRight, -v, ctx)
          : 0.0;
      final dx = baseEnd - back + kern;
      children.add((subBox, v, dx));
      width = math.max(width, dx + subBox.width);
    }
    if (supBox != null || subBox != null) width += after;
    final box = Box.vbox(children, width: width);
    return _Atom(box, type, ctx);
  }

  bool _isPrime(MathNode n) =>
      n is SymbolNode &&
      (n.command == "'" || n.command == r'\prime') &&
      n.text == '′';

  double _mathKern(
    SymbolNode base,
    MathKernCorner corner,
    double height,
    LayoutContext ctx,
  ) {
    // An empty symbol (\textcompwordmark) has no glyph to kern.
    if (base.text.isEmpty) return 0;
    final cp = base.text.runes.first;
    final variant = ctx.mathFont != null
        ? variantFor(ctx.mathFont!, cp)
        : defaultVariant(cp);
    final g = font.glyph(styledCodePoint(cp, variant));
    if (g == 0) return 0;
    return font.kernAt(g, corner, height / ctx.scale) * ctx.scale;
  }

  static bool _isArabic(String s) =>
      s.runes.any((r) => r >= 0x0600 && r <= 0x06FF);

  /// Limits above and below a large operator (TeXbook rule 13a).
  Box _limits(ScriptsNode n, OpNode op, LayoutContext ctx) {
    var base = _op(op, ctx);
    final supBox = n.sup == null ? null : nodeBox(n.sup!, ctx.sup);
    final subBox = n.sub == null ? null : nodeBox(n.sub!, ctx.sub);
    // Arabic notation stretches a localised name over wide limits with
    // kashida (ـ, U+0640): نهـــا.
    final localised = options.operatorNames[op.command];
    if (localised != null && options.kashida && _isArabic(localised)) {
      final target = math.max(supBox?.width ?? 0, subBox?.width ?? 0);
      final tatweel = shaper.shape('\u0640', TextFont.roman).width * ctx.scale;
      if (tatweel > 0 && target > base.width + tatweel / 2) {
        final count = ((target - base.width) / tatweel).ceil();
        final chars = localised.runes.toList();
        final stretched = String.fromCharCodes([
          ...chars.take(chars.length - 1),
          for (var i = 0; i < count; i++) 0x640,
          chars.last,
        ]);
        base = _shapeText(
          stretched,
          TextFont.roman,
          ctx,
          info(op),
        ).decorate(color: ctx.color);
      }
    }
    final stacked = _stackLimits(
      base,
      supBox,
      subBox,
      ctx,
      italic: op.isSymbol ? base.italic : 0,
    );
    // \smashoperator: the limits overhang the operator's own width.
    final smash = op.smashLimits;
    if (smash == null || stacked.width <= base.width) return stacked;
    final overhang = (stacked.width - base.width) / 2;
    return Box.hbox([
      if (smash.contains('l')) Box.kern(-overhang),
      stacked,
      if (smash.contains('r')) Box.kern(-overhang),
    ]);
  }

  Box _stackLimits(
    Box base,
    Box? over,
    Box? under,
    LayoutContext ctx, {
    double italic = 0,
  }) {
    final width = [
      base.width,
      over?.width ?? 0,
      under?.width ?? 0,
    ].reduce(math.max);
    final children = <(Box, double, double)>[
      (base, 0, (width - base.width) / 2),
    ];
    // TeX's \bigopspacing5: a little space beyond the limits.
    final pad = 0.1 * ctx.scale;
    var height = base.height;
    var depth = base.depth;
    if (over != null) {
      final shift =
          base.height +
          math.max(
            ctx.c('upperLimitBaselineRiseMin'),
            ctx.c('upperLimitGapMin') + over.depth,
          );
      children.add((over, -shift, (width - over.width) / 2 + italic / 2));
      height = shift + over.height + pad;
    }
    if (under != null) {
      final shift =
          base.depth +
          math.max(
            ctx.c('lowerLimitBaselineDropMin'),
            ctx.c('lowerLimitGapMin') + under.height,
          );
      children.add((under, shift, (width - under.width) / 2 - italic / 2));
      depth = shift + under.depth + pad;
    }
    final box = Box.vbox(children, width: width);
    return box.withSize(
      height: math.max(box.height, height),
      depth: math.max(box.depth, depth),
    );
  }

  // -------------------------------------------------------------------------
  // Fractions (rule 15)

  /// [n] re-laid to fit [width] (a last resort when a fraction alone is
  /// wider than a line): its numerator and denominator broken into
  /// centred lines.
  Box _fracFit(FracNode n, LayoutContext outer, double width) {
    final ctx = n.style == null
        ? outer
        : outer.copyWith(style: n.style, cramped: false);
    final numCtx = n.continued
        ? ctx.copyWith(style: MathStyle.display)
        : ctx.numerator;
    final denCtx = n.continued
        ? ctx.copyWith(style: MathStyle.display, cramped: true)
        : ctx.denominator;
    final inner = width - 0.24 * ctx.scale; // null delimiter spaces
    return _frac(
      n,
      outer,
      numerator: _brokenCentred(n.numerator, numCtx, inner),
      denominator: _brokenCentred(n.denominator, denCtx, inner),
    );
  }

  /// A paragraph-column cell: [node] broken into left-aligned lines
  /// [width] wide (the box is exactly [width]), with the top line (`p`),
  /// the middle of the block (`m`) or the bottom line (`b`) on the
  /// baseline.
  Box _paragraph(
    MathNode node,
    LayoutContext ctx,
    double width,
    String v, {
    String lineAlign = 'j',
  }) {
    final nodes = node is RowNode ? node.nodes : [node];
    final pieces = <_Piece>[];
    // The cell is a paragraph of its own: break as at the top level.
    final (was, nesting, hyphenating) = (_breakingNow, _nesting, _hyphenating);
    _breakingNow = true;
    _nesting = 0;
    _hyphenating = lineAlign == 'j';
    try {
      _rowPieces(nodes, ctx, pieces);
    } finally {
      _breakingNow = was;
      _nesting = nesting;
      _hyphenating = hyphenating;
    }
    final lines = _breakLines(
      _chunks(pieces, ctx, LineBreaking.display),
      width,
      ctx,
      indentContinuation: false,
      justify: lineAlign == 'j',
    );
    if (lines.isEmpty) return Box.kern(width);
    // \baselineskip 1.2em, with \lineskip 0.1em when lines are tall.
    final skip = 1.2 * ctx.scale;
    final baselines = <double>[0];
    for (var i = 1; i < lines.length; i++) {
      baselines.add(
        baselines.last +
            math.max(skip, lines[i - 1].depth + lines[i].height + 0.1),
      );
    }
    // Offset down from the baseline applied to every line.
    final offset = switch (v) {
      'b' => -baselines.last,
      // Centre the block (top of the first line to the bottom of the
      // last) on the math axis.
      'm' =>
        -ctx.c('axisHeight') -
            (baselines.last + lines.last.depth - lines.first.height) / 2,
      _ => 0.0,
    };
    return Box.vbox([
      for (var i = 0; i < lines.length; i++)
        (
          lines[i],
          baselines[i] + offset,
          switch (lineAlign) {
            'c' => (width - lines[i].width) / 2,
            'r' => width - lines[i].width,
            _ => 0.0,
          },
        ),
    ], width: width);
  }

  /// [node] broken into lines of at most [width], centred on each other,
  /// with the last line on the baseline.
  Box _brokenCentred(MathNode node, LayoutContext ctx, double width) {
    final natural = nodeBox(node, ctx);
    if (natural.width <= width) return natural;
    final nodes = node is RowNode ? node.nodes : [node];
    final pieces = <_Piece>[];
    final was = _breakingNow;
    _breakingNow = true;
    try {
      _rowPieces(nodes, ctx, pieces);
    } finally {
      _breakingNow = was;
    }
    final lines = _breakLines(
      _chunks(pieces, ctx, LineBreaking.display),
      width,
      ctx,
      indentContinuation: false,
    );
    if (lines.length < 2) return natural;
    final w = lines.map((l) => l.width).reduce(math.max);
    final skip = 1.2 * ctx.scale;
    final children = <(Box, double, double)>[];
    var shift = 0.0;
    for (var i = lines.length - 1; i >= 0; i--) {
      children.add((lines[i], shift, (w - lines[i].width) / 2));
      if (i > 0) {
        shift -= math.max(skip, lines[i].height + lines[i - 1].depth + 0.1);
      }
    }
    return Box.vbox(children, width: w);
  }

  Box _frac(
    FracNode n,
    LayoutContext outer, {
    Box? numerator,
    Box? denominator,
  }) {
    final ctx = n.style == null
        ? outer
        : outer.copyWith(style: n.style, cramped: false);
    final numCtx = n.continued
        ? ctx.copyWith(style: MathStyle.display)
        : ctx.numerator;
    final denCtx = n.continued
        ? ctx.copyWith(style: MathStyle.display, cramped: true)
        : ctx.denominator;
    var num = numerator ?? nodeBox(n.numerator, numCtx);
    final den = denominator ?? nodeBox(n.denominator, denCtx);
    if (n.continued) {
      // \cfrac puts a strut in the numerator.
      num = num.withSize(
        height: math.max(num.height, 0.7 * numCtx.scale),
        depth: math.max(num.depth, 0.3 * numCtx.scale),
      );
    }
    final display = ctx.isDisplay;
    final axis = ctx.c('axisHeight');
    final theta = n.hasBar
        ? _thick(
            n.barThickness == null
                ? ctx.c('fractionRuleThickness')
                : ctx.length(n.barThickness!),
          )
        : 0.0;

    double u, v;
    if (n.hasBar) {
      u = display
          ? ctx.c('fractionNumeratorDisplayStyleShiftUp')
          : ctx.c('fractionNumeratorShiftUp');
      v = display
          ? ctx.c('fractionDenominatorDisplayStyleShiftDown')
          : ctx.c('fractionDenominatorShiftDown');
      final numGap = display
          ? ctx.c('fractionNumDisplayStyleGapMin')
          : ctx.c('fractionNumeratorGapMin');
      final denGap = display
          ? ctx.c('fractionDenomDisplayStyleGapMin')
          : ctx.c('fractionDenominatorGapMin');
      u = math.max(u, axis + theta / 2 + numGap + num.depth);
      v = math.max(v, den.height + denGap - axis + theta / 2);
    } else {
      u = display
          ? ctx.c('stackTopDisplayStyleShiftUp')
          : ctx.c('stackTopShiftUp');
      v = display
          ? ctx.c('stackBottomDisplayStyleShiftDown')
          : ctx.c('stackBottomShiftDown');
      final minGap = display
          ? ctx.c('stackDisplayStyleGapMin')
          : ctx.c('stackGapMin');
      final gap = (u - num.depth) - (den.height - v);
      if (gap < minGap) {
        u += (minGap - gap) / 2;
        v += (minGap - gap) / 2;
      }
    }

    final width = math.max(num.width, den.width);
    final numX = switch (n.numeratorAlign) {
      'l' => 0.0,
      'r' => width - num.width,
      _ => (width - num.width) / 2,
    };
    final children = <(Box, double, double)>[
      (num, -u, numX),
      (den, v, (width - den.width) / 2),
    ];
    var box = Box.vbox(children, width: width);
    if (theta > 0) {
      box = Box(box.width, box.height, box.depth, [
        ...box.items,
        RectItem(
          0,
          -(axis + theta / 2),
          width,
          theta,
          color: ctx.color,
          info: info(n),
        ),
      ]);
    }

    // Delimiters (\binom) or TeX's null delimiter space.
    final nullSpace = 0.12 * ctx.scale;
    Box side(String? d) {
      if (d == null) return Box.kern(nullSpace);
      final size = (display ? 2.39 : 1.01) * ctx.scale;
      return _delimiter(d, size, ctx, info(n));
    }

    return Box.hbox([side(n.leftDelim), box, side(n.rightDelim)]);
  }

  // -------------------------------------------------------------------------
  // Radicals (rule 11)

  Box _sqrt(SqrtNode n, LayoutContext ctx) {
    final body = nodeBox(n.body, ctx.cramp);
    final theta = _thick(ctx.c('radicalRuleThickness'));
    var gap = ctx.isDisplay
        ? ctx.c('radicalDisplayStyleVerticalGap')
        : ctx.c('radicalVerticalGap');
    final target = body.height + body.depth + gap + theta;
    final radGlyph = font.glyph(0x221A);
    final rad = stretcher.vertical(radGlyph, target, ctx.scale, info: info(n));
    // Extra glyph height goes into the gap.
    final extra = rad.totalHeight - target;
    if (extra > 0) gap += extra / 2;
    final radTop = body.height + gap + theta;
    final radBox = rad.raise(radTop - rad.height).decorate(color: ctx.color);

    final bar = RectItem(
      radBox.width,
      -radTop,
      body.width,
      theta,
      color: ctx.color,
      info: info(n),
    );
    final height = radTop + ctx.c('radicalExtraAscender');
    var result = Box(
      radBox.width + body.width,
      height,
      math.max(body.depth, radBox.depth),
      [...radBox.items, ...body.itemsAt(radBox.width, 0), bar],
    );

    var index = n.index;
    if (index != null) {
      // amsmath's \leftroot{n}, \uproot{n}: the index n mu left, about
      // n mu up (amsmath's \r@@t).
      var left = 0.0, up = 0.0;
      if (index is RowNode) {
        final nodes = <MathNode>[];
        for (final c in index.nodes) {
          if (c is SpaceNode && c.command == r'\leftroot') {
            left += (c.width?.value ?? 0) / 18 * ctx.scale;
          } else if (c is SpaceNode && c.command == r'\uproot') {
            up += (c.width?.value ?? 0) / 18 * ctx.scale;
          } else {
            nodes.add(c);
          }
        }
        if (nodes.length != index.nodes.length) {
          index = RowNode(index.span, nodes, braced: index.braced);
        }
      }
      final idxCtx = ctx.copyWith(style: MathStyle.scriptScript);
      final idx = nodeBox(index, idxCtx);
      final before = ctx.c('radicalKernBeforeDegree') - left;
      final after = ctx.c('radicalKernAfterDegree') + left;
      final raise =
          font.constant('radicalDegreeBottomRaisePercent') *
              radBox.totalHeight -
          radBox.depth +
          up;
      final lifted = idx.raise(raise);
      final shift = before + lifted.width + after;
      final dx = shift < 0 ? -shift : 0.0;
      result = Box(
        before + lifted.width + after + result.width + dx,
        math.max(result.height, lifted.height),
        math.max(result.depth, lifted.depth),
        [
          ...lifted.itemsAt(before + dx, 0),
          ...result.itemsAt(before + lifted.width + after + dx, 0),
        ],
      );
    }
    return result;
  }

  // -------------------------------------------------------------------------
  // Delimiters (rule 19)

  /// [d] grown to [size] total height, centred on the axis.
  ///
  /// From the math font; else from the fallback fonts or STIX Two Math,
  /// with their size variants and assemblies (⦃ ⟪ ⎰ ⟦…). A drawn
  /// delimiter (\llfloor) is drawn [size] tall, and one no font can grow
  /// (⟅, \bracevert) is stretched to it.
  Box _delimiter(String d, double size, LayoutContext ctx, ItemInfo i) {
    if (d == '.') return Box.kern(0.12 * ctx.scale);
    final cp = _delimiterCodePoint(d);
    final g = font.glyph(cp);
    if (g != 0) {
      var b = stretcher.vertical(g, size, ctx.scale, info: i);
      // The brace extender (racevert) and other vertical pieces with no
      // sizes of their own.
      if ((cp == 0x23AA || cp == 0x23AE || cp == 0x23D0) &&
          size > 1.2 * b.totalHeight &&
          font.verticalStretch(g) == null) {
        b = _stretchedGlyph(font, g, size, ctx, i) ?? b;
      }
      return _centerOnAxis(b, ctx).decorate(color: ctx.color);
    }
    for (final f in [...fallbackFonts, MathFont.stixTwo]) {
      final fg = f.glyph(cp);
      if (fg == 0) continue;
      final s = Stretcher(f);
      var b = s.vertical(fg, size, ctx.scale, info: i);
      // Past the largest size of a delimiter with no assembly: that size
      // stretched.
      final stretch = f.verticalStretch(fg);
      if ((stretch == null || stretch.parts.isEmpty) &&
          size > 1.2 * b.totalHeight) {
        final largest = stretch == null || stretch.variants.isEmpty
            ? fg
            : stretch.variants.last.$1;
        b = _stretchedGlyph(f, largest, size, ctx, i) ?? b;
      }
      return _centerOnAxis(b, ctx).decorate(color: ctx.color);
    }
    final symbol = _symbol(
      SymbolNode(i.span ?? const SourceSpan(0, 0), d, AtomType.ord),
      ctx,
    );
    // Drawn delimiters: their strokes stretched to the size.
    if (symbol.items.isNotEmpty &&
        symbol.items.every((it) => it is PathItem && it.stroke != null) &&
        size > 1.2 * symbol.totalHeight) {
      return _centerOnAxis(_stretchPaths(symbol, size), ctx);
    }
    return symbol;
  }

  /// [glyph] of [f] scaled vertically to [size] total height, as a
  /// filled outline (for delimiters the font has in one size only).
  Box? _stretchedGlyph(
    MathFont f,
    int glyph,
    double size,
    LayoutContext ctx,
    ItemInfo i,
  ) {
    final m = f.metrics(glyph);
    final total = m.height + m.depth;
    if (total <= 0) return null;
    final s = ctx.scale;
    final k = size / (total * s);
    final em = f.unitsPerEm;
    // Bottom of the ink on the baseline, scaled up from there.
    final transform = Affine(s / em, 0, 0, -k * s / em, 0, -m.depth * k * s);
    return Box(m.advance * s, size, 0, [
      PathItem.glyph(
        GlyphSource(f, glyph, transform),
        color: ctx.color,
        info: i,
      ),
    ]);
  }

  /// A drawn (stroked) shape stretched vertically to [size] total height
  /// about its middle; the strokes keep their width.
  Box _stretchPaths(Box b, double size) {
    final mid = (b.depth - b.height) / 2;
    final k = size / b.totalHeight;
    double y(double v) => mid + (v - mid) * k;
    final items = [
      for (final it in b.items)
        if (it is PathItem)
          PathItem(
            [
              for (final c in it.commands)
                switch (c) {
                  MoveTo() => MoveTo(c.x, y(c.y)),
                  LineTo() => LineTo(c.x, y(c.y)),
                  QuadTo() => QuadTo(c.cx, y(c.cy), c.x, y(c.y)),
                  CubicTo() => CubicTo(
                    c.c1x,
                    y(c.c1y),
                    c.c2x,
                    y(c.c2y),
                    c.x,
                    y(c.y),
                  ),
                  ClosePath() => c,
                },
            ],
            stroke: it.stroke,
            fill: it.fill,
            color: it.color,
            info: it.info,
          ),
    ];
    return Box(b.width, -(mid - size / 2), mid + size / 2, items);
  }

  Box _leftRight(LeftRightNode n, LayoutContext ctx) =>
      _assemble(_leftRightPieces(n, ctx), ctx);

  /// The left delimiter, the body's pieces, and the right delimiter, all
  /// delimiters sized to the body.
  List<_Piece> _leftRightPieces(LeftRightNode n, LayoutContext ctx) {
    // Lay out the body with \middle placeholders, measure, then size every
    // delimiter to cover the body.
    final pieces = <_Piece>[];
    final middles = <int, MiddleNode>{};
    for (final child in n.body.nodes) {
      if (child is MiddleNode) {
        middles[pieces.length] = child;
        pieces.add(_Atom(const Box.empty(), AtomType.open, ctx));
      } else {
        _pieces(child, ctx, pieces);
      }
    }
    var h = 0.0, d = 0.0;
    for (final p in pieces) {
      h = math.max(h, p.box.height);
      d = math.max(d, p.box.depth);
    }
    final axis = ctx.c('axisHeight');
    final delta = math.max(h - axis, d + axis);
    final size = math.max(delta * 2 * 0.901, 2 * delta - 0.5 * ctx.scale);
    for (final entry in middles.entries) {
      pieces[entry.key] = _Atom(
        _delimiter(entry.value.delim, size, ctx, info(entry.value)),
        AtomType.open,
        ctx,
      );
    }
    final left = _Atom(
      _delimiter(n.left, size, ctx, info(n)),
      AtomType.open,
      ctx,
    )..bracket = 1;
    final right = _Atom(
      _delimiter(n.right, size, ctx, info(n)),
      AtomType.close,
      ctx,
    )..bracket = -1;
    return [left, ...pieces, right];
  }

  Box _delimSize(DelimSizeNode n, LayoutContext ctx) {
    const heights = [0.0, 1.2, 1.8, 2.4, 3.0];
    return _delimiter(n.delim, heights[n.size] * ctx.scale, ctx, info(n));
  }

  // -------------------------------------------------------------------------
  // Accents (rule 12)

  Box _accent(AccentNode n, LayoutContext ctx) {
    final base = nodeBox(n.base, ctx.cramp);
    final i = info(n);
    if (n.under) return _underAccent(n, base, ctx, i);

    final isArrow = n.stretchy && !_combining.containsKey(n.accent);
    if (isArrow || n.accent.length > 1) {
      return _overStretch(n, base, ctx, i);
    }
    final cp = _combining[n.accent] ?? n.accent.runes.first;
    var g = font.glyph(cp);
    if (g == 0) g = font.glyph(n.accent.runes.first);
    if (g == 0) return base;
    final accent = n.stretchy
        ? stretcher.horizontalScaled(g, base.width, ctx.scale, info: i)
        : stretcher.glyphBox(g, ctx.scale, info: i);
    final accentBase = ctx.c('accentBaseHeight');
    final raise = math.max(0.0, base.height - accentBase);
    final baseAttach =
        base.width / 2 +
        (n.base is SymbolNode ? base.skew : 0) +
        n.skew * ctx.scale / 18;
    final accentGlyph = accent.items.whereType<GlyphItem>().firstOrNull;
    final accentAttach = accentGlyph == null
        ? accent.width / 2
        : font.metrics(accentGlyph.glyph).topAccentAttachment * ctx.scale;
    final dx = baseAttach - accentAttach;
    final lifted = accent.raise(raise).decorate(color: ctx.color);
    return Box(
      base.width,
      math.max(base.height, lifted.height),
      base.depth,
      [...base.items, ...lifted.itemsAt(dx, 0)],
      italic: base.italic,
      skew: base.skew,
    );
  }

  Box _overStretch(AccentNode n, Box base, LayoutContext ctx, ItemInfo i) {
    final gap = ctx.c('overbarVerticalGap') * 0.5;
    final Box shape;
    if (n.accent == 'overlinesegment') {
      shape = _segment(base.width, ctx, i);
    } else if (n.accent == 'widetriangle') {
      shape = _triangle(base.width, ctx, i);
    } else {
      shape = _arrowShape(n.accent, base.width, ctx, i);
    }
    final dx = (base.width - shape.width) / 2;
    final lifted = shape.raise(base.height + gap + shape.depth);
    final width = math.max(base.width, shape.width);
    return Box(width, lifted.height, base.depth, [
      ...base.itemsAt(dx < 0 ? -dx : 0, 0),
      ...lifted.decorate(color: ctx.color).itemsAt(dx < 0 ? 0 : dx, 0),
    ]);
  }

  Box _underAccent(AccentNode n, Box base, LayoutContext ctx, ItemInfo i) {
    final gap = ctx.c('underbarVerticalGap') * 0.5;
    final Box shape;
    if (n.accent == 'underlinesegment') {
      shape = _segment(base.width, ctx, i);
    } else {
      final cp = _combining[n.accent] ?? n.accent.runes.first;
      var g = font.glyph(n.stretchy ? n.accent.runes.first : cp);
      // A stretchy accent (\utilde) grows from the combining mark, which
      // has the font's wider sizes.
      if (n.stretchy && cp != n.accent.runes.first) {
        final mark = font.glyph(cp);
        if (mark != 0 && font.horizontalStretch(mark) != null) g = mark;
      }
      if (g == 0) g = font.glyph(n.accent.runes.first);
      if (g == 0) return base;
      shape = n.stretchy && !_combining.containsKey(n.accent)
          ? _arrowShape(n.accent, base.width, ctx, i)
          : n.stretchy
          ? stretcher.horizontalScaled(g, base.width, ctx.scale, info: i)
          : stretcher.glyphBox(g, ctx.scale, info: i);
    }
    final dx = (base.width - shape.width) / 2;
    final lowered = shape.raise(-(base.depth + gap + shape.height));
    return Box(math.max(base.width, shape.width), base.height, lowered.depth, [
      ...base.itemsAt(dx < 0 ? -dx : 0, 0),
      ...lowered.decorate(color: ctx.color).itemsAt(dx < 0 ? 0 : dx, 0),
    ]);
  }

  /// A line with end ticks (`\overlinesegment`).
  Box _segment(double width, LayoutContext ctx, ItemInfo i) {
    final t = ctx.c('overbarRuleThickness');
    final tick = 0.2 * ctx.scale;
    return Box(width, tick, 0, [
      RectItem(0, -tick / 2 - t / 2, width, t, color: ctx.color, info: i),
      RectItem(0, -tick, t, tick, color: ctx.color, info: i),
      RectItem(width - t, -tick, t, tick, color: ctx.color, info: i),
    ]);
  }

  /// An outlined triangle as wide as the base (yhmath's `\widetriangle`).
  Box _triangle(double width, LayoutContext ctx, ItemInfo i) {
    final t = ctx.c('overbarRuleThickness');
    final w = math.max(width, 0.5 * ctx.scale);
    final h = math.min(0.2 + 0.08 * w / ctx.scale, 0.4) * ctx.scale;
    final bottom = -t / 2, top = -h + t / 2;
    return Box(w, h, 0, [
      LineItem(0, bottom, w, bottom, t, color: ctx.color, info: i),
      LineItem(0, bottom, w / 2, top, t, color: ctx.color, info: i),
      LineItem(w / 2, top, w, bottom, t, color: ctx.color, info: i),
    ]);
  }

  // -------------------------------------------------------------------------
  // Over- and underlines (rules 9, 10)

  Box _line(LineNode n, LayoutContext ctx) {
    if (n.over) {
      final body = nodeBox(n.body, ctx.cramp);
      final gap = ctx.c('overbarVerticalGap');
      final t = _thick(ctx.c('overbarRuleThickness'));
      final extra = ctx.c('overbarExtraAscender');
      return Box(body.width, body.height + gap + t + extra, body.depth, [
        ...body.items,
        RectItem(
          0,
          -(body.height + gap + t),
          body.width,
          t,
          color: ctx.color,
          info: info(n),
        ),
      ]);
    }
    final body = nodeBox(n.body, ctx);
    final gap = ctx.c('underbarVerticalGap');
    final t = _thick(ctx.c('underbarRuleThickness'));
    final extra = ctx.c('underbarExtraDescender');
    return Box(body.width, body.height, body.depth + gap + t + extra, [
      ...body.items,
      RectItem(
        0,
        body.depth + gap,
        body.width,
        t,
        color: ctx.color,
        info: info(n),
      ),
    ]);
  }

  // -------------------------------------------------------------------------
  // Horizontal braces and stacking

  Box _braceShape(BraceNode n, double width, LayoutContext ctx) {
    final g = font.glyph(n.brace.runes.first);
    if (g == 0) return Box.kern(width);
    return stretcher
        .horizontalFit(g, width, ctx.scale, info: info(n))
        .decorate(color: ctx.color);
  }

  Box _brace(BraceNode n, LayoutContext ctx) {
    final base = nodeBox(n.body, ctx);
    final brace = _braceShape(n, base.width, ctx);
    final dx = (base.width - brace.width) / 2;
    if (n.over) {
      final gap = ctx.c('stretchStackGapBelowMin');
      final lifted = brace.raise(base.height + gap + brace.depth);
      return Box.vbox([
        (base, 0, dx < 0 ? -dx : 0),
        (lifted, 0, dx < 0 ? 0 : dx),
      ]);
    }
    final gap = ctx.c('stretchStackGapAboveMin');
    final lowered = brace.raise(-(base.depth + gap + brace.height));
    return Box.vbox([
      (base, 0, dx < 0 ? -dx : 0),
      (lowered, 0, dx < 0 ? 0 : dx),
    ]);
  }

  Box _braceWithLabel(ScriptsNode n, BraceNode brace, LayoutContext ctx) {
    final stretched = _brace(brace, ctx);
    final over = brace.over ? n.sup : null;
    final under = brace.over ? n.sub : n.sub;
    final overBox = n.sup == null ? null : nodeBox(n.sup!, ctx.sup);
    final underBox = under == null ? null : nodeBox(under, ctx.sub);
    // A label on the wrong side still attaches as a normal script.
    if (!brace.over && n.sup != null && over == null) {
      return _stackLimits(stretched, overBox, underBox, ctx);
    }
    final children = <(Box, double, double)>[];
    final width = [
      stretched.width,
      overBox?.width ?? 0,
      underBox?.width ?? 0,
    ].reduce(math.max);
    children.add((stretched, 0, (width - stretched.width) / 2));
    if (overBox != null) {
      final shift = math.max(
        ctx.c('stretchStackTopShiftUp'),
        stretched.height + ctx.c('stretchStackGapAboveMin') + overBox.depth,
      );
      children.add((overBox, -shift, (width - overBox.width) / 2));
    }
    if (underBox != null) {
      final shift = math.max(
        ctx.c('stretchStackBottomShiftDown'),
        stretched.depth + ctx.c('stretchStackGapBelowMin') + underBox.height,
      );
      children.add((underBox, shift, (width - underBox.width) / 2));
    }
    return Box.vbox(children, width: width);
  }

  Box _overUnder(OverUnderNode n, LayoutContext ctx) {
    final base = nodeBox(n.base, ctx);
    final over = n.over == null ? null : nodeBox(n.over!, ctx.sup);
    final under = n.under == null ? null : nodeBox(n.under!, ctx.sub);
    return _stackLimits(base, over, under, ctx);
  }

  // -------------------------------------------------------------------------
  // Extensible arrows

  Box _extArrow(ExtArrowNode n, LayoutContext ctx) {
    final above = n.above == null ? null : nodeBox(n.above!, ctx.sup);
    final below = n.below == null ? null : nodeBox(n.below!, ctx.sub);
    final labels = math.max(above?.width ?? 0, below?.width ?? 0);
    final target = math.max(1.5 * ctx.scale, labels + 0.7 * ctx.scale);
    final arrow = _arrowShape(
      extensibleArrowChars[n.command] ?? '→',
      target,
      ctx,
      info(n),
    );
    return _stackArrow(arrow, above, below, ctx);
  }

  Box _stackArrow(Box arrow, Box? above, Box? below, LayoutContext ctx) {
    final centred = _centerOnAxis(arrow, ctx);
    final width = [
      centred.width,
      above?.width ?? 0,
      below?.width ?? 0,
    ].reduce(math.max);
    final children = <(Box, double, double)>[
      (centred, 0, (width - centred.width) / 2),
    ];
    if (above != null) {
      final shift = math.max(
        ctx.c('stretchStackTopShiftUp') * 0.5,
        centred.height + ctx.c('stretchStackGapAboveMin') + above.depth,
      );
      children.add((above, -shift, (width - above.width) / 2));
    }
    if (below != null) {
      final shift = math.max(
        ctx.c('stretchStackBottomShiftDown') * 0.5,
        centred.depth + ctx.c('stretchStackGapBelowMin') + below.height,
      );
      children.add((below, shift, (width - below.width) / 2));
    }
    return Box.vbox(children, width: width);
  }

  /// An arrow (or `=`) grown to [target] width. Falls back to drawn
  /// rules when the font cannot stretch the character.
  Box _arrowShape(String char, double target, LayoutContext ctx, ItemInfo i) {
    final g = font.glyph(char.runes.first);
    if (g != 0) {
      final b = stretcher.horizontal(g, target, ctx.scale, info: i);
      if (b.width >= target * 0.98) return b.decorate(color: ctx.color);
    }
    // Drawn fallback: two rules for '=', a shaft plus head otherwise.
    final t = ctx.c('fractionRuleThickness');
    if (char == '=') {
      final gap = 0.2 * ctx.scale;
      return Box(target, gap / 2 + t, gap / 2 + t, [
        RectItem(0, -(gap / 2 + t), target, t, color: ctx.color, info: i),
        RectItem(0, gap / 2, target, t, color: ctx.color, info: i),
      ]);
    }
    final head = g == 0
        ? const Box.empty()
        : stretcher.glyphBox(g, ctx.scale, info: i);
    final shaft = math.max(0.0, target - head.width);
    return Box(target, math.max(head.height, t), math.max(head.depth, t), [
      RectItem(0, -t / 2, shaft + t, t, color: ctx.color, info: i),
      ...head.decorate(color: ctx.color).itemsAt(shaft, 0),
    ]);
  }
}
