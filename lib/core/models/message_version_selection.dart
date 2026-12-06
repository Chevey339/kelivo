import 'chat_message.dart';

/// Keeps a surviving selection, otherwise prefers the previous version and
/// then the earliest remaining one. Version numbers can have gaps.
int? nextMessageVersionAfterDeletion({
  required List<ChatMessage> versionsBefore,
  required Set<String> deletedMessageIds,
  required int? oldSelection,
}) {
  final sorted = List<ChatMessage>.of(versionsBefore)
    ..sort((a, b) => a.version.compareTo(b.version));
  if (sorted.isEmpty) return null;

  final remainingVersions =
      sorted
          .where((message) => !deletedMessageIds.contains(message.id))
          .map((message) => message.version)
          .toSet()
          .toList()
        ..sort();
  if (remainingVersions.isEmpty) return null;

  final newSelection = oldSelection ?? sorted.last.version;
  final selectedVersionWasDeleted = sorted.any(
    (message) =>
        deletedMessageIds.contains(message.id) &&
        message.version == newSelection,
  );
  if (!selectedVersionWasDeleted) return newSelection;

  for (final version in remainingVersions.reversed) {
    if (version < newSelection) return version;
  }
  return remainingVersions.first;
}
