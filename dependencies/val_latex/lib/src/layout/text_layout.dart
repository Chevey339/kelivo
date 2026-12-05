part of 'engine.dart';

extension on _Engine {
  /// Lays out a text-mode row: runs of text, spaces, font changes, and
  /// math islands (`$…$`).
  Box _textGroup(RowNode body, LayoutContext ctx) {
    final boxes = <Box>[];
    for (final n in body.nodes) {
      boxes.add(_textNode(n, ctx));
    }
    if (boxes.isEmpty) return const Box.empty();
    return Box.hbox(boxes);
  }

  /// One node inside text mode.
  Box _textNode(MathNode n, LayoutContext ctx) {
    switch (n) {
      case TextNode(:final text):
        return _shapeText(text, _effectiveTextFont(ctx), ctx, info(n));
      case VerbNode(:final text, :final starred):
        final shown = starred ? text.replaceAll(' ', '␣') : text;
        return _shapeText(
          shown,
          const TextFont(family: TextFamily.mono),
          ctx,
          info(n),
        );
      case SpaceNode():
        return _space(n, ctx);
      case RowNode(:final braced, :final nodes):
        if (braced) return _textGroup(n, ctx);
        // A math island inside text.
        final mathCtx = ctx.copyWith(textMode: false, style: MathStyle.text);
        return row(nodes, mathCtx);
      case FontNode(:final font, :final body):
        final inner = _withFont(ctx, font);
        return body is RowNode
            ? _textGroup(body, inner)
            : _textNode(body, inner);
      case ColorNode(:final color, :final body):
        final inner = ctx.copyWith(color: color);
        return body is RowNode
            ? _textGroup(body, inner)
            : _textNode(body, inner);
      case SizeNode(:final size, :final body):
        return _textGroup(
          body,
          ctx.copyWith(sizeMultiplier: _Engine._sizeMultipliers[size]),
        );
      case StyleNode(:final body):
        return _textGroup(body, ctx);
      case TextGroupNode(:final body):
        return _textGroup(body, ctx);
      case SymbolNode(:final text):
        return _shapeText(text, _effectiveTextFont(ctx), ctx, info(n));
      case HtmlNode(:final attribute, :final value, :final body):
        return _textNode(body, ctx).decorate(
          addClass: attribute == 'class' ? value : '$attribute:$value',
        );
      case LinkNode(:final url, :final body):
        return _textNode(body, ctx).decorate(link: url);
      case BreakNode() || LineBreakNode() || CellColorNode():
        return const Box.empty();
      default:
        // Math constructs used inside text are laid out as math.
        final mathCtx = ctx.copyWith(textMode: false, style: MathStyle.text);
        return nodeBox(n, mathCtx);
    }
  }

  TextFont _effectiveTextFont(LayoutContext ctx) => ctx.textFont;
}
