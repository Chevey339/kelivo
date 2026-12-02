/// Visible text and links returned alongside the images of one generation request.
class CreationResponseNote {
  const CreationResponseNote({
    this.text = '',
    this.suggestions = const {},
    this.sources = const {},
  });

  static const storageKey = '_responseNotes';

  final String text;

  /// Destination URL to the label supplied by the provider.
  final Map<String, String> suggestions, sources;

  bool get isEmpty => text.isEmpty && suggestions.isEmpty && sources.isEmpty;

  Map<String, dynamic> toJson() => {
    if (text.isNotEmpty) 'text': text,
    if (suggestions.isNotEmpty) 'suggestions': suggestions,
    if (sources.isNotEmpty) 'sources': sources,
  };

  static bool isWebUrl(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  static Map<String, String> _links(Object? value) => {
    if (value is Map)
      for (final entry in value.entries)
        if (entry.key is String &&
            entry.value is String &&
            isWebUrl(entry.key as String))
          entry.key as String: entry.value as String,
  };

  static Map<String, CreationResponseNote> decode(Object? entries) => {
    if (entries is Map<String, dynamic>)
      for (final MapEntry(:key, :value) in entries.entries)
        if (value is Map && int.tryParse(key) != null)
          key: CreationResponseNote(
            text: value['text'] is String ? value['text'] as String : '',
            suggestions: _links(value['suggestions']),
            sources: _links(value['sources']),
          ),
  };
}
