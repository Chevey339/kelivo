part of 'subagent_detail.dart';

// The footer uses the same inset for its text, with the tap target in the gutter.
const _transcriptPadding = EdgeInsets.symmetric(horizontal: 16);

class _SubagentTranscript extends StatefulWidget {
  const _SubagentTranscript({
    super.key,
    required this.child,
    required this.scroll,
    required this.padding,
    required this.onScroll,
    required this.onReadBrief,
  });
  final Conversation child;
  final ScrollController scroll;
  final EdgeInsets padding;
  final NotificationListenerCallback<ScrollNotification> onScroll;
  final VoidCallback onReadBrief;
  @override
  State<_SubagentTranscript> createState() => _SubagentTranscriptState();
}

class _TranscriptPage {
  bool requested = false;
  List<ChatMessage>? messages;
  Object? error;
}

class _SubagentTranscriptState extends State<_SubagentTranscript> {
  final _pages = <int, _TranscriptPage>{};
  final _timelineStorage = <String, PageStorageBucket>{};
  Future<int>? _countRead;
  int _lastCount = -1;
  bool _briefExpanded = false;
  static const _pageSize = ChatService.defaultHistoryPageSize;

  PageStorageBucket _storageFor(String messageId) {
    final recent = _timelineStorage.remove(messageId);
    if (recent == null &&
        _timelineStorage.length >= ChatService.defaultLoadedWindowMax) {
      _timelineStorage.remove(_timelineStorage.keys.first);
    }
    return _timelineStorage[messageId] = recent ?? PageStorageBucket();
  }

  Future<void> _loadPage(
    ChatService chat,
    int index,
    _TranscriptPage page,
    BuildContext rowContext,
  ) async {
    try {
      final messages = await chat.loadMessagesRange(
        widget.child.id,
        start: index * _pageSize,
        limit: _pageSize,
      );
      if (!mounted || !identical(_pages[index], page)) return;
      if (rowContext.mounted) preserveScrollLayoutAnchor(rowContext);
      setState(() => page.messages = messages);
    } catch (error) {
      if (mounted && identical(_pages[index], page)) {
        setState(() => page.error = error);
      }
    }
  }

  void _refreshPage(int index) {
    final old = _pages[index];
    if (old != null) {
      // Keep existing row extents while another turn is added or finalized.
      // Temporarily replacing the whole tail page with placeholders moves the reader.
      _pages[index] = _TranscriptPage()..messages = old.messages;
    }
  }

  @override
  void didUpdateWidget(covariant _SubagentTranscript oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = oldWidget.child.subagent!;
    final now = widget.child.subagent!;
    if (_lastCount > 0 &&
        (previous['lastMessage'] != now['lastMessage'] ||
            previous['status'] != now['status'])) {
      _refreshPage((_lastCount - 1) ~/ _pageSize);
    }
  }

  Widget _brief(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return const SizedBox.shrink();
    return _TaskBrief(
      text: text,
      expanded: _briefExpanded,
      onToggle: () {
        widget.onReadBrief();
        setState(() => _briefExpanded = !_briefExpanded);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final chat = context.read<ChatService>();
    final id = widget.child.id;
    final count = context.select<ChatService, int>(
      (c) => c.getMessageCount(id),
    );
    if (count < 0) _countRead ??= chat.resolveMessageCount(id);
    return FutureBuilder<int>(
      future: _countRead,
      builder: (context, result) {
        if (result.hasError) {
          return Center(child: Text(result.error.toString()));
        }
        final total = count >= 0 ? count : result.data;
        if (total == null) {
          return const Center(child: _TranscriptLoading());
        }
        if (_lastCount != total) {
          if (total < _lastCount) {
            _pages.clear();
          } else if (_lastCount > 0) {
            // Steering can finalize the last reply of a full page and start
            // the next page without changing the task's running status.
            final tail = (_lastCount - 1) ~/ _pageSize;
            final messages = _pages[tail]?.messages;
            if (messages == null ||
                messages.length < _pageSize ||
                messages.last.isStreaming) {
              _refreshPage(tail);
            }
          }
          _lastCount = total;
        }
        // Read warm bodies synchronously. A partial cache can contain only the
        // tail, so cold rows use their persisted positions and one read per page.
        final cached = chat.isConversationFullyCached(id)
            ? List<ChatMessage>.of(chat.getMessages(id), growable: false)
            : null;
        if (cached != null) _pages.clear();
        final savedBrief = widget.child.subagent!['brief'] as String?;
        Widget row(ChatMessage message, int i) {
          if (i == 0 && message.role == 'user') {
            final brief = _brief(
              message.content.trim().isEmpty ? savedBrief : message.content,
            );
            final attachments = message.parts
                .where((p) => p is FilePart || p is ImagePart)
                .toList();
            if (attachments.isEmpty) return brief;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                brief,
                Padding(
                  padding: _transcriptPadding,
                  child: ChatMessageWidget(
                    message: message.copyWith(parts: attachments),
                    embeddedTranscript: true,
                    showTokenStats: false,
                  ),
                ),
              ],
            );
          }
          final bubble = _message(chat, message);
          return i == 0 && savedBrief != null
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [_brief(savedBrief), bubble],
                )
              : bubble;
        }

        return NotificationListener<ScrollNotification>(
          onNotification: widget.onScroll,
          child: ListView.builder(
            controller: widget.scroll,
            key: PageStorageKey(id),
            padding: widget.padding,
            itemCount: total == 0 ? 1 : total,
            itemBuilder: (rowContext, i) {
              if (total == 0) return _brief(savedBrief);
              if (cached != null && i < cached.length) return row(cached[i], i);
              final index = i ~/ _pageSize;
              final page = _pages.putIfAbsent(index, () {
                final start = index * _pageSize;
                final expected = math.min(_pageSize, total - start);
                final warm = chat.getMessagesRange(
                  id,
                  start: start,
                  limit: expected,
                );
                // The range API skips evicted bodies. Only a complete slice
                // can be indexed directly without moving a reply into another slot.
                if (warm.length == expected) {
                  return _TranscriptPage()
                    ..requested = true
                    ..messages = warm;
                }
                return _TranscriptPage();
              });
              if (_pages.length >
                  ChatService.defaultLoadedWindowMax ~/ _pageSize) {
                final farthest = _pages.keys.reduce(
                  (a, b) => (a - index).abs() > (b - index).abs() ? a : b,
                );
                _pages.remove(farthest);
              }
              if (!page.requested) {
                page.requested = true;
                unawaited(_loadPage(chat, index, page, rowContext));
              }
              if (page.error case final error?) {
                return Center(child: Text(error.toString()));
              }
              final messages = page.messages;
              final offset = i % _pageSize;
              if (messages != null && offset < messages.length) {
                return row(messages[offset], i);
              }
              if (i == 0 && savedBrief != null) return _brief(savedBrief);
              return SizedBox(
                height: 64,
                child: offset == 0
                    ? const Center(child: _TranscriptLoading())
                    : null,
              );
            },
          ),
        );
      },
    );
  }

  Widget _message(ChatService chat, ChatMessage message) {
    final actions = ChatActions.current;
    final stream = actions?.streamController;
    final savedSegments =
        stream?.getReasoningSegments(message.id) == null &&
            message.reasoningSegmentsJson != null
        ? stream?.deserializeReasoningSegments(message.reasoningSegmentsJson)
        : null;
    List<ToolUIPart>? savedTools;
    Widget bubble(StreamingContentData? live) {
      final segments =
          stream?.getReasoningSegments(message.id) ?? savedSegments;
      final toolParts =
          stream?.getToolParts(message.id) ??
          (savedTools ??= [
            for (final event in chat.getToolEventsForMessage(message))
              ToolUIPart(
                id: event['id']?.toString() ?? '',
                toolName: event['name']?.toString() ?? '',
                arguments:
                    (event['arguments'] as Map?)?.cast<String, dynamic>() ?? {},
                content: event['content']?.toString(),
                metadata: (event['metadata'] as Map?)?.cast<String, dynamic>(),
                loading: message.isStreaming && event['content'] == null,
              ),
          ]);
      return ChatMessageWidget(
        key: ValueKey(message.id),
        message: live == null
            ? message
            : message.copyWith(
                content: live.content,
                parts: live.parts,
                totalTokens: live.totalTokens,
              ),
        embeddedTranscript: true,
        timelineStorage: message.role == 'assistant'
            ? _storageFor(message.id)
            : null,
        showTokenStats: false,
        toolParts: toolParts,
        retryStatus: live?.retryStatus,
        reasoningSegments: segments == null
            ? null
            : [
                for (final segment in segments)
                  ReasoningSegment(
                    text: segment.text,
                    expanded: segment.expanded,
                    loading: message.isStreaming && segment.finishedAt == null,
                    startAt: segment.startAt,
                    finishedAt: segment.finishedAt,
                    toolStartIndex: segment.toolStartIndex,
                  ),
              ],
        reasoningText: live?.reasoningText ?? message.reasoningText,
        reasoningStartAt: live?.reasoningStartAt ?? message.reasoningStartAt,
        reasoningFinishedAt:
            live?.reasoningFinishedAt ?? message.reasoningFinishedAt,
        contentSplitOffsets: live?.contentSplitOffsets,
        reasoningCountAtSplit: live?.reasoningCountAtSplit,
        toolCountAtSplit: live?.toolCountAtSplit,
      );
    }

    final notifier = actions?.streamController.streamingContentNotifier;
    final ValueListenable<StreamingContentData?> live =
        message.isStreaming && notifier?.hasNotifier(message.id) == true
        ? notifier!.getNotifier(message.id)
        : const AlwaysStoppedAnimation<StreamingContentData?>(null);
    return ValueListenableBuilder<StreamingContentData?>(
      key: ValueKey(message.id),
      valueListenable: live,
      builder: (_, value, footer) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(padding: _transcriptPadding, child: bubble(value)),
          ?footer,
        ],
      ),
      child: message.isStreaming
          ? null
          : _TranscriptMessageFooter(message: message),
    );
  }
}

// Most local history reads finish before the next couple of frames. Only
// show activity if the user is actually waiting for storage.
class _TranscriptLoading extends StatefulWidget {
  const _TranscriptLoading();
  @override
  State<_TranscriptLoading> createState() => _TranscriptLoadingState();
}

class _TranscriptLoadingState extends State<_TranscriptLoading> {
  late final Timer _delay;

  @override
  void initState() {
    super.initState();
    _delay = Timer(kThemeAnimationDuration, () => setState(() {}));
  }

  @override
  void dispose() {
    _delay.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _delay.isActive
      ? const SizedBox.shrink()
      : const CircularProgressIndicator.adaptive();
}
