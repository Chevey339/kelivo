import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../core/ast/nodes.dart';
import '../../core/text_index/text_index.dart';
import '../../core/serialize/to_plain_text.dart';
import '../extensions/registry.dart';
import '../interfaces/renderers.dart';
import '../selection/selectable_span_adapter.dart';
import '../theme/markstream_theme.dart';
import 'fitted_math.dart';
import 'inline_code_capsule.dart';
import 'link_pointer.dart';
import 'optical_baseline.dart';
import 'html_style.dart';
import 'shifted_baseline.dart';
import 'source_highlights.dart';
import '../../core/serialize/to_html.dart' show isSafeHtmlUrl;

typedef LinkRecognizerBuilder =
    TapGestureRecognizer Function(LinkNode, VoidCallback);

class InlineSpanBuilder {
  const InlineSpanBuilder({
    required this.theme,
    required this.extensions,
    required this.renderingContext,
    required this.recognizerFor,
    this.mathRenderer,
    this.imageBuilder,
    this.linkHandler,
    this.highlights = SourceHighlights.empty,
  });
  final MarkstreamTheme theme;
  final MarkstreamExtensions extensions;
  final MarkstreamRenderContext Function(BuildContext, bool) renderingContext;
  final LinkRecognizerBuilder recognizerFor;
  final MathRenderer? mathRenderer;
  final ImageBuilder? imageBuilder;
  final LinkHandler? linkHandler;
  final SourceHighlights highlights;

  InlineSpan build(
    BuildContext context,
    InlineNode node,
    TextStyle style, {
    required bool streaming,
    LinkNode? link,
    List<TextSegment>? projection,
  }) {
    final custom = extensions.inlineBuilderFor(node);
    if (custom != null) {
      final rendered = custom(
        context,
        node,
        renderingContext(context, streaming),
      );
      projection?.addAll(rendered.segments);
      return highlights.customInline(
        rendered.span,
        node.span,
        rendered.segments,
      );
    }
    void emit(String text, MarkdownNode source) => projection?.add(
      TextSegment(text: text, sourceSpan: source.span, node: source),
    );
    VoidCallback? openLink(LinkNode? target) =>
        target == null || linkHandler == null
        ? null
        : () => unawaited(
            Future<void>.sync(() => linkHandler!.open(context, target)),
          );
    final onTap = openLink(link);
    final pointer = onTap == null ? null : LinkPointerScope.maybeOf(context);
    MarkstreamLinkTarget? resolveTarget() =>
        pointer?.resolve(context, link!.destination);
    TextSpan textSpan(String text) {
      if (onTap == null) return TextSpan(text: text, style: style);
      final target = resolveTarget();
      final recognizer = recognizerFor(link!, onTap)
        ..onSecondaryTapUp = target == null
            ? null
            : (details) =>
                  pointer!.showMenu(resolveTarget, details.globalPosition);
      return TextSpan(
        text: text,
        style: style,
        mouseCursor: SystemMouseCursors.click,
        recognizer: recognizer,
        onEnter: target == null
            ? null
            : (event) => pointer!.onEnter(target.displayUrl, event.position),
        onExit: target == null ? null : (_) => pointer!.onExit(),
      );
    }

    InlineSpan children(
      List<InlineNode> nodes,
      TextStyle childStyle, {
      LinkNode? target,
    }) => TextSpan(
      style: childStyle,
      children: [
        for (final child in nodes)
          build(
            context,
            child,
            childStyle,
            streaming: streaming,
            link: target ?? link,
            projection: projection,
          ),
      ],
    );
    // RichText scales WidgetSpans; their text must not scale a second time.
    Widget unscaled(Widget child) =>
        MediaQuery.textScalerOf(context) == TextScaler.noScaling
        ? child
        : MediaQuery.withNoTextScaling(child: child);
    WidgetSpan atom(Widget child, String selectedText) {
      child = highlights.atom(node.span, child);
      Widget selected = SelectableSpanAdapter(
        selectedText: selectedText,
        mouseCursor: onTap == null
            ? SystemMouseCursors.text
            : SystemMouseCursors.click,
        child: onTap == null ? child : IgnorePointer(child: child),
      );
      if (onTap != null)
        selected = MouseRegion(
          cursor: SystemMouseCursors.click,
          child: InlineLinkRegion(
            resolveTarget: resolveTarget,
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: selected,
          ),
        );
      return WidgetSpan(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        child: unscaled(selected),
      );
    }

    WidgetSpan codeAtom(
      String value, {
      bool keyboard = false,
      List<TextSegment>? segments,
    }) {
      final codeTheme = keyboard ? theme.keyboard : theme.inlineCode;
      Widget capsule = InlineCodeCapsule(
        text: value,
        textSpan: segments == null
            ? null
            : extensions.literalSpanBuilder?.call(
                context,
                TextSpan(text: value, style: codeTheme.text),
                segments,
              ),
        mouseCursor: onTap == null
            ? SystemMouseCursors.text
            : SystemMouseCursors.click,
        style: codeTheme.text,
        backgroundColor: codeTheme.backgroundColor,
        borderColor: codeTheme.borderColor,
        padding: codeTheme.padding,
        radius: codeTheme.radius,
        border: keyboard
            ? Border(
                top: BorderSide(color: codeTheme.borderColor),
                left: BorderSide(color: codeTheme.borderColor),
                right: BorderSide(color: codeTheme.borderColor),
                bottom: BorderSide(color: codeTheme.borderColor, width: 1.5),
              )
            : null,
      );
      if (onTap != null)
        capsule = MouseRegion(
          cursor: SystemMouseCursors.click,
          child: InlineLinkRegion(
            resolveTarget: resolveTarget,
            onTap: onTap,
            child: capsule,
          ),
        );
      if (!codeTheme.alignToLineMiddle) {
        capsule = OpticalBaseline(
          center: codeTheme.opticalCenter,
          child: capsule,
        );
      }
      return WidgetSpan(
        alignment: codeTheme.alignToLineMiddle
            ? PlaceholderAlignment.middle
            : PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        child: unscaled(highlights.atom(node.span, capsule)),
      );
    }

    if (node is TextNode) {
      emit(node.text, node);
      final span = textSpan(node.text);
      if (highlights.isEmpty) return span;
      return highlights.text(span, [
        TextSegment(text: node.text, sourceSpan: node.span, node: node),
      ]);
    }
    if (node is LineBreakNode) {
      emit(node.hard ? "\n" : " ", node);
      return textSpan(node.hard ? '\n' : ' ');
    }
    if (node is EmphasisNode)
      return children(
        node.children,
        node.strong
            ? style.copyWith(fontWeight: theme.strongWeight)
            : style.copyWith(fontStyle: FontStyle.italic),
      );
    if (node is StrikethroughNode)
      return children(
        node.children,
        style.copyWith(
          decoration: TextDecoration.combine([
            if (style.decoration != null) style.decoration!,
            TextDecoration.lineThrough,
          ]),
        ),
      );
    if (node is HighlightNode)
      return children(node.children, highlightedTextStyle(style, theme));
    if (node is LinkNode)
      return children(node.children, style.merge(theme.link), target: node);
    if (node is CodeSpanNode) {
      for (final fragment in node.children) emit(fragment.text, fragment);
      return codeAtom(
        node.code,
        segments: [
          for (final part in node.children)
            TextSegment(text: part.text, sourceSpan: part.span, node: part),
        ],
      );
    }
    if (node is MathInlineNode) {
      emit(toPlainText(node), node);
      final mathStyle = style.copyWith(
        fontSize:
            (style.fontSize ?? theme.body.fontSize!) * theme.inlineMathScale,
      );
      final child =
          mathRenderer?.build(
            context,
            node.tex,
            style: mathStyle,
            displayMode: false,
            closed: node.closed,
          ) ??
          Text(node.tex, style: mathStyle);
      return atom(BaselineFittedBox(child: child), toPlainText(node));
    }
    if (node is ImageNode) {
      final alt = node.children.map(toPlainText).join();
      emit(alt, node);
      final child =
          imageBuilder?.build(context, node, theme) ?? Text(alt, style: style);
      return atom(
        ClipRRect(
          borderRadius: BorderRadius.circular(theme.imageRadius),
          child: child,
        ),
        alt,
      );
    }
    if (node is HtmlElementNode) {
      if (node.tag == 'br') {
        emit('\n', node);
        return TextSpan(text: '\n', style: style);
      }
      final htmlStyle = htmlTextStyle(node, style, theme);
      if (node.tag == 'a') {
        final href = node.attributes['href'];
        return children(
          node.children,
          href != null && isSafeHtmlUrl(href)
              ? htmlStyle.merge(theme.link)
              : htmlStyle,
          target: href != null && isSafeHtmlUrl(href)
              ? LinkNode(
                  span: node.span,
                  destination: href,
                  children: node.children,
                  title: node.attributes['title'],
                )
              : link,
        );
      }
      if (node.tag == 'img') {
        final alt = node.attributes['alt'] ?? '';
        final src = node.attributes['src'];
        emit(alt, node);
        if (src == null || !isSafeHtmlUrl(src, image: true))
          return TextSpan(text: alt, style: htmlStyle);
        final image = ImageNode(
          span: node.span,
          destination: src,
          title: node.attributes['title'],
          children: [TextNode(span: node.span, text: alt)],
        );
        double? dimension(String name) {
          final value = double.tryParse(node.attributes[name] ?? '');
          return value != null && value.isFinite && value > 0
              ? value.clamp(1, 4096)
              : null;
        }

        return atom(
          ClipRRect(
            borderRadius: BorderRadius.circular(theme.imageRadius),
            child: SizedBox(
              width: dimension('width'),
              height: dimension('height'),
              child:
                  imageBuilder?.build(context, image, theme) ??
                  Text(alt, style: htmlStyle),
            ),
          ),
          alt,
        );
      }
      if (node.tag == 'code' || node.tag == 'kbd') {
        final code = plainTextIndex(node);
        projection?.addAll(
          code.entries.map(
            (entry) => TextSegment(
              text: entry.segment.text,
              sourceSpan: entry.sourceSpan,
              node: node,
            ),
          ),
        );
        return codeAtom(code.text, keyboard: node.tag == 'kbd');
      }
      if (node.tag == 'sub' || node.tag == 'sup') {
        emit(toPlainText(node), node);
        final fontSize = htmlStyle.fontSize ?? theme.body.fontSize ?? 15.5;
        return atom(
          ShiftedBaseline(
            shift: fontSize * (node.tag == 'sup' ? .35 : -.2),
            child: Text.rich(
              TextSpan(
                children: [
                  for (final child in node.children)
                    build(
                      context,
                      child,
                      htmlStyle.copyWith(fontSize: fontSize * .75),
                      streaming: streaming,
                      link: link,
                    ),
                ],
              ),
              style: htmlStyle.copyWith(fontSize: fontSize * .75),
            ),
          ),
          toPlainText(node),
        );
      }
      return children(node.children, htmlStyle);
    }
    return children(node.children.cast<InlineNode>(), style);
  }
}
