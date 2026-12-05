import 'dart:typed_data';

/// Thrown when font data is malformed.
final class FontFormatException implements Exception {
  /// Creates the exception.
  const FontFormatException(this.message);

  /// What is wrong.
  final String message;

  @override
  String toString() => 'FontFormatException: $message';
}

/// Big-endian reads from font data, bounds-checked.
final class FontReader {
  /// Reads from [data].
  FontReader(Uint8List data)
    : _data = ByteData.sublistView(data),
      length = data.length;

  final ByteData _data;

  /// Number of bytes.
  final int length;

  void _check(int offset, int size) {
    if (offset < 0 || offset + size > length) {
      throw FontFormatException(
        'Read of $size bytes at $offset is outside the font ($length bytes)',
      );
    }
  }

  /// A copy of [size] bytes at [offset].
  Uint8List bytes(int offset, int size) {
    _check(offset, size);
    return Uint8List.fromList(
      Uint8List.sublistView(_data, offset, offset + size),
    );
  }

  /// Unsigned 8-bit value.
  int u8(int offset) {
    _check(offset, 1);
    return _data.getUint8(offset);
  }

  /// Signed 8-bit value.
  int i8(int offset) {
    _check(offset, 1);
    return _data.getInt8(offset);
  }

  /// Unsigned 16-bit value.
  int u16(int offset) {
    _check(offset, 2);
    return _data.getUint16(offset);
  }

  /// Signed 16-bit value.
  int i16(int offset) {
    _check(offset, 2);
    return _data.getInt16(offset);
  }

  /// Unsigned 24-bit value.
  int u24(int offset) => (u8(offset) << 16) | u16(offset + 1);

  /// Unsigned 32-bit value.
  int u32(int offset) {
    _check(offset, 4);
    return _data.getUint32(offset);
  }

  /// Signed 32-bit value.
  int i32(int offset) {
    _check(offset, 4);
    return _data.getInt32(offset);
  }

  /// 16.16 fixed-point value.
  double fixed(int offset) => i32(offset) / 65536;

  /// Four-character tag.
  String tag(int offset) => String.fromCharCodes([
    u8(offset),
    u8(offset + 1),
    u8(offset + 2),
    u8(offset + 3),
  ]);

  /// Unsigned value of [size] bytes (1–4).
  int uN(int offset, int size) => switch (size) {
    1 => u8(offset),
    2 => u16(offset),
    3 => u24(offset),
    4 => u32(offset),
    _ => throw FontFormatException('Invalid offset size $size'),
  };
}
