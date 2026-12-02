bool isArkMediaHost(String host) =>
    host.startsWith('ark.') &&
    (host.endsWith('.volces.com') || host.endsWith('.bytepluses.com'));

final _arkFamily = RegExp(
  r'(?:seedream|seededit|seedance)[ -]+\d[\w.-]*(?:[ -]+(?:pro|lite|flash|fast|mini|i2v|t2v|i2i)\b)*',
  caseSensitive: false,
);

String? namedArkMediaFamily(String label) => _arkFamily
    .firstMatch(label.replaceAll(RegExp(r'[()（）]'), ' '))
    ?.group(0)
    ?.toLowerCase()
    .replaceAll(RegExp(r' +'), '-');

/// An endpoint ID or relay alias can hide the family. Use the model's name
/// for capabilities while continuing to send the configured API ID.
String arkMediaFamily(String upstream, String logicalId, String? displayName) {
  return namedArkMediaFamily(upstream) ??
      namedArkMediaFamily(logicalId) ??
      (displayName == null ? null : namedArkMediaFamily(displayName)) ??
      upstream.toLowerCase();
}
