import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';

import '../../../utils/utf16_safe_cut.dart';

/// A rolling digest at block boundaries. At most one unfinished block is
/// rehashed per save, including when one message spans millions of tokens.
class CompressionPrefix {
  const CompressionPrefix([this.index = 0, this.offset = 0, this.hash = '']);
  final int index;
  final int offset;
  final String hash;

  Future<({CompressionPrefix prefix, String signature})> through(
    List<String> materials,
    int endIndex,
    int endOffset,
  ) => Isolate.run(_PrefixHashJob(this, materials, endIndex, endOffset).call);
}

class _PrefixHashJob {
  const _PrefixHashJob(
    this.start,
    this.materials,
    this.endIndex,
    this.endOffset,
  );
  final CompressionPrefix start;
  final List<String> materials;
  final int endIndex;
  final int endOffset;

  ({CompressionPrefix prefix, String signature}) call() {
    var index = start.index;
    var offset = start.offset;
    var hash = start.hash;
    while (index < endIndex || offset < endOffset) {
      final text = materials[index];
      final limit = index < endIndex ? text.length : endOffset;
      final boundary = utf16SafeHeadEnd(
        text,
        math.min(text.length, offset + 65536),
      );
      final end = math.min(limit, boundary);
      final next = sha256
          .convert(
            utf8.encode('$hash:$index:$offset:${text.substring(offset, end)}'),
          )
          .toString();
      if (end < boundary) {
        return (
          prefix: CompressionPrefix(index, offset, hash),
          signature: next,
        );
      }
      hash = next;
      offset = end;
      if (offset == text.length) {
        index++;
        offset = 0;
      }
    }
    return (prefix: CompressionPrefix(index, offset, hash), signature: hash);
  }
}
