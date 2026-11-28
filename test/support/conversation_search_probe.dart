import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/features/search/utils/searchable_text.dart';

/// One conversation as conversation search lists it across every assistant.
final class ConversationSearchProbe {
  const ConversationSearchProbe({
    required this.conversationId,
    required this.firstMatchedMessageId,
    required this.snippet,
    required this.matchedSurfaceKey,
    required this.titleMatched,
  });

  final String conversationId;

  /// The newest matching message, or empty when only the title matches.
  final String firstMatchedMessageId;
  final String snippet;
  final String? matchedSurfaceKey;
  final bool titleMatched;
}

/// Runs [query] through the index and queries the search surface uses, after
/// bringing the index up to date.
Future<List<ConversationSearchProbe>> probeConversationSearch(
  ChatService chat,
  String query,
) async {
  final tokens = searchTokens(query);
  if (tokens.isEmpty) return const [];
  await chat.catchUpSearchIndex();
  final hits = await chat.searchMessages(tokens: tokens);
  final snippets = await chat.loadSearchSnippets(hits, tokens);
  final titled = {
    for (final conversation in chat.getAllConversations())
      if (tokens.every(conversation.title.toLowerCase().contains))
        conversation.id,
  };
  final seen = <String>{};
  return [
    for (final hit in hits)
      if (seen.add(hit.conversationId))
        ConversationSearchProbe(
          conversationId: hit.conversationId,
          firstMatchedMessageId: hit.messageId,
          snippet: snippets[hit.messageId]?.text ?? '',
          matchedSurfaceKey: hit.surfaceKey,
          titleMatched: titled.contains(hit.conversationId),
        ),
    for (final id in titled)
      if (seen.add(id))
        ConversationSearchProbe(
          conversationId: id,
          firstMatchedMessageId: '',
          snippet: '',
          matchedSurfaceKey: null,
          titleMatched: true,
        ),
  ];
}
