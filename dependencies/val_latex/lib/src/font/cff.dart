import 'path.dart';
import 'reader.dart';
import 'variations.dart';

/// A CFF INDEX: [count] items of data. A CFF2 INDEX ([cff2]) counts its
/// items in 32 bits.
final class _Index {
  _Index(this.reader, this.start, {bool cff2 = false}) {
    final countSize = cff2 ? 4 : 2;
    count = cff2 ? reader.u32(start) : reader.u16(start);
    if (count == 0) {
      end = start + countSize;
      return;
    }
    offSize = reader.u8(start + countSize);
    _offsetsStart = start + countSize + 1;
    _dataStart = _offsetsStart + (count + 1) * offSize - 1;
    end = _dataStart + reader.uN(_offsetsStart + count * offSize, offSize);
  }

  final FontReader reader;
  final int start;
  late final int count;
  late final int end;
  int offSize = 0;
  int _offsetsStart = 0;
  int _dataStart = 0;

  /// (start, end) byte range of item [i].
  (int, int) item(int i) {
    if (i < 0 || i >= count) {
      throw FontFormatException('CFF INDEX item $i out of range ($count)');
    }
    final a = reader.uN(_offsetsStart + i * offSize, offSize);
    final b = reader.uN(_offsetsStart + (i + 1) * offSize, offSize);
    return (_dataStart + a, _dataStart + b);
  }
}

/// Parses a CFF DICT into operator → operands. Two-byte operators are keyed
/// as `1200 + second byte`.
///
/// A CFF2 DICT may `blend` its operands; [regionCount] gives the regions
/// of an item variation data (`vsindex`), and blended values are kept at
/// the default.
Map<int, List<double>> _parseDict(
  FontReader r,
  int start,
  int end, {
  int Function(int vsindex)? regionCount,
}) {
  final dict = <int, List<double>>{};
  final operands = <double>[];
  var vsindex = 0;
  var i = start;
  while (i < end) {
    final b0 = r.u8(i);
    if (b0 == 23 && regionCount != null) {
      // blend: n defaults, n × regions deltas, n.
      i++;
      if (operands.isEmpty) continue;
      final n = operands.removeLast().toInt();
      final keep = operands.length - n * regionCount(vsindex);
      if (n >= 0 && keep >= n) operands.removeRange(keep, operands.length);
    } else if (b0 <= 24) {
      var op = b0;
      i++;
      if (b0 == 12) {
        op = 1200 + r.u8(i);
        i++;
      }
      if (op == 22 && operands.isNotEmpty) vsindex = operands.last.toInt();
      dict[op] = List.of(operands);
      operands.clear();
    } else if (b0 == 28) {
      operands.add(r.i16(i + 1).toDouble());
      i += 3;
    } else if (b0 == 29) {
      operands.add(r.i32(i + 1).toDouble());
      i += 5;
    } else if (b0 == 30) {
      final (value, next) = _parseReal(r, i + 1);
      operands.add(value);
      i = next;
    } else if (b0 >= 32 && b0 <= 246) {
      operands.add((b0 - 139).toDouble());
      i++;
    } else if (b0 >= 247 && b0 <= 250) {
      operands.add(((b0 - 247) * 256 + r.u8(i + 1) + 108).toDouble());
      i += 2;
    } else if (b0 >= 251 && b0 <= 254) {
      operands.add((-(b0 - 251) * 256 - r.u8(i + 1) - 108).toDouble());
      i += 2;
    } else {
      throw FontFormatException('Invalid CFF DICT byte $b0');
    }
  }
  return dict;
}

(double, int) _parseReal(FontReader r, int start) {
  final b = StringBuffer();
  var i = start;
  const digits = '0123456789.';
  while (true) {
    final byte = r.u8(i++);
    for (final nibble in [byte >> 4, byte & 0xF]) {
      if (nibble <= 10) {
        b.write(digits[nibble]);
      } else if (nibble == 11) {
        b.write('E');
      } else if (nibble == 12) {
        b.write('E-');
      } else if (nibble == 14) {
        b.write('-');
      } else if (nibble == 15) {
        return (double.tryParse(b.toString()) ?? 0, i);
      }
    }
  }
}

/// The FontMatrix (`12 7`) of [dict], or null.
List<double>? _matrixOf(Map<int, List<double>> dict) {
  final m = dict[1207];
  return m == null || m.length < 6 ? null : m.sublist(0, 6);
}

/// [a] then [b], as PostScript matrices [xx xy yx yy tx ty].
List<double> _multiply(List<double> a, List<double> b) => [
  a[0] * b[0] + a[1] * b[2],
  a[0] * b[1] + a[1] * b[3],
  a[2] * b[0] + a[3] * b[2],
  a[2] * b[1] + a[3] * b[3],
  a[4] * b[0] + a[5] * b[2] + b[4],
  a[4] * b[1] + a[5] * b[3] + b[5],
];

/// [path] in font units of [unitsPerEm] through FontMatrix [m] (which
/// maps charstring units to em), unchanged when [m] is the usual
/// `1/unitsPerEm` scale.
GlyphPath applyFontMatrix(GlyphPath path, List<double>? m, int unitsPerEm) {
  if (m == null) return path;
  final u = unitsPerEm.toDouble();
  final xx = m[0] * u, xy = m[1] * u, yx = m[2] * u, yy = m[3] * u;
  final tx = m[4] * u, ty = m[5] * u;
  const eps = 1e-9;
  if ((xx - 1).abs() < eps &&
      (yy - 1).abs() < eps &&
      xy.abs() < eps &&
      yx.abs() < eps &&
      tx.abs() < eps &&
      ty.abs() < eps) {
    return path;
  }
  (double, double) map(double x, double y) =>
      (xx * x + yx * y + tx, xy * x + yy * y + ty);
  return GlyphPath([
    for (final c in path.commands)
      switch (c) {
        MoveTo(:final x, :final y) => () {
          final (a, b) = map(x, y);
          return MoveTo(a, b) as PathCommand;
        }(),
        LineTo(:final x, :final y) => () {
          final (a, b) = map(x, y);
          return LineTo(a, b) as PathCommand;
        }(),
        QuadTo() => () {
          final (a, b) = map(c.cx, c.cy);
          final (d, e) = map(c.x, c.y);
          return QuadTo(a, b, d, e) as PathCommand;
        }(),
        CubicTo() => () {
          final (a, b) = map(c.c1x, c.c1y);
          final (d, e) = map(c.c2x, c.c2y);
          final (f, g) = map(c.x, c.y);
          return CubicTo(a, b, d, e, f, g) as PathCommand;
        }(),
        ClosePath() => c,
      },
  ]);
}

/// A CFF (version 1) font program: glyph outlines from Type 2 charstrings.
final class CffFont {
  /// Parses the `CFF ` table at [offset].
  CffFont(this._r, int offset) {
    final hdrSize = _r.u8(offset + 2);
    final nameIndex = _Index(_r, offset + hdrSize);
    final topDictIndex = _Index(_r, nameIndex.end);
    final stringIndex = _Index(_r, topDictIndex.end);
    _globalSubrs = _Index(_r, stringIndex.end);
    final (tdStart, tdEnd) = topDictIndex.item(0);
    final top = _parseDict(_r, tdStart, tdEnd);
    _topMatrix = _matrixOf(top);
    final charStringsOffset = top[17]?.first.toInt();
    if (charStringsOffset == null) {
      throw const FontFormatException('CFF has no CharStrings');
    }
    _charStrings = _Index(_r, offset + charStringsOffset);
    final fdArrayOffset = top[1236]?.first.toInt();
    if (fdArrayOffset != null) {
      // CID-keyed font: each glyph picks a private DICT through FDSelect.
      final fdArray = _Index(_r, offset + fdArrayOffset);
      for (var i = 0; i < fdArray.count; i++) {
        final (s, e) = fdArray.item(i);
        final fd = _parseDict(_r, s, e);
        _privates.add(_privateFrom(fd, offset));
        _fdMatrices.add(_matrixOf(fd));
      }
      final fdSelect = top[1237]?.first.toInt();
      if (fdSelect != null) _fdSelect = _parseFdSelect(offset + fdSelect);
    } else {
      _privates.add(_privateFrom(top, offset));
    }
  }

  final FontReader _r;
  late final _Index _globalSubrs;
  late final _Index _charStrings;
  final List<_Index?> _privates = [];
  List<int>? _fdSelect;
  List<double>? _topMatrix;
  final List<List<double>?> _fdMatrices = [];

  /// The FontMatrix of glyph [gid]: the top DICT's, after a CID font's
  /// FD one (CFF spec 9; FreeType concatenates them so); null when none
  /// is given.
  List<double>? fontMatrix(int gid) {
    final fd = _fdSelect == null || gid >= _fdSelect!.length
        ? 0
        : _fdSelect![gid];
    final fdm = fd < _fdMatrices.length ? _fdMatrices[fd] : null;
    final top = _topMatrix;
    if (fdm == null) return top;
    if (top == null) return fdm;
    return _multiply(fdm, top);
  }

  /// Number of glyphs.
  int get glyphCount => _charStrings.count;

  _Index? _privateFrom(Map<int, List<double>> dict, int cffOffset) {
    final priv = dict[18];
    if (priv == null || priv.length < 2) return null;
    final size = priv[0].toInt();
    final start = cffOffset + priv[1].toInt();
    final pd = _parseDict(_r, start, start + size);
    final subrs = pd[19]?.first.toInt();
    if (subrs == null) return null;
    return _Index(_r, start + subrs);
  }

  List<int> _parseFdSelect(int start) {
    final format = _r.u8(start);
    final result = List<int>.filled(glyphCount, 0);
    if (format == 0) {
      for (var g = 0; g < glyphCount; g++) {
        result[g] = _r.u8(start + 1 + g);
      }
    } else if (format == 3) {
      final nRanges = _r.u16(start + 1);
      for (var i = 0; i < nRanges; i++) {
        final first = _r.u16(start + 3 + i * 3);
        final fd = _r.u8(start + 5 + i * 3);
        final next = _r.u16(start + 3 + (i + 1) * 3);
        for (var g = first; g < next && g < glyphCount; g++) {
          result[g] = fd;
        }
      }
    }
    return result;
  }

  static int _bias(int count) =>
      count < 1240 ? 107 : (count < 33900 ? 1131 : 32768);

  /// The outline of glyph [gid].
  GlyphPath outline(int gid) {
    if (gid < 0 || gid >= glyphCount) return GlyphPath(const []);
    final fd = _fdSelect == null ? 0 : _fdSelect![gid];
    final localSubrs = fd < _privates.length ? _privates[fd] : null;
    final interpreter = _Type2(_r, _globalSubrs, localSubrs);
    final (s, e) = _charStrings.item(gid);
    interpreter.run(s, e, 0);
    interpreter.finish();
    return GlyphPath(interpreter.commands);
  }
}

/// A CFF2 font program (OpenType `CFF2`): glyph outlines from Type 2
/// charstrings whose values `blend` with the variation regions of the
/// table's item variation store.
///
/// CFF2 charstrings carry no advance width and no `endchar`; a font DICT
/// (FDArray, picked through FDSelect) gives each glyph its Private DICT,
/// local subroutines and default `vsindex`.
final class Cff2Font {
  /// Parses the `CFF2` table at [offset].
  Cff2Font(this._r, int offset) {
    final topStart = offset + _r.u8(offset + 2);
    final topEnd = topStart + _r.u16(offset + 3);
    final top = _parseDict(_r, topStart, topEnd);
    fontMatrix = _matrixOf(top);
    _globalSubrs = _Index(_r, topEnd, cff2: true);
    final charStringsOffset = top[17]?.firstOrNull?.toInt();
    if (charStringsOffset == null) {
      throw const FontFormatException('CFF2 has no CharStrings');
    }
    _charStrings = _Index(_r, offset + charStringsOffset, cff2: true);
    // VariationStore: a 16-bit length, then the item variation store.
    final storeOffset = top[24]?.firstOrNull?.toInt() ?? 0;
    if (storeOffset != 0) {
      _storeAt = offset + storeOffset + 2;
      _regions = ItemVariationStore(_r, offset + storeOffset + 2, const []);
    }
    final fdArrayOffset = top[1236]?.firstOrNull?.toInt();
    if (fdArrayOffset != null) {
      final fdArray = _Index(_r, offset + fdArrayOffset, cff2: true);
      for (var i = 0; i < fdArray.count; i++) {
        final (s, e) = fdArray.item(i);
        _privates.add(_privateFrom(_parseDict(_r, s, e), offset));
      }
    }
    final fdSelect = top[1237]?.firstOrNull?.toInt();
    if (fdSelect != null && _privates.length > 1) {
      _fdSelect = _parseFdSelect(offset + fdSelect);
    }
  }

  final FontReader _r;
  late final _Index _globalSubrs;
  late final _Index _charStrings;
  int? _storeAt;

  /// The variation store at the default instance: region counts only.
  ItemVariationStore? _regions;

  /// Per font DICT: local subroutines and the default `vsindex`.
  final List<(_Index?, int)> _privates = [];
  List<int>? _fdSelect;

  /// Number of glyphs.
  int get glyphCount => _charStrings.count;

  int _regionCount(int vsindex) => _regions?.regionCount(vsindex) ?? 0;

  (_Index?, int) _privateFrom(Map<int, List<double>> dict, int cffOffset) {
    final priv = dict[18];
    if (priv == null || priv.length < 2) return (null, 0);
    final start = cffOffset + priv[1].toInt();
    final pd = _parseDict(
      _r,
      start,
      start + priv[0].toInt(),
      regionCount: _regionCount,
    );
    final subrs = pd[19]?.firstOrNull?.toInt();
    return (
      subrs == null ? null : _Index(_r, start + subrs, cff2: true),
      pd[22]?.firstOrNull?.toInt() ?? 0,
    );
  }

  List<int> _parseFdSelect(int start) {
    final format = _r.u8(start);
    final result = List<int>.filled(glyphCount, 0);
    if (format == 0) {
      for (var g = 0; g < glyphCount; g++) {
        result[g] = _r.u8(start + 1 + g);
      }
    } else if (format == 3 || format == 4) {
      // Ranges of (first glyph, font DICT), then a sentinel glyph: 16-bit
      // glyphs and 8-bit DICTs in format 3, 32 and 16 bits in format 4.
      final wide = format == 4;
      final nRanges = wide ? _r.u32(start + 1) : _r.u16(start + 1);
      final ranges = start + (wide ? 5 : 3);
      final size = wide ? 6 : 3;
      int glyphAt(int at) => wide ? _r.u32(at) : _r.u16(at);
      for (var i = 0; i < nRanges; i++) {
        final at = ranges + i * size;
        final fd = wide ? _r.u16(at + 4) : _r.u8(at + 2);
        final next = glyphAt(at + size);
        for (var g = glyphAt(at); g < next && g < glyphCount; g++) {
          result[g] = fd;
        }
      }
    }
    return result;
  }

  /// The item variation store at normalized [coords], for [outline]; null
  /// when the font has none.
  ItemVariationStore? variationStore(List<double> coords) {
    final at = _storeAt;
    return at == null ? null : ItemVariationStore(_r, at, coords);
  }

  /// The top DICT's FontMatrix, or null (CFF2 FD DICTs have none).
  List<double>? fontMatrix;

  /// The outline of glyph [gid], blended at the coordinates of [store]
  /// (from [variationStore]); at the default instance without one.
  GlyphPath outline(int gid, [ItemVariationStore? store]) {
    if (gid < 0 || gid >= glyphCount) return GlyphPath(const []);
    final fd = _fdSelect == null ? 0 : _fdSelect![gid];
    final (localSubrs, vsindex) = fd < _privates.length
        ? _privates[fd]
        : (null, 0);
    final interpreter = _Type2(
      _r,
      _globalSubrs,
      localSubrs,
      cff2: true,
      variations: store ?? _regions,
      vsindex: vsindex,
    );
    final (s, e) = _charStrings.item(gid);
    interpreter.run(s, e, 0);
    interpreter.finish();
    return GlyphPath(interpreter.commands);
  }
}

/// Type 2 charstring interpreter (Adobe TN #5177), and its CFF2 form
/// ([cff2]): no width, and values that `blend` with [variations] from
/// item variation data [vsindex].
final class _Type2 {
  _Type2(
    this.r,
    this.globalSubrs,
    this.localSubrs, {
    this.cff2 = false,
    this.variations,
    this.vsindex = 0,
  }) : widthParsed = cff2;

  final FontReader r;
  final _Index globalSubrs;
  final _Index? localSubrs;
  final bool cff2;
  final ItemVariationStore? variations;
  int vsindex;
  final List<PathCommand> commands = [];
  final List<double> stack = [];
  final List<double> transient = List.filled(32, 0);
  double x = 0, y = 0;
  int stems = 0;
  bool open = false;
  bool widthParsed;
  bool done = false;

  /// Operands and operators read so far, subroutines included.
  int _ops = 0;

  /// The most a glyph may take: subroutines up to 10 deep that call one
  /// another many times would otherwise let a damaged font's charstring
  /// run for an exponential time (HarfBuzz bounds it likewise).
  static const maxOps = 1 << 16;

  void finish() {
    if (open) commands.add(const ClosePath());
    open = false;
  }

  void moveTo(double nx, double ny) {
    if (open) commands.add(const ClosePath());
    x = nx;
    y = ny;
    commands.add(MoveTo(x, y));
    open = true;
  }

  void lineTo(double nx, double ny) {
    x = nx;
    y = ny;
    commands.add(LineTo(x, y));
  }

  void curveTo(
    double c1x,
    double c1y,
    double c2x,
    double c2y,
    double nx,
    double ny,
  ) {
    x = nx;
    y = ny;
    commands.add(CubicTo(c1x, c1y, c2x, c2y, x, y));
  }

  /// Drops an odd leading width operand the first time a stack-clearing
  /// operator runs.
  void takeWidth(bool odd) {
    if (!widthParsed) {
      widthParsed = true;
      if (odd && stack.isNotEmpty) stack.removeAt(0);
    }
  }

  void stemHints() {
    takeWidth(stack.length.isOdd);
    stems += stack.length ~/ 2;
    stack.clear();
  }

  void run(int start, int end, int depth) {
    if (depth > 10) throw const FontFormatException('CFF subroutines too deep');
    var i = start;
    while (i < end && !done) {
      if (++_ops > maxOps) {
        throw const FontFormatException('CFF charstring too long');
      }
      final b0 = r.u8(i);
      if (b0 >= 32 || b0 == 28) {
        if (b0 == 28) {
          stack.add(r.i16(i + 1).toDouble());
          i += 3;
        } else if (b0 <= 246) {
          stack.add((b0 - 139).toDouble());
          i++;
        } else if (b0 <= 250) {
          stack.add(((b0 - 247) * 256 + r.u8(i + 1) + 108).toDouble());
          i += 2;
        } else if (b0 <= 254) {
          stack.add((-(b0 - 251) * 256 - r.u8(i + 1) - 108).toDouble());
          i += 2;
        } else {
          stack.add(r.i32(i + 1) / 65536);
          i += 5;
        }
        continue;
      }
      i++;
      switch (b0) {
        case 1 || 3 || 18 || 23: // hstem vstem hstemhm vstemhm
          stemHints();
        case 19 || 20: // hintmask cntrmask
          stemHints();
          i += (stems + 7) >> 3;
        case 21: // rmoveto
          takeWidth(stack.length > 2);
          moveTo(x + stack[0], y + stack[1]);
          stack.clear();
        case 22: // hmoveto
          takeWidth(stack.length > 1);
          moveTo(x + stack[0], y);
          stack.clear();
        case 4: // vmoveto
          takeWidth(stack.length > 1);
          moveTo(x, y + stack[0]);
          stack.clear();
        case 5: // rlineto
          for (var k = 0; k + 1 < stack.length; k += 2) {
            lineTo(x + stack[k], y + stack[k + 1]);
          }
          stack.clear();
        case 6 || 7: // hlineto vlineto
          var horizontal = b0 == 6;
          for (final d in stack) {
            if (horizontal) {
              lineTo(x + d, y);
            } else {
              lineTo(x, y + d);
            }
            horizontal = !horizontal;
          }
          stack.clear();
        case 8: // rrcurveto
          for (var k = 0; k + 5 < stack.length; k += 6) {
            final c1x = x + stack[k], c1y = y + stack[k + 1];
            final c2x = c1x + stack[k + 2], c2y = c1y + stack[k + 3];
            curveTo(c1x, c1y, c2x, c2y, c2x + stack[k + 4], c2y + stack[k + 5]);
          }
          stack.clear();
        case 24: // rcurveline
          var k = 0;
          for (; k + 5 < stack.length - 2; k += 6) {
            final c1x = x + stack[k], c1y = y + stack[k + 1];
            final c2x = c1x + stack[k + 2], c2y = c1y + stack[k + 3];
            curveTo(c1x, c1y, c2x, c2y, c2x + stack[k + 4], c2y + stack[k + 5]);
          }
          if (k + 1 < stack.length) lineTo(x + stack[k], y + stack[k + 1]);
          stack.clear();
        case 25: // rlinecurve
          var k = 0;
          for (; k + 1 < stack.length - 6; k += 2) {
            lineTo(x + stack[k], y + stack[k + 1]);
          }
          if (k + 5 < stack.length) {
            final c1x = x + stack[k], c1y = y + stack[k + 1];
            final c2x = c1x + stack[k + 2], c2y = c1y + stack[k + 3];
            curveTo(c1x, c1y, c2x, c2y, c2x + stack[k + 4], c2y + stack[k + 5]);
          }
          stack.clear();
        case 26: // vvcurveto
          var k = 0;
          var dx1 = 0.0;
          if (stack.length.isOdd) dx1 = stack[k++];
          for (; k + 3 < stack.length; k += 4) {
            final c1x = x + dx1, c1y = y + stack[k];
            final c2x = c1x + stack[k + 1], c2y = c1y + stack[k + 2];
            curveTo(c1x, c1y, c2x, c2y, c2x, c2y + stack[k + 3]);
            dx1 = 0;
          }
          stack.clear();
        case 27: // hhcurveto
          var k = 0;
          var dy1 = 0.0;
          if (stack.length.isOdd) dy1 = stack[k++];
          for (; k + 3 < stack.length; k += 4) {
            final c1x = x + stack[k], c1y = y + dy1;
            final c2x = c1x + stack[k + 1], c2y = c1y + stack[k + 2];
            curveTo(c1x, c1y, c2x, c2y, c2x + stack[k + 3], c2y);
            dy1 = 0;
          }
          stack.clear();
        case 30 || 31: // vhcurveto hvcurveto
          var horizontal = b0 == 31;
          var k = 0;
          while (k + 3 < stack.length) {
            final last = k + 4 == stack.length - 1;
            final extra = last ? stack[k + 4] : 0.0;
            if (horizontal) {
              final c1x = x + stack[k], c1y = y;
              final c2x = c1x + stack[k + 1], c2y = c1y + stack[k + 2];
              curveTo(c1x, c1y, c2x, c2y, c2x + extra, c2y + stack[k + 3]);
            } else {
              final c1x = x, c1y = y + stack[k];
              final c2x = c1x + stack[k + 1], c2y = c1y + stack[k + 2];
              curveTo(c1x, c1y, c2x, c2y, c2x + stack[k + 3], c2y + extra);
            }
            k += last ? 5 : 4;
            horizontal = !horizontal;
          }
          stack.clear();
        case 10 || 29: // callsubr callgsubr
          if (stack.isEmpty) return;
          final subrs = b0 == 10 ? localSubrs : globalSubrs;
          if (subrs == null) {
            stack.removeLast();
            break;
          }
          final index = stack.removeLast().toInt() + CffFont._bias(subrs.count);
          if (index < 0 || index >= subrs.count) break;
          final (s, e) = subrs.item(index);
          run(s, e, depth + 1);
        case 11: // return
          return;
        case 15 when cff2: // vsindex
          if (stack.isNotEmpty) vsindex = stack.removeLast().toInt();
          stack.clear();
        case 16 when cff2: // blend
          _blend();
        case 14: // endchar
          takeWidth(stack.length.isOdd);
          stack.clear();
          done = true;
          return;
        case 12:
          final op = r.u8(i++);
          _escape(op);
        default:
          stack.clear();
      }
    }
  }

  /// CFF2 `blend`: n default values, n × regions deltas, then n; leaves
  /// the n values at the instance.
  void _blend() {
    if (stack.isEmpty) return;
    final n = stack.removeLast().toInt();
    final store = variations;
    final k = store?.regionCount(vsindex) ?? 0;
    final base = stack.length - n * (k + 1);
    if (n < 0 || base < 0) {
      stack.clear();
      return;
    }
    if (k > 0) {
      final scalars = store!.regionScalars(vsindex);
      for (var i = 0; i < n; i++) {
        var v = stack[base + i];
        final deltas = base + n + i * k;
        for (var j = 0; j < k; j++) {
          if (scalars[j] != 0) v += scalars[j] * stack[deltas + j];
        }
        stack[base + i] = v;
      }
    }
    stack.length = base + n;
  }

  void _escape(int op) {
    double pop() => stack.isEmpty ? 0 : stack.removeLast();
    switch (op) {
      case 35: // flex
        if (stack.length >= 12) {
          final s = stack;
          final c1x = x + s[0], c1y = y + s[1];
          final c2x = c1x + s[2], c2y = c1y + s[3];
          final ex = c2x + s[4], ey = c2y + s[5];
          curveTo(c1x, c1y, c2x, c2y, ex, ey);
          final d1x = ex + s[6], d1y = ey + s[7];
          final d2x = d1x + s[8], d2y = d1y + s[9];
          curveTo(d1x, d1y, d2x, d2y, d2x + s[10], d2y + s[11]);
        }
        stack.clear();
      case 34: // hflex
        if (stack.length >= 7) {
          final s = stack;
          final startY = y;
          final c1x = x + s[0], c1y = y;
          final c2x = c1x + s[1], c2y = c1y + s[2];
          final ex = c2x + s[3], ey = c2y;
          curveTo(c1x, c1y, c2x, c2y, ex, ey);
          final d1x = ex + s[4], d1y = ey;
          final d2x = d1x + s[5], d2y = startY;
          curveTo(d1x, d1y, d2x, d2y, d2x + s[6], startY);
        }
        stack.clear();
      case 36: // hflex1
        if (stack.length >= 9) {
          final s = stack;
          final startY = y;
          final c1x = x + s[0], c1y = y + s[1];
          final c2x = c1x + s[2], c2y = c1y + s[3];
          final ex = c2x + s[4], ey = c2y;
          curveTo(c1x, c1y, c2x, c2y, ex, ey);
          final d1x = ex + s[5], d1y = ey;
          final d2x = d1x + s[6], d2y = d1y + s[7];
          curveTo(d1x, d1y, d2x, d2y, d2x + s[8], startY);
        }
        stack.clear();
      case 37: // flex1
        if (stack.length >= 11) {
          final s = stack;
          final startX = x, startY = y;
          final c1x = x + s[0], c1y = y + s[1];
          final c2x = c1x + s[2], c2y = c1y + s[3];
          final ex = c2x + s[4], ey = c2y + s[5];
          curveTo(c1x, c1y, c2x, c2y, ex, ey);
          final d1x = ex + s[6], d1y = ey + s[7];
          final d2x = d1x + s[8], d2y = d1y + s[9];
          final dx = d2x - startX, dy = d2y - startY;
          if (dx.abs() > dy.abs()) {
            curveTo(d1x, d1y, d2x, d2y, d2x + s[10], startY);
          } else {
            curveTo(d1x, d1y, d2x, d2y, startX, d2y + s[10]);
          }
        }
        stack.clear();
      // Arithmetic operators (rare in real fonts).
      case 3: // and
        final b = pop(), a = pop();
        stack.add(a != 0 && b != 0 ? 1 : 0);
      case 4: // or
        final b = pop(), a = pop();
        stack.add(a != 0 || b != 0 ? 1 : 0);
      case 5: // not
        stack.add(pop() == 0 ? 1 : 0);
      case 9: // abs
        stack.add(pop().abs());
      case 10: // add
        final b = pop(), a = pop();
        stack.add(a + b);
      case 11: // sub
        final b = pop(), a = pop();
        stack.add(a - b);
      case 12: // div
        final b = pop(), a = pop();
        stack.add(b == 0 ? 0 : a / b);
      case 14: // neg
        stack.add(-pop());
      case 15: // eq
        final b = pop(), a = pop();
        stack.add(a == b ? 1 : 0);
      case 18: // drop
        pop();
      case 20: // put
        final index = pop().toInt(), value = pop();
        if (index >= 0 && index < transient.length) transient[index] = value;
      case 21: // get
        final index = pop().toInt();
        stack.add(
          index >= 0 && index < transient.length ? transient[index] : 0,
        );
      case 22: // ifelse
        final v2 = pop(), v1 = pop(), s2 = pop(), s1 = pop();
        stack.add(v1 <= v2 ? s1 : s2);
      case 23: // random
        stack.add(0.5);
      case 24: // mul
        final b = pop(), a = pop();
        stack.add(a * b);
      case 26: // sqrt
        final a = pop();
        stack.add(a <= 0 ? 0 : _sqrt(a));
      case 27: // dup
        final a = pop();
        stack
          ..add(a)
          ..add(a);
      case 28: // exch
        final b = pop(), a = pop();
        stack
          ..add(b)
          ..add(a);
      case 29: // index
        final n = pop().toInt();
        final idx = stack.length - 1 - (n < 0 ? 0 : n);
        stack.add(idx >= 0 ? stack[idx] : 0);
      case 30: // roll
        final j = pop().toInt(), n = pop().toInt();
        if (n > 0 && n <= stack.length) {
          final part = stack.sublist(stack.length - n);
          final shift = ((j % n) + n) % n;
          for (var k = 0; k < n; k++) {
            stack[stack.length - n + (k + shift) % n] = part[k];
          }
        }
      default:
        stack.clear();
    }
  }

  static double _sqrt(double a) {
    var g = a;
    for (var k = 0; k < 30; k++) {
      g = 0.5 * (g + a / g);
    }
    return g;
  }
}
