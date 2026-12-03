import 'dart:convert';

/// A 128 MiB file expands to roughly 171 MiB of base64 plus its JSON envelope.
const maxMediaResponseBytes = 180 * 1024 * 1024;

class InlineResponseTooLarge extends FormatException {
  const InlineResponseTooLarge() : super('Provider response is too large');
}

Stream<List<int>> boundedInlineResponse(
  Stream<List<int>> source, {
  int? contentLength,
  int maxBytes = maxMediaResponseBytes,
}) async* {
  if ((contentLength ?? 0) > maxBytes) {
    await source.listen(null).cancel();
    throw const InlineResponseTooLarge();
  }
  var received = 0;
  await for (final bytes in source) {
    received += bytes.length;
    if (received > maxBytes) throw const InlineResponseTooLarge();
    yield bytes;
  }
}

/// Incremental JSON decoding avoids keeping a full wire buffer and a full
/// UTF-8 string alongside the parsed image. The cap applies to one response.
Future<dynamic> decodeInlineResponseJson(
  Stream<List<int>> stream, {
  int maxBytes = maxMediaResponseBytes,
}) {
  return boundedInlineResponse(stream, maxBytes: maxBytes)
      .transform(const Utf8Decoder(allowMalformed: true))
      .transform(json.decoder)
      .single;
}
