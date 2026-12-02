import '../../models/media_pricing.dart';

const mediaPriceCatalogUrl =
    'https://models.dev/experimental/v2.0/api.json?type=image,video';

/// Prices are specific to the provider serving the model. Canonical references
/// give custom endpoints a list price even when their host is not in the catalog.
class MediaPriceCatalog {
  const MediaPriceCatalog._(this._routes, this._references);
  static const empty = MediaPriceCatalog._({}, {});

  final Map<String, MediaPricing> _routes;
  final Map<String, String> _references;
  int get length => _routes.length;

  MediaPricing? lookup(
    Iterable<String> providers,
    String id, {
    String? canonical,
  }) {
    final key = id.trim().toLowerCase();
    for (final provider in providers) {
      final price = _routes['${provider.toLowerCase()}/$key'];
      if (price != null) return price;
    }
    return _routes[key] ??
        _routes[_references[canonical?.toLowerCase()]] ??
        _routes[_references[key]];
  }

  factory MediaPriceCatalog.fromUpstream(Map raw) {
    final routes = <String, MediaPricing>{};
    final references = <String, String>{};
    for (final entry in raw.entries) {
      if (entry.value case {'models': final Map models}) {
        final provider = entry.key.toString().toLowerCase();
        for (final model in models.entries) {
          final data = model.value;
          if (data is! Map) continue;
          final pricing = MediaPricing.fromCatalog(data);
          if (pricing == null) continue;
          final id = model.key.toString().toLowerCase();
          final route = '$provider/$id';
          routes[route] = pricing;
          final rawCanonical = data['canonical_id'];
          final canonical = rawCanonical is String
              ? rawCanonical.toLowerCase()
              : null;
          for (final alias in {
            id,
            ?canonical,
            if (canonical != null) canonical.split('/').skip(1).join('/'),
          }) {
            if (alias.isEmpty) continue;
            if (route == canonical || !references.containsKey(alias)) {
              references[alias] = route;
            }
          }
        }
      }
    }
    return MediaPriceCatalog._(routes, references);
  }

  Map<String, dynamic> toJson() => {
    'routes': {for (final e in _routes.entries) e.key: e.value.toJson()},
    'references': _references,
  };

  static MediaPriceCatalog fromJson(Object? raw) {
    if (raw case {
      'routes': final Map routes,
      'references': final Map references,
    }) {
      return MediaPriceCatalog._({
        for (final e in routes.entries)
          if (MediaPricing.parse(e.value) case final price?)
            e.key as String: price,
      }, Map<String, String>.from(references));
    }
    return empty;
  }
}
