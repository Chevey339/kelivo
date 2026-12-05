import 'dart:math' as math;

import '../ast/nodes.dart';
import '../font/path.dart';
import '../parser/result.dart';
import '../source/span.dart';
import 'engine.dart';
import 'items.dart';

/// An axis-aligned rectangle in em (x right, y down, origin on the
/// formula's baseline at its left edge).
final class EmRect {
  /// Creates a rectangle.
  const EmRect(this.left, this.top, this.right, this.bottom);

  /// Left edge.
  final double left;

  /// Top edge (negative above the baseline).
  final double top;

  /// Right edge.
  final double right;

  /// Bottom edge.
  final double bottom;

  /// Width.
  double get width => right - left;

  /// Height.
  double get height => bottom - top;

  /// Whether ([x], [y]) is inside, with [slop] em of tolerance.
  bool contains(double x, double y, {double slop = 0}) =>
      x >= left - slop &&
      x <= right + slop &&
      y >= top - slop &&
      y <= bottom + slop;

  /// The smallest rectangle containing both.
  EmRect union(EmRect o) => EmRect(
    math.min(left, o.left),
    math.min(top, o.top),
    math.max(right, o.right),
    math.max(bottom, o.bottom),
  );

  @override
  String toString() =>
      'EmRect(${left.toStringAsFixed(3)}, ${top.toStringAsFixed(3)}, '
      '${right.toStringAsFixed(3)}, ${bottom.toStringAsFixed(3)})';
}

/// The painted extent of [item], in em.
EmRect itemBounds(DisplayItem item) {
  switch (item) {
    case GlyphItem():
      final m = item.font.metrics(item.glyph);
      final s = item.size;
      final left = item.flipped ? item.advance - m.right * s : m.left * s;
      final right = item.flipped ? item.advance - m.left * s : m.right * s;
      return EmRect(
        item.x + math.min(0, left),
        item.y - m.height * s,
        item.x + math.max(item.advance, right),
        item.y + m.depth * s,
      );
    case RectItem():
      return EmRect(item.x, item.y, item.x + item.width, item.y + item.height);
    case LineItem():
      final t = item.thickness / 2;
      return EmRect(
        math.min(item.x1, item.x2) - t,
        math.min(item.y1, item.y2) - t,
        math.max(item.x1, item.x2) + t,
        math.max(item.y1, item.y2) + t,
      );
    case PathItem():
      return _pathBounds(item.commands);
    case FillItem():
      return _pathBounds(item.commands);
    case TextItem():
      return EmRect(
        item.x,
        item.y - 0.75 * item.size,
        item.x + item.width,
        item.y + 0.25 * item.size,
      );
    case ImageItem():
      return EmRect(item.x, item.y, item.x + item.width, item.y + item.height);
    case CompositeItem():
      return [
        ...item.backdrop,
        ...item.source,
      ].map(itemBounds).fold(_pathBounds(const []), (a, b) => a.union(b));
  }
}

EmRect _pathBounds(List<PathCommand> commands) {
  var r = const EmRect(
    double.infinity,
    double.infinity,
    double.negativeInfinity,
    double.negativeInfinity,
  );
  for (final c in commands) {
    if (c
        case MoveTo(:final x, :final y) ||
            LineTo(:final x, :final y) ||
            QuadTo(:final x, :final y) ||
            CubicTo(:final x, :final y)) {
      r = r.union(EmRect(x, y, x, y));
    }
  }
  return r;
}

/// What is under a point of a formula.
final class MathHit {
  /// Creates a hit.
  const MathHit(this.item, this.info);

  /// The painted item.
  final DisplayItem item;

  /// Its source span, node id, classes and link.
  final ItemInfo info;
}

/// The item under ([x], [y]) em, preferring the smallest one; null when the
/// point is on empty space.
MathHit? hitTestLayout(
  MathLayout layout,
  double x,
  double y, {
  double slop = 0.05,
}) {
  MathHit? best;
  var bestArea = double.infinity;
  for (final item in layout.items) {
    final b = itemBounds(item);
    if (!b.contains(x, y, slop: slop)) continue;
    final area = b.width * b.height;
    if (area < bestArea) {
      bestArea = area;
      best = MathHit(item, item.info);
    }
  }
  return best;
}

/// One selectable piece of a formula: a top-level node and where it is
/// painted.
final class SelectionUnit {
  /// Creates a unit.
  const SelectionUnit(this.node, this.rect, {this.chain = const []});

  /// The node.
  final MathNode node;

  /// Where it is painted (union of its items).
  final EmRect rect;

  /// For [deepSelectionUnits]: the atoms enclosing [node], outermost
  /// (a top-level node) first, ending with [node] itself; each is an atom
  /// of a row inside the one before.
  final List<MathNode> chain;

  /// Its source.
  SourceSpan get span => node.span;
}

/// Every atom of the formula in reading order, those inside fractions,
/// scripts and groups too, with their painted rectangles: finer units for
/// selecting than [selectionUnits]. Nodes that paint nothing are left
/// out.
List<SelectionUnit> deepSelectionUnits(ParseResult result, MathLayout layout) {
  final units = <(MathNode, List<MathNode>)>[];
  void atoms(MathNode n, List<MathNode> outer) {
    if (n is RowNode && !n.braced) {
      for (final c in n.nodes) {
        atoms(c, outer);
      }
      return;
    }
    // Fractions, scripts, roots and \left…\right hold units of their
    // own; anything else is one.
    final parts = switch (n) {
      FracNode(:final numerator, :final denominator) => [
        numerator,
        denominator,
      ],
      ScriptsNode(:final base, :final sub, :final sup) => [?base, ?sub, ?sup],
      SqrtNode(:final index, :final body) => [?index, body],
      LeftRightNode(:final body) => [body],
      RowNode(braced: true) => [n],
      _ => null,
    };
    final chain = [...outer, n];
    if (parts == null) {
      units.add((n, chain));
      return;
    }
    for (final part in parts) {
      if (part is RowNode) {
        for (final c in part.nodes) {
          atoms(c, chain);
        }
      } else {
        atoms(part, chain);
      }
    }
  }

  atoms(result.root, const []);
  units.sort((a, b) => a.$1.span.start.compareTo(b.$1.span.start));
  final rects = List<EmRect?>.filled(units.length, null);
  for (final item in layout.items) {
    final span = item.info.span;
    if (span == null) continue;
    // The innermost unit holding the item: the last one in source order
    // that does.
    for (var i = units.length - 1; i >= 0; i--) {
      final s = units[i].$1.span;
      if (span.start >= s.start &&
          span.end <= s.end &&
          !(s.isEmpty && !span.isEmpty)) {
        final b = itemBounds(item);
        rects[i] = rects[i] == null ? b : rects[i]!.union(b);
        break;
      }
    }
  }
  return [
    for (var i = 0; i < units.length; i++)
      if (rects[i] != null)
        SelectionUnit(units[i].$1, rects[i]!, chain: units[i].$2),
  ];
}

/// The source a selection of [units] from [lo] to [hi] (exclusive)
/// stands for: when its ends sit in different groups, each end widens to
/// the whole structure that holds it in their common group, so the
/// source parses on its own.
SourceSpan selectedSpan(List<SelectionUnit> units, int lo, int hi) {
  final a = units[lo].chain, b = units[hi - 1].chain;
  if (a.isEmpty || b.isEmpty) return units[lo].span.cover(units[hi - 1].span);
  // The depth where the two chains part: their atoms there share a row.
  var d = 0;
  while (d < a.length - 1 && d < b.length - 1 && identical(a[d], b[d])) {
    d++;
  }
  // Inside one structure but in different rows of it (numerator and
  // denominator): the structure itself.
  if (d > 0 && !identical(_rowOf(a[d - 1], a[d]), _rowOf(a[d - 1], b[d]))) {
    return a[d - 1].span;
  }
  return a[d].span.cover(b[d].span);
}

/// The row of [structure] that holds [atom], or null.
MathNode? _rowOf(MathNode structure, MathNode atom) {
  for (final c in structure.children) {
    if (c.span.start <= atom.span.start && atom.span.end <= c.span.end) {
      return c;
    }
  }
  return null;
}

/// The formula's top-level nodes with their painted rectangles, in source
/// order. Nodes that paint nothing (spaces, `\label`) are left out.
List<SelectionUnit> selectionUnits(ParseResult result, MathLayout layout) {
  final nodes = <MathNode>[];
  void flatten(MathNode n) {
    if (n is RowNode && !n.braced) {
      n.nodes.forEach(flatten);
    } else {
      nodes.add(n);
    }
  }

  flatten(result.root);
  final rects = List<EmRect?>.filled(nodes.length, null);
  for (final item in layout.items) {
    final span = item.info.span;
    if (span == null) continue;
    for (var i = 0; i < nodes.length; i++) {
      final s = nodes[i].span;
      if (span.start >= s.start &&
          span.end <= s.end &&
          !(s.isEmpty && !span.isEmpty)) {
        final b = itemBounds(item);
        rects[i] = rects[i] == null ? b : rects[i]!.union(b);
        break;
      }
    }
  }
  return [
    for (var i = 0; i < nodes.length; i++)
      if (rects[i] != null) SelectionUnit(nodes[i], rects[i]!),
  ];
}

/// A navigable part of a formula: a node and the parts inside it (a
/// fraction's numerator and denominator, a root's radicand, a row's
/// atoms), for screen-reader trees and keyboard navigation.
final class MathPart {
  /// Creates a part.
  const MathPart(this.node, this.children);

  /// The node.
  final MathNode node;

  /// The parts inside, in source order.
  final List<MathPart> children;

  /// Its source.
  SourceSpan get span => node.span;
}

/// The formula's top-level parts, each with its nested parts. Unbraced
/// rows are flattened; a braced group of one node is that node; spaces and
/// breaks are left out.
List<MathPart> mathParts(ParseResult result) => _partsOf(result.root.nodes);

List<MathPart> _partsOf(Iterable<MathNode> nodes) {
  final out = <MathPart>[];
  for (final n in nodes) {
    if (n is RowNode && !n.braced) {
      out.addAll(_partsOf(n.nodes));
      continue;
    }
    final part = _part(n);
    if (part != null) out.add(part);
  }
  return out;
}

MathPart? _part(MathNode n) {
  if (n is SpaceNode || n is BreakNode || n is LineBreakNode) return null;
  var node = n;
  while (node is RowNode && node.nodes.length == 1) {
    node = node.nodes.single;
  }
  if (node is RowNode) {
    if (node.nodes.isEmpty) return null;
    return MathPart(node, _partsOf(node.nodes));
  }
  if (node is SymbolNode || node is TextNode) return MathPart(node, const []);
  final children = <MathPart>[];
  for (final c in node.children) {
    final p = _part(c);
    if (p != null) children.add(p);
  }
  // A wrapper with one part inside (colour, font) is that part.
  if (children.length == 1 &&
      (node is ColorNode ||
          node is FontNode ||
          node is StyleNode ||
          node is ClassNode ||
          node is HtmlNode ||
          node is TextGroupNode)) {
    return MathPart(node, children.single.children);
  }
  return MathPart(node, children);
}
