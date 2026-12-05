import 'dart:math' as math;

import '../ast/values.dart';
import 'items.dart';

/// A laid-out piece of a formula: a size and the items that paint it.
///
/// All lengths are in em of the base font size. [height] is above the
/// baseline, [depth] below it (both usually ≥ 0). Items are positioned
/// relative to the box origin: left edge, on the baseline, y down.
final class Box {
  /// Creates a box.
  const Box(
    this.width,
    this.height,
    this.depth,
    this.items, {
    this.italic = 0,
    this.skew = 0,
  });

  /// An empty box of the given size.
  const Box.empty({double width = 0, double height = 0, double depth = 0})
    : this(width, height, depth, const []);

  /// Horizontal space of [width].
  const Box.kern(double width) : this(width, 0, 0, const []);

  /// Advance width.
  final double width;

  /// Extent above the baseline.
  final double height;

  /// Extent below the baseline.
  final double depth;

  /// Italic correction of the last glyph (for script placement).
  final double italic;

  /// Horizontal accent offset (top accent attachment minus centre).
  final double skew;

  /// Painted items.
  final List<DisplayItem> items;

  /// Height plus depth.
  double get totalHeight => height + depth;

  /// This box raised by [amount] (negative lowers).
  Box raise(double amount) => Box(
    width,
    height + amount,
    depth - amount,
    [for (final i in items) i.translate(0, -amount)],
    italic: italic,
    skew: skew,
  );

  /// This box with different dimensions but the same items.
  Box withSize({
    double? width,
    double? height,
    double? depth,
    double? italic,
    double? skew,
  }) => Box(
    width ?? this.width,
    height ?? this.height,
    depth ?? this.depth,
    items,
    italic: italic ?? this.italic,
    skew: skew ?? this.skew,
  );

  /// This box with no items (phantom).
  Box get invisible => Box(width, height, depth, const [], italic: italic);

  /// Items moved by [dx], [dy].
  Iterable<DisplayItem> itemsAt(double dx, double dy) =>
      dx == 0 && dy == 0 ? items : items.map((i) => i.translate(dx, dy));

  /// Marks every item as one left-to-right island (see [ItemInfo.island]).
  Box island(int id) => Box(
    width,
    height,
    depth,
    [for (final i in items) _withInfo(i, i.info.inIsland(id))],
    italic: italic,
    skew: skew,
  );

  static DisplayItem _withInfo(DisplayItem i, ItemInfo info) => switch (i) {
    GlyphItem() => GlyphItem(
      i.font,
      i.glyph,
      i.x,
      i.y,
      i.size,
      mirrorable: i.mirrorable,
      flipped: i.flipped,
      color: i.color,
      info: info,
    ),
    RectItem() => RectItem(
      i.x,
      i.y,
      i.width,
      i.height,
      color: i.color,
      info: info,
    ),
    LineItem() => LineItem(
      i.x1,
      i.y1,
      i.x2,
      i.y2,
      i.thickness,
      dashed: i.dashed,
      color: i.color,
      info: info,
    ),
    PathItem() => PathItem(
      i.commands,
      stroke: i.stroke,
      fill: i.fill,
      source: i.source,
      color: i.color,
      info: info,
    ),
    TextItem() => TextItem(
      i.text,
      i.font,
      i.x,
      i.y,
      i.size,
      i.width,
      glyphs: i.glyphs,
      rtl: i.rtl,
      reflected: i.reflected,
      color: i.color,
      info: info,
    ),
    ImageItem() => ImageItem(
      i.source,
      i.x,
      i.y,
      i.width,
      i.height,
      alt: i.alt,
      reflected: i.reflected,
      info: info,
    ),
    FillItem() => FillItem(
      i.commands,
      i.fill,
      clip: i.clip,
      color: i.color,
      info: info,
    ),
    CompositeItem() => CompositeItem(
      i.backdrop,
      i.source,
      i.mode,
      color: i.color,
      info: info,
    ),
  };

  /// Applies [color] to items without a colour and adds metadata.
  Box decorate({LatexColor? color, String? addClass, String? link}) => Box(
    width,
    height,
    depth,
    [
      for (final i in items)
        i.decorate(color: color, addClass: addClass, link: link),
    ],
    italic: italic,
    skew: skew,
  );

  /// Places [boxes] side by side on a common baseline.
  static Box hbox(List<Box> boxes) {
    if (boxes.length == 1) return boxes.single;
    var x = 0.0;
    var h = 0.0, d = 0.0;
    final items = <DisplayItem>[];
    for (final b in boxes) {
      items.addAll(b.itemsAt(x, 0));
      x += b.width;
      h = math.max(h, b.height);
      d = math.max(d, b.depth);
    }
    return Box(x, h, d, items, italic: boxes.isEmpty ? 0 : boxes.last.italic);
  }

  /// Stacks [children] vertically. Each child is (box, baseline shift down
  /// from the result's baseline, x offset). The result's baseline is 0.
  static Box vbox(List<(Box, double, double)> children, {double? width}) {
    var h = 0.0, d = 0.0, w = 0.0;
    final items = <DisplayItem>[];
    for (final (b, shift, dx) in children) {
      items.addAll(b.itemsAt(dx, shift));
      h = math.max(h, b.height - shift);
      d = math.max(d, b.depth + shift);
      w = math.max(w, dx + b.width);
    }
    return Box(width ?? w, h, d, items);
  }

  @override
  String toString() =>
      'Box(w: ${width.toStringAsFixed(3)}, h: ${height.toStringAsFixed(3)}, '
      'd: ${depth.toStringAsFixed(3)}, ${items.length} items)';
}
