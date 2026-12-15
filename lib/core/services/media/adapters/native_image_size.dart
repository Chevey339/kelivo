import 'dart:math' as math;

const standardImageRatios = [
  'auto',
  '1:1',
  '3:2',
  '2:3',
  '4:3',
  '3:4',
  '16:9',
  '9:16',
  '21:9',
];

const standardImagePixels = {
  '1:1': '1024x1024',
  '3:2': '1536x1024',
  '2:3': '1024x1536',
};

final standardPixelPresets = pixelPresets(standardImagePixels);

/// Exact pixel choices determine the shape, independently of the prompt.
Map<String, Map<String, String>> pixelPresets(Map<String, String> sizes) => {
  for (final entry in sizes.entries)
    entry.value: {'auto': entry.value, entry.key: entry.value},
};

({int width, int height}) imageDimensions(
  String ratio,
  int squareSide, {
  int multiple = 32,
}) {
  final parts = ratio.split(':');
  final width = parts.length == 2 ? double.tryParse(parts.first) : null;
  final height = parts.length == 2 ? double.tryParse(parts.last) : null;
  final scale = width != null && height != null && width > 0 && height > 0
      ? math.sqrt(width / height)
      : 1.0;
  return (
    width: (squareSide * scale / multiple).round() * multiple,
    height: (squareSide / scale / multiple).round() * multiple,
  );
}

const imageFormats = ['png', 'jpeg', 'webp'];

String imageMime(Object? format) => switch (format) {
  'jpeg' || 'jpg' => 'image/jpeg',
  'webp' => 'image/webp',
  _ => 'image/png',
};
