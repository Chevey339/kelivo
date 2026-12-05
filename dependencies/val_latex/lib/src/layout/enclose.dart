part of 'engine.dart';

extension on _Engine {
  Box _enclose(EncloseNode n, LayoutContext ctx) {
    final body = nodeBox(n.body, ctx);
    final i = info(n);
    // \cancel, \bcancel, \xcancel draw their strokes past the body, as
    // KaTeX does after the cancel package: 0.2em above and below a single
    // character, 0.2em left and right of anything wider. The overshoot takes
    // no space. Without it a stroke across one glyph (a `2`) runs corner to
    // corner along the glyph's own diagonal and is lost at text sizes.
    final cancel = _cancelCommands.contains(n.command);
    final single = cancel && _isCharacterBox(n.body);
    final strikeX = cancel && !single ? 0.2 * ctx.scale : 0.0;
    final strikeY = single ? 0.2 * ctx.scale : 0.0;
    // \fboxrule (0.4 pt) unless set; KaTeX's 0.046em for cancel strokes.
    final rule = n.ruleWidth != null
        ? _thick(ctx.length(n.ruleWidth!))
        : _thick((cancel ? 0.046 : 0.04) * ctx.scale);
    final notations = n.notations;
    final doubleFrame = n.command == r'\doublebox';
    final outerRule = doubleFrame ? 1.5 * rule : rule;
    // fancybox separates the two rules by the outer rule width plus 0.5pt.
    final inset = doubleFrame
        ? 2 * outerRule + ctx.length(const Dimension(0.5, LengthUnit.pt))
        : 0.0;
    final framed =
        notations.contains('box') ||
        notations.contains('roundedbox') ||
        notations.contains('circle') ||
        n.background != null ||
        n.padding != null;
    // \fboxsep = 3pt around framed content; strikes only need a little room.
    final borderSpace = n.command == r'\bbox' && notations.contains('box')
        ? rule
        : 0.0;
    final pad =
        borderSpace +
        inset +
        (!framed
            ? 0.0
            : n.padding == null
            ? 0.3 * ctx.scale
            : ctx.length(n.padding!));
    final hPad = framed
        ? pad
        : (notations.contains('longdiv') ? 0.1 * ctx.scale : 0.0);
    final left = hPad + (notations.contains('longdiv') ? 0.3 * ctx.scale : 0);
    final right =
        hPad + (notations.contains('actuarial') ? 0.1 * ctx.scale : 0);
    final top =
        body.height +
        pad +
        (notations.contains('longdiv') || notations.contains('actuarial')
            ? 0.1 * ctx.scale
            : 0);
    final bottom = body.depth + pad;
    final width = left + body.width + right;
    final color = n.borderColor ?? ctx.color;
    final items = <DisplayItem>[];
    void frame(double offset, double stroke) {
      final w = width - 2 * offset, h = top + bottom - 2 * offset;
      final y = -top + offset;
      items
        ..add(RectItem(offset, y, w, stroke, color: color, info: i))
        ..add(
          RectItem(offset, y + h - stroke, w, stroke, color: color, info: i),
        )
        ..add(RectItem(offset, y, stroke, h, color: color, info: i))
        ..add(
          RectItem(offset + w - stroke, y, stroke, h, color: color, info: i),
        );
    }

    if (n.background != null) {
      items.add(
        RectItem(0, -top, width, top + bottom, color: n.background, info: i),
      );
    }
    items.addAll(body.itemsAt(left, 0));

    for (final notation in notations) {
      switch (notation) {
        case 'box':
          frame(0, outerRule);
          if (doubleFrame) frame(inset, rule * 0.75);
        case 'roundedbox':
          items.add(
            PathItem(
              _roundedRect(0, -top, width, top + bottom, 0.2 * ctx.scale),
              stroke: rule,
              color: color,
              info: i,
            ),
          );
        case 'circle':
          items.add(
            PathItem(
              _ellipse(
                width / 2,
                (bottom - top) / 2,
                width / 2,
                (top + bottom) / 2,
              ),
              stroke: rule,
              color: color,
              info: i,
            ),
          );
        // slashed.sty: the `/` glyph centred on the symbol.
        case 'slash':
          final slash = _symbol(
            SymbolNode(n.span, '/', AtomType.ord),
            ctx.copyWith(color: color),
          );
          items.addAll(slash.itemsAt(left + (body.width - slash.width) / 2, 0));
        case 'updiagonalstrike':
          items.add(
            LineItem(
              left - strikeX,
              body.depth + strikeY,
              left + body.width + strikeX,
              -body.height - strikeY,
              rule,
              color: color,
              info: i,
            ),
          );
        case 'downdiagonalstrike':
          items.add(
            LineItem(
              left - strikeX,
              -body.height - strikeY,
              left + body.width + strikeX,
              body.depth + strikeY,
              rule,
              color: color,
              info: i,
            ),
          );
        case 'horizontalstrike':
          final y = -(body.height - body.depth) / 2;
          items.add(
            LineItem(
              left,
              y,
              left + body.width,
              y,
              rule,
              color: color,
              info: i,
            ),
          );
        case 'verticalstrike':
          items.add(
            LineItem(
              left + body.width / 2,
              -body.height,
              left + body.width / 2,
              body.depth,
              rule,
              color: color,
              info: i,
            ),
          );
        case 'updiagonalarrow':
          items.addAll(
            _arrowLine(
              left,
              body.depth,
              left + body.width,
              -body.height,
              rule,
              ctx,
              color,
              i,
            ),
          );
        case 'actuarial':
          items
            ..add(RectItem(0, -top, width, rule, color: color, info: i))
            ..add(
              RectItem(
                width - rule,
                -top,
                rule,
                top + bottom,
                color: color,
                info: i,
              ),
            );
        case 'phasorangle':
          items
            ..add(
              LineItem(
                0,
                bottom,
                left + 0.4 * ctx.scale,
                -top,
                rule,
                color: color,
                info: i,
              ),
            )
            ..add(
              RectItem(0, bottom - rule, width, rule, color: color, info: i),
            );
        case 'longdiv':
          items
            ..add(RectItem(0, -top, width, rule, color: color, info: i))
            ..add(
              PathItem(
                [
                  MoveTo(0, -top),
                  QuadTo(0.3 * ctx.scale, (bottom - top) / 2, 0, bottom),
                ],
                stroke: rule,
                color: color,
                info: i,
              ),
            );
        case 'top':
          items.add(RectItem(0, -top, width, rule, color: color, info: i));
        case 'bottom':
          items.add(
            RectItem(0, bottom - rule, width, rule, color: color, info: i),
          );
        case 'left':
          items.add(
            RectItem(0, -top, rule, top + bottom, color: color, info: i),
          );
        case 'right':
          items.add(
            RectItem(
              width - rule,
              -top,
              rule,
              top + bottom,
              color: color,
              info: i,
            ),
          );
      }
    }

    // wasysym's \APLnot, \APLcirc, \APLvert: the target struck over the
    // body, centred on it, on its baseline.
    if (notations.contains('overprint') && n.target != null) {
      final over = nodeBox(n.target!, ctx);
      items.addAll(over.itemsAt(left + (body.width - over.width) / 2, 0));
      return Box(
        width,
        math.max(top, over.height),
        math.max(bottom, over.depth),
        items,
      );
    }
    if (n.command == r'\shadowbox') {
      final shadow = math.max(
        0.0,
        ctx.length(n.shadowSize ?? const Dimension(4, LengthUnit.pt)),
      );
      if (shadow > 0) {
        items
          ..add(
            RectItem(
              width,
              -top + shadow,
              shadow,
              top + bottom,
              color: color,
              info: i,
            ),
          )
          ..add(RectItem(shadow, bottom, width, shadow, color: color, info: i));
      }
      return Box(width + shadow, top, bottom + shadow, items);
    }
    var box = Box(width, top, bottom, items);
    final target = n.target;
    if (target != null) {
      final t = nodeBox(target, ctx.sup);
      final dx = width + 0.05 * ctx.scale;
      final shift = body.height + 0.1 * ctx.scale + t.depth;
      box = Box.vbox([(box, 0, 0), (t, -shift, dx)]);
    }
    return box;
  }

  List<DisplayItem> _arrowLine(
    double x1,
    double y1,
    double x2,
    double y2,
    double rule,
    LayoutContext ctx,
    LatexColor? color,
    ItemInfo i,
  ) {
    final angle = math.atan2(y2 - y1, x2 - x1);
    final head = 0.2 * ctx.scale;
    const spread = 0.45;
    final hx1 = x2 - head * math.cos(angle - spread);
    final hy1 = y2 - head * math.sin(angle - spread);
    final hx2 = x2 - head * math.cos(angle + spread);
    final hy2 = y2 - head * math.sin(angle + spread);
    return [
      LineItem(x1, y1, x2, y2, rule, color: color, info: i),
      PathItem(
        [MoveTo(x2, y2), LineTo(hx1, hy1), LineTo(hx2, hy2), const ClosePath()],
        fill: true,
        color: color,
        info: i,
      ),
    ];
  }

  static List<PathCommand> _ellipse(
    double cx,
    double cy,
    double rx,
    double ry,
  ) {
    // Four cubic arcs; k is the standard circle approximation constant.
    const k = 0.5522847498;
    return [
      MoveTo(cx + rx, cy),
      CubicTo(cx + rx, cy + k * ry, cx + k * rx, cy + ry, cx, cy + ry),
      CubicTo(cx - k * rx, cy + ry, cx - rx, cy + k * ry, cx - rx, cy),
      CubicTo(cx - rx, cy - k * ry, cx - k * rx, cy - ry, cx, cy - ry),
      CubicTo(cx + k * rx, cy - ry, cx + rx, cy - k * ry, cx + rx, cy),
      const ClosePath(),
    ];
  }

  static List<PathCommand> _roundedRect(
    double x,
    double y,
    double w,
    double h,
    double r,
  ) {
    final rr = math.min(r, math.min(w, h) / 2);
    const k = 0.5522847498;
    return [
      MoveTo(x + rr, y),
      LineTo(x + w - rr, y),
      CubicTo(x + w - rr + k * rr, y, x + w, y + rr - k * rr, x + w, y + rr),
      LineTo(x + w, y + h - rr),
      CubicTo(
        x + w,
        y + h - rr + k * rr,
        x + w - rr + k * rr,
        y + h,
        x + w - rr,
        y + h,
      ),
      LineTo(x + rr, y + h),
      CubicTo(x + rr - k * rr, y + h, x, y + h - rr + k * rr, x, y + h - rr),
      LineTo(x, y + rr),
      CubicTo(x, y + rr - k * rr, x + rr - k * rr, y, x + rr, y),
      const ClosePath(),
    ];
  }
}

const _cancelCommands = {r'\cancel', r'\bcancel', r'\xcancel'};

/// Whether [n] is one character, through braces, colour and font changes
/// (KaTeX's `isCharacterBox`): the cancel strokes overshoot it vertically.
bool _isCharacterBox(MathNode n) => switch (n) {
  SymbolNode() => true,
  RowNode(nodes: [final only]) => _isCharacterBox(only),
  ColorNode(:final body) || FontNode(:final body) => _isCharacterBox(body),
  _ => false,
};
