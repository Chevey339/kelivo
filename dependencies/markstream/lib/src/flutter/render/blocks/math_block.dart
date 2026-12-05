import 'package:flutter/widgets.dart';

import '../../../core/ast/nodes.dart';
import '../../../core/text_index/text_index.dart';
import '../../../core/serialize/to_plain_text.dart';
import '../../selection/selectable_span_adapter.dart';
import '../../selection/selection_controller.dart';
import '../../theme/markstream_theme.dart';
import '../source_highlights.dart';

class MarkstreamMathBlock extends StatelessWidget {
  const MarkstreamMathBlock({
    super.key,
    required this.node,
    required this.theme,
    required this.child,
    this.exporting = false,
  });
  final BlockNode node;
  final MarkstreamTheme theme;
  final Widget child;
  final bool exporting;
  @override
  Widget build(BuildContext context) {
    final sourceText = toPlainText(node);
    return MarkstreamSelectionFragment(
      node: node,
      segments: [
        TextSegment(text: sourceText, sourceSpan: node.span, node: node),
      ],
      child: SourceHighlightScope.of(context).atom(
        node.span,
        SelectableSpanAdapter(
          selectedText: sourceText,
          child: SelectionContainer.disabled(
            child: exporting
                ? Padding(
                    padding: theme.mathPadding,
                    child: Center(
                      child: FittedBox(fit: BoxFit.scaleDown, child: child),
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) => SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      primary: false,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minWidth: constraints.hasBoundedWidth
                              ? constraints.maxWidth
                              : 0,
                        ),
                        child: Padding(
                          // Glyphs can paint slightly beyond their TeX layout bounds.
                          // Keep their vertical breathing room inside the scroll clip.
                          padding: theme.mathPadding,
                          child: Center(child: child),
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
