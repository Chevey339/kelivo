import 'media_models.dart';
import 'media_request.dart';

/// A retry must keep the original output controls even if an alias or
/// protocol was changed. The runner checks references, ratio and layer count.
bool canReplayImageToolRequest(MediaRequest request, MediaCapabilities caps) {
  final values = request.parameters;
  final size = values['size'];
  final quality = values['quality'];
  final format = values['format'];
  if (size != null && !caps.sizesForRatio(request.aspectRatio).contains(size)) {
    return false;
  }
  if (quality != null && !caps.qualities.contains(quality)) return false;
  if (values['background'] != null && !caps.supportsTransparent) return false;
  return format == null ||
      caps
          .formatsFor(
            editing: request.inputImages.isNotEmpty,
            transparent: values['background'] == 'transparent',
          )
          .contains(format);
}

/// Keep the tool schema stable across turns. Reference-dependent constraints
/// are checked at execution, when the selected image IDs are known.
Map<String, List<String>> imageToolChoices(MediaCapabilities caps) {
  final sizes = caps.sizes.where((s) => s != 'custom').toList();
  List<String> optional(List<String> values) =>
      values.contains('auto') ? values : ['auto', ...values];
  return {
    if (caps.aspectRatios.length > 1) 'aspect_ratio': caps.aspectRatios,
    if (sizes.isNotEmpty) 'size': optional(sizes),
    if (caps.qualities.isNotEmpty) 'quality': optional(caps.qualities),
    if (caps.formats.isNotEmpty) 'format': optional(caps.formats),
    if (caps.supportsTransparent)
      'background': const ['auto', 'opaque', 'transparent'],
    if (caps.supportsLayers) 'layers': caps.layerCounts,
  };
}

/// Merge only advertised parameters. Ignore stale saved preferences, but
/// reject invalid tool arguments before reading files or paying for a request.
({String aspectRatio, Map<String, String> parameters}) resolveImageToolOptions(
  MediaModelChoice model,
  Map<String, String> defaults,
  Map<String, dynamic> args, {
  required int references,
}) {
  final caps = model.capabilities;
  final choices = imageToolChoices(caps);
  for (final entry in args.entries) {
    if (entry.key == 'prompt' || entry.key == 'image_ids') continue;
    if (!(choices[entry.key]?.contains(entry.value) ?? false)) {
      throw FormatException('Unsupported image parameter: ${entry.key}.');
    }
  }
  final options = <String, String>{};
  for (final field in choices.entries) {
    final key = field.key;
    final value = args[key] ?? (key == 'layers' ? null : defaults[key]);
    if (value is String &&
        field.value.contains(value) &&
        (value != 'auto' || key == 'layers')) {
      options[key] = value;
    }
  }

  final automaticRatio = caps.aspectRatios.contains('auto')
      ? 'auto'
      : caps.aspectRatios.first;
  var ratio = options.remove('aspect_ratio') ?? automaticRatio;
  final size = options['size'];
  if (size != null && !caps.sizesForRatio(ratio).contains(size)) {
    if (!args.containsKey('size')) {
      options.remove('size');
    } else if (!args.containsKey('aspect_ratio') &&
        caps.sizesForRatio(automaticRatio).contains(size)) {
      ratio = automaticRatio;
    } else {
      throw FormatException(
        'Size $size is unavailable for aspect ratio $ratio.',
      );
    }
  }

  if (options.containsKey('layers')) {
    if (references != 1 ||
        args['background'] != null && args['background'] != 'auto' ||
        args['format'] != null &&
            !const ['auto', 'png'].contains(args['format'])) {
      throw const FormatException(
        'Split one reference image at a time. Use PNG and omit background.',
      );
    }
    options.remove('background');
    options['format'] = 'png';
  } else if (options.containsKey('format')) {
    final explicitFormat = args.containsKey('format');
    if (explicitFormat &&
        !args.containsKey('background') &&
        options['background'] == 'transparent' &&
        const ['jpeg', 'gif', 'svg'].contains(options['format'])) {
      options.remove('background');
    }
    final formats = resolveImageFormats(
      model,
      options,
      hasReferences: references > 0,
    );
    if (formats.selected == null) {
      if (explicitFormat) {
        throw const FormatException(
          'The format is unavailable for this background or image edit.',
        );
      }
      options.remove('format');
    }
  }
  return (aspectRatio: ratio, parameters: options);
}
