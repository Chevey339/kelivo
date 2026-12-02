import 'media_creation.dart';
import 'token_usage.dart';

/// The billable output of one upstream generation, independent of whether the
/// files were downloaded. These facts are retained when the user changes rates.
final class MediaUsage {
  const MediaUsage({
    required this.mode,
    required this.count,
    this.seconds,
    this.megapixels,
    this.inputMegapixels,
    this.inputImages = 0,
    this.tokens = const {},
    this.attributes = const {},
    this.reportedUsd,
  });

  final MediaMode mode;
  final int count, inputImages;
  final double? seconds, megapixels, inputMegapixels, reportedUsd;
  final Map<String, int> tokens;
  final Map<String, Object> attributes;

  TokenUsage get tokenUsage => TokenUsage(
    promptTokens: tokens['input'],
    completionTokens: tokens['output'],
    cachedTokens: tokens['cached'],
    reasoningTokens: tokens['reasoning'],
    totalTokens: tokens['total'],
  );

  double? quantity(String channel, MediaPriceUnit unit) {
    final output = channel == '${mode.name}.output';
    final tokenCount = _tokensFor(channel);
    return switch (unit) {
      MediaPriceUnit.request => 1,
      MediaPriceUnit.item when output => count.toDouble(),
      MediaPriceUnit.item when channel == 'image.input' =>
        inputImages.toDouble(),
      MediaPriceUnit.second when output => seconds,
      MediaPriceUnit.megapixel when output => megapixels,
      MediaPriceUnit.megapixel when channel == 'image.input' =>
        inputImages == 0 ? 0 : inputMegapixels,
      MediaPriceUnit.millionTokens =>
        tokenCount == null ? null : tokenCount / 1000000,
      _ => null,
    };
  }

  int? _tokensFor(String channel) {
    if (channel == 'text.output' &&
        count == 0 &&
        tokens['${mode.name}.output'] == null) {
      return tokens['output'] ?? tokens[channel];
    }
    final exact = tokens[channel];
    if (exact != null) return exact;
    if (channel == 'output') {
      final parts = [
        tokens['text.output'],
        tokens['${mode.name}.output'],
      ].nonNulls;
      return parts.isEmpty ? null : parts.reduce((a, b) => a + b);
    }
    if (channel == '${mode.name}.output') {
      final total = tokens['output'];
      if (total != null) {
        return (total - (_tokensFor('text.output') ?? 0)).clamp(0, total);
      }
    }
    if (channel == 'text.input') {
      final total = tokens['input'];
      if (total != null) {
        return (total -
                (tokens['image.input'] ?? 0) -
                (tokens['video.input'] ?? 0))
            .clamp(0, total);
      }
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'mode': mode.name,
    'count': count,
    if (seconds != null) 'seconds': seconds,
    if (megapixels != null) 'megapixels': megapixels,
    if (inputMegapixels != null) 'inputMegapixels': inputMegapixels,
    if (inputImages > 0) 'inputImages': inputImages,
    if (tokens.isNotEmpty) 'tokens': tokens,
    if (attributes.isNotEmpty) 'attributes': attributes,
    if (reportedUsd != null) 'reportedUsd': reportedUsd,
  };

  factory MediaUsage.fromJson(Map json) => MediaUsage(
    mode: MediaMode.values.byName(json['mode'] as String),
    count: json['count'] as int,
    seconds: (json['seconds'] as num?)?.toDouble(),
    megapixels: (json['megapixels'] as num?)?.toDouble(),
    inputMegapixels: (json['inputMegapixels'] as num?)?.toDouble(),
    inputImages: json['inputImages'] as int? ?? 0,
    tokens: Map<String, int>.from(json['tokens'] as Map? ?? {}),
    attributes: Map<String, Object>.from(json['attributes'] as Map? ?? {}),
    reportedUsd: (json['reportedUsd'] as num?)?.toDouble(),
  );
}

enum MediaPriceUnit {
  request,
  item,
  second,
  megapixel,
  millionTokens;

  bool supports(MediaMode mode) => switch (this) {
    second => mode == MediaMode.video,
    megapixel => mode == MediaMode.image,
    _ => true,
  };
}

final class MediaRate {
  const MediaRate(
    this.unit,
    this.price, {
    this.cacheRead,
    this.overrides = const [],
  });
  final MediaPriceUnit unit;
  final double price;
  final double? cacheRead;
  final List<Map<String, dynamic>> overrides;

  double forUsage(MediaUsage usage) {
    var result = price;
    for (final rule in overrides) {
      if (_matches(rule['when'], usage.attributes)) {
        result = (rule['price'] as num).toDouble();
      }
    }
    return result;
  }

  static bool _matches(Object? when, Map<String, Object> attributes) {
    if (when is! Map || when.isEmpty) return false;
    return when.entries.every((e) {
      final condition = e.value;
      if (e.key == 'all' && condition is List) {
        return condition.every((c) => _matches(c, attributes));
      }
      final value = attributes[e.key];
      if (value == null || condition is! Map || condition.isEmpty) return false;
      return condition.entries.every((c) {
        final bound = c.value;
        if (c.key == 'equals') {
          return value.toString().toLowerCase() ==
              bound.toString().toLowerCase();
        }
        if (value is! num || bound is! num) return false;
        return switch (c.key) {
          'gt' => value > bound,
          'gte' => value >= bound,
          'lt' => value < bound,
          'lte' => value <= bound,
          _ => false,
        };
      });
    });
  }

  Map<String, dynamic> toJson() => {
    'unit': unit.name,
    'price': price,
    if (cacheRead != null) 'cacheRead': cacheRead,
    if (overrides.isNotEmpty) 'overrides': overrides,
  };

  static MediaRate? parse(Object? raw, {bool catalog = false}) {
    if (raw is! Map || raw['price'] is! num) return null;
    final price = (raw['price'] as num).toDouble();
    if (!price.isFinite || price < 0) return null;
    final unit = catalog
        ? switch (raw['unit']) {
            null || 'token' => MediaPriceUnit.millionTokens,
            'image' => MediaPriceUnit.item,
            'second' => MediaPriceUnit.second,
            'megapixel' => MediaPriceUnit.megapixel,
            _ => null,
          }
        : MediaPriceUnit.values.asNameMap()[raw['unit']];
    if (unit == null) return null;
    final cache = raw['cache'];
    final read = catalog && cache is Map ? cache['read'] : raw['cacheRead'];
    return MediaRate(
      unit,
      price,
      cacheRead: read is num && read.isFinite && read >= 0
          ? read.toDouble()
          : null,
      overrides: [
        for (final rule
            in raw['overrides'] is List ? raw['overrides'] as List : const [])
          if (rule case {
            'when': final Map conditions,
            'price': final num value,
          } when value.isFinite && value >= 0)
            {'when': conditions, 'price': value},
      ],
    );
  }
}

final class MediaPricing {
  const MediaPricing(
    this.output, {
    this.currency = 'USD',
    this.additional = const {},
    this.multipliers = const [],
  });
  final MediaRate output;
  final String currency;

  /// Optional published rates such as text input or reference images.
  final Map<String, MediaRate> additional;
  final List<Map<String, dynamic>> multipliers;

  double _factor(String channel, MediaUsage usage) {
    var factor = 1.0;
    for (final rule in multipliers) {
      if (!MediaRate._matches(rule['when'], usage.attributes)) continue;
      final raw = rule['factor'];
      final value = raw is Map ? raw[channel.split('.').first] : raw;
      if (value is num && value.isFinite && value >= 0) factor *= value;
    }
    return factor;
  }

  double? amount(MediaUsage usage, {bool combinedOutputTokens = false}) {
    final channel =
        combinedOutputTokens && output.unit == MediaPriceUnit.millionTokens
        ? 'output'
        : '${usage.mode.name}.output';
    final quantity = usage.quantity(channel, output.unit);
    // A response without media can still carry billable text or reasoning.
    final tokensOnly = usage.count == 0;
    if (!tokensOnly && quantity == null) return null;
    double? total;
    if (quantity != null &&
        (!tokensOnly ||
            output.unit == MediaPriceUnit.millionTokens && quantity > 0)) {
      total =
          quantity * output.forUsage(usage) * _factor(usage.mode.name, usage);
    }
    for (final entry in additional.entries) {
      // When the catalog publishes a single input token rate it also covers
      // prompt images. A model with separate rates uses the reported split.
      final sharedInput =
          entry.key == 'text.input' &&
          !additional.containsKey('image.input') &&
          !additional.containsKey('video.input');
      final totalInput = usage.tokens['input'];
      final rate = entry.value;
      if (tokensOnly && rate.unit != MediaPriceUnit.millionTokens) continue;
      final units =
          sharedInput &&
              rate.unit == MediaPriceUnit.millionTokens &&
              totalInput != null
          ? totalInput / 1000000
          : usage.quantity(entry.key, rate.unit);
      final unitPrice = rate.forUsage(usage);
      if (units == null) {
        if (entry.key == 'image.input' &&
            rate.unit == MediaPriceUnit.megapixel &&
            unitPrice > 0) {
          return null;
        }
        continue;
      }
      if (tokensOnly && units == 0) continue;
      var subtotal = units * unitPrice;
      if (rate.cacheRead case final cachePrice?
          when rate.unit == MediaPriceUnit.millionTokens) {
        final cached = sharedInput
            ? usage.tokens['cached']
            : usage.tokens['${entry.key}.cached'];
        if (cached != null) {
          subtotal +=
              (cached / 1000000).clamp(0, units) * (cachePrice - unitPrice);
        }
      }
      total = (total ?? 0) + subtotal * _factor(entry.key, usage);
    }
    return total;
  }

  Map<String, dynamic> toJson() => {
    'output': output.toJson(),
    'currency': currency,
    if (multipliers.isNotEmpty) 'multipliers': multipliers,
    if (additional.isNotEmpty)
      'additional': {
        for (final e in additional.entries) e.key: e.value.toJson(),
      },
  };

  static List<Map<String, dynamic>> _multipliers(Map raw) => [
    if (raw['multipliers'] case final List rules)
      for (final rule in rules.whereType<Map<String, dynamic>>())
        if (rule['when'] is Map &&
            (rule['factor'] is num || rule['factor'] is Map))
          rule,
  ];

  static MediaPricing? parse(Object? raw) {
    if (raw is! Map) return null;
    final output = MediaRate.parse(raw['output']);
    if (output == null) return null;
    return MediaPricing(
      output,
      multipliers: _multipliers(raw),
      currency: raw['currency'] is String ? raw['currency'] as String : 'USD',
      additional: {
        for (final e
            in (raw['additional'] is Map ? raw['additional'] as Map : const {})
                .entries)
          if (e.key is String)
            if (MediaRate.parse(e.value) case final rate?)
              e.key as String: rate,
      },
    );
  }

  static MediaPricing? fromCatalog(Map model) {
    final kind = model['type'];
    final cost = model['cost'];
    if ((kind != 'image' && kind != 'video') || cost is! Map) return null;
    final lane = cost[kind];
    final output = MediaRate.parse(
      lane is Map ? lane['output'] : null,
      catalog: true,
    );
    if (output == null) return null;
    return MediaPricing(
      output,
      multipliers: _multipliers(cost),
      additional: {
        for (final key in ['text', 'image', 'video'])
          if (cost[key] case final Map rates)
            for (final side in ['input', if (key == 'text') 'output'])
              if (MediaRate.parse(rates[side], catalog: true) case final rate?)
                '$key.$side': rate,
      },
    );
  }
}
