import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/models/chat_message.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/chat/chat_service.dart';
import '../../../core/services/haptics.dart';
import '../../../core/services/logging/flutter_logger.dart';
import '../../../core/services/subagent/delegation.dart';
import '../../../shared/markdown/chat_text_scale.dart';
import '../../../shared/widgets/action_sheet.dart';
import '../../../shared/widgets/section_card.dart';
import '../../../shared/widgets/sliding_segmented_tabs.dart'
    show handoffCurve, handoffDuration;
import '../../../theme/app_semantic_colors.dart';
import '../../chat/widgets/chat_message_widget.dart';

/// Screen height left above the card to tap the barrier.
const _barrierStrip = 48.0;

/// Shows the [actions] of a conversation with a glimpse of its latest exchange
/// above them.
///
/// Tapping the glimpse closes the sheet and calls [onOpen]. A conversation
/// without messages, or a screen without room, shows the actions alone.
Future<void> showConversationPreview(
  BuildContext context, {
  required String conversationId,
  required List<ActionSheetItem> actions,
  required VoidCallback onOpen,
}) {
  Haptics.medium();
  final card = _PreviewCard(
    messages: _loadLatestMessages(context.read<ChatService>(), conversationId),
    onOpen: onOpen,
  );
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => LayoutBuilder(
      builder: (context, constraints) {
        final limit = BoxConstraints(
          maxHeight: constraints.maxHeight - _barrierStrip,
        );
        return ConstrainedBox(
          constraints: limit,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(child: card),
              ConstrainedBox(
                constraints: limit,
                child: Material(
                  color: context.overlaySurface,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(20),
                    ),
                  ),
                  child: ActionSheetBody(items: actions),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

Future<List<ChatMessage>> _loadLatestMessages(
  ChatService chatService,
  String conversationId,
) async {
  try {
    final page = await chatService.loadTimelinePage(conversationId, limit: 8);
    return [...?page?.slots.map((slot) => slot.message)];
  } catch (e) {
    FlutterLogger.log(
      'Failed to load conversation preview: $e',
      tag: 'ConversationPreview',
    );
    return const [];
  }
}

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({required this.messages, required this.onOpen});

  final Future<List<ChatMessage>> messages;
  final VoidCallback onOpen;

  static const _minHeight = 120.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxHeight < _minHeight) return const SizedBox.shrink();
        return FutureBuilder<List<ChatMessage>>(
          future: messages,
          builder: (context, snapshot) {
            final loaded = snapshot.data;
            return AnimatedSize(
              duration: handoffDuration(context, 220),
              curve: handoffCurve,
              alignment: Alignment.bottomCenter,
              child: loaded != null && loaded.isEmpty
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      child: GestureDetector(
                        onTap: () {
                          Navigator.of(context).pop();
                          onOpen();
                        },
                        child: SectionCard(
                          radius: 20,
                          backgroundColor: Theme.of(
                            context,
                          ).colorScheme.surface,
                          child: loaded == null
                              ? const SizedBox(
                                  height: _minHeight,
                                  width: double.infinity,
                                )
                              : _Transcript(messages: loaded),
                        ),
                      ),
                    ),
            );
          },
        );
      },
    );
  }
}

/// The last question with the message before it and everything after it, or
/// only the last message when the user never wrote. The question takes the
/// height it needs; its neighbours share the rest.
class _Transcript extends StatelessWidget {
  const _Transcript({required this.messages});

  final List<ChatMessage> messages;

  static const _fontScale = .95;
  static const _previousHeight = 104;
  static const _repliesHeight = 170;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    // Background subagent reports are stored as user messages too.
    final question = messages.lastIndexWhere(
      (m) => m.role == 'user' && m.subagentReportBatch == null,
    );
    final replies = messages.sublist(
      question < 0 ? messages.length - 1 : question + 1,
    );
    return ExcludeFocus(
      child: IgnorePointer(
        child: ChatTextScale(
          media: MediaQuery.of(context),
          chatFontScale: settings.chatFontScale * _fontScale,
          codeFontSize: settings.codeFontSize,
          child: Material(
            type: MaterialType.transparency,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: LayoutBuilder(
                builder: (context, constraints) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (question > 0)
                      Flexible(
                        flex: _previousHeight,
                        child: _MessageTail(
                          message: messages[question - 1],
                          maxHeight: _previousHeight.toDouble(),
                        ),
                      ),
                    if (question >= 0)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: constraints.maxHeight,
                        ),
                        child: _FadedMessages(
                          messages: [messages[question]],
                          fade: 10,
                        ),
                      ),
                    if (replies.isNotEmpty)
                      Flexible(
                        flex: _repliesHeight,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: _repliesHeight.toDouble(),
                          ),
                          child: _FadedMessages(messages: replies, fade: 32),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The last lines of [message]. It grows upward from the bottom edge, so
/// height corrections in a long message never move them.
class _MessageTail extends StatefulWidget {
  const _MessageTail({required this.message, required this.maxHeight});

  final ChatMessage message;
  final double maxHeight;

  @override
  State<_MessageTail> createState() => _MessageTailState();
}

class _MessageTailState extends State<_MessageTail> {
  final _messageKey = GlobalKey();
  late double _height = widget.maxHeight;

  @override
  void initState() {
    super.initState();
    // A viewport anchored at its end cannot shrink-wrap a short message.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final height = _messageKey.currentContext?.size?.height;
      if (height != null && height < _height) setState(() => _height = height);
    });
  }

  @override
  Widget build(BuildContext context) {
    const end = ValueKey('end');
    return SizedBox(
      height: _height,
      child: _Fade(
        toward: Alignment.topCenter,
        extent: 16,
        child: CustomScrollView(
          physics: const NeverScrollableScrollPhysics(),
          center: end,
          anchor: 1,
          slivers: [
            SliverToBoxAdapter(
              child: KeyedSubtree(
                key: _messageKey,
                child: _message(widget.message),
              ),
            ),
            const SliverToBoxAdapter(key: end),
          ],
        ),
      ),
    );
  }
}

/// The first lines of [messages]. The bottom inset matches the fade, so it only
/// ever covers text that is cut off.
class _FadedMessages extends StatelessWidget {
  const _FadedMessages({required this.messages, required this.fade});

  final List<ChatMessage> messages;
  final double fade;

  @override
  Widget build(BuildContext context) {
    return _Fade(
      toward: Alignment.bottomCenter,
      extent: fade,
      child: ListView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.only(bottom: fade),
        itemCount: messages.length,
        itemBuilder: (_, index) => _message(messages[index]),
      ),
    );
  }
}

/// Dissolves the last [extent] of [child] into the card.
class _Fade extends StatelessWidget {
  const _Fade({
    required this.toward,
    required this.extent,
    required this.child,
  });

  final Alignment toward;
  final double extent;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    return Stack(
      alignment: toward,
      children: [
        child,
        Container(
          height: extent,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: -toward,
              end: toward,
              colors: [surface.withValues(alpha: 0), surface],
            ),
          ),
        ),
      ],
    );
  }
}

Widget _message(ChatMessage message) => ChatMessageWidget(
  key: ValueKey(message.id),
  message: message,
  embeddedTranscript: true,
  collapseLongUserText: false,
  showTokenStats: false,
  showThinkingCards: false,
  showToolCards: false,
);
