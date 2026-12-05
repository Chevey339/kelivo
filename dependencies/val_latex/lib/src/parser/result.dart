import '../ast/nodes.dart';
import '../diagnostics.dart';
import '../source/span.dart';

/// The outcome of parsing one formula.
final class ParseResult {
  /// Creates a result.
  ParseResult({
    required this.source,
    required this.root,
    required this.diagnostics,
    this.tag,
    this.label,
    this.noNumber = false,
    this.incomplete = false,
    this.tagForm,
  });

  /// The source, with the map back to the caller's string.
  final SourceText source;

  /// The formula.
  final RowNode root;

  /// Problems found, in source order of discovery.
  final List<Diagnostic> diagnostics;

  /// `\tag` of the formula (outside any environment), if any.
  final TagNode? tag;

  /// `\label` of the formula, if any.
  final String? label;

  /// mathtools' `\usetagform` in force at the end of the formula: how its
  /// equation numbers, `\tag`s and `\eqref`s are drawn. Null: `(1)`.
  final TagForm? tagForm;

  /// `\notag` / `\nonumber` was used outside any environment.
  final bool noNumber;

  /// The input ended before something was finished (an unclosed group,
  /// environment or `\left`, a missing argument, a half-typed command).
  /// Normal while text is still streaming in.
  final bool incomplete;

  /// Whether any diagnostic is an error.
  bool get hasErrors => diagnostics.any((d) => d.severity == Severity.error);

  /// The errors only.
  Iterable<Diagnostic> get errors =>
      diagnostics.where((d) => d.severity == Severity.error);

  /// The tree as an s-expression (see [MathNode.dump]).
  String dump() => root.dump();

  // An identity map: much cheaper to fill than an Expando.
  Map<MathNode, String>? _ids;

  /// A stable identifier for [node].
  ///
  /// Ids are built from node kind and source position, so a node keeps its
  /// id when more input is appended after it (streaming) and when the same
  /// source is parsed again. Throws if [node] is not in this tree.
  String idOf(MathNode node) {
    final ids = _ids ??= _assignIds();
    final id = ids[node];
    if (id == null) throw ArgumentError('node is not part of this tree');
    return id;
  }

  Map<MathNode, String> _assignIds() {
    final ids = Map<MathNode, String>.identity();
    final seen = <String, int>{};
    void visit(MathNode node, int depth) {
      final base = '${node.kind}@${node.span.start}:$depth';
      final n = seen[base] = (seen[base] ?? 0) + 1;
      ids[node] = n == 1 ? base : '$base#$n';
      for (final child in node.children) {
        visit(child, depth + 1);
      }
      if (node is ArrayNode) {
        for (final row in node.rows) {
          if (row.tag != null) visit(row.tag!, depth + 1);
        }
      }
    }

    visit(root, 0);
    if (tag != null) visit(tag!, 0);
    return ids;
  }

  /// The nodes from the root down to the node with [id] (see [idOf]),
  /// inclusive; empty when no node has that id.
  List<MathNode> pathTo(String id) {
    final ids = _ids ??= _assignIds();
    final path = <MathNode>[];
    bool visit(MathNode node) {
      path.add(node);
      if (ids[node] == id) return true;
      for (final child in node.children) {
        if (visit(child)) return true;
      }
      if (node is ArrayNode) {
        for (final row in node.rows) {
          if (row.tag != null && visit(row.tag!)) return true;
        }
      }
      path.removeLast();
      return false;
    }

    if (visit(root)) return path;
    if (tag != null && visit(tag!)) return path;
    return const [];
  }

  /// The node with [id], or null.
  MathNode? nodeById(String id) {
    final p = pathTo(id);
    return p.isEmpty ? null : p.last;
  }

  /// Maps [span] (into the normalized source) back to the original string.
  SourceSpan originalSpan(SourceSpan span) => source.originalSpan(span);
}

/// mathtools' `\newtagform{name}[format]{left}{right}`.
final class TagForm {
  /// Creates a tag form.
  const TagForm(this.name, this.left, this.right, {this.format});

  /// Its name.
  final String name;

  /// Text before the number.
  final RowNode left;

  /// Text after the number.
  final RowNode right;

  /// The text font command applied to the number (`\textbf`), if any.
  final String? format;
}
