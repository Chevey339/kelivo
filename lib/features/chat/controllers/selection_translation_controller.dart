import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../../core/models/translation_language.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/models/usage_event.dart';
import '../../../core/providers/assistant_provider.dart';
import '../../../core/services/api/chat_api_service.dart';
import '../../../core/services/api/stream/stream_chunk.dart';
import '../../../core/services/api/stream/stream_text_buffer.dart';
import '../../../core/services/chat/chat_service.dart';
import '../../home/utils/model_display_helper.dart';

enum SelectionTranslationStatus { loading, streaming, complete, failed }

typedef SelectionTranslateRequest =
    Stream<String> Function(String text, String language, String requestId);

class SelectionTranslationController extends ChangeNotifier {
  SelectionTranslationController({
    required this.text,
    required this.request,
    required this.cancel,
  });

  factory SelectionTranslationController.forMessage(
    BuildContext context, {
    required String conversationId,
    required String messageId,
    required String text,
  }) {
    final settings = context.read<SettingsProvider>();
    final chat = context.read<ChatService>();
    final conversation = chat.getConversation(conversationId);
    final assistant = context
        .read<AssistantProvider>()
        .resolveConversationAssistant(conversation?.assistantId);
    final current = resolveChatModel(
      settings,
      conversation: conversation,
      assistant: assistant,
    );
    final providerKey = settings.translateModelProvider ?? current.providerKey;
    final model = settings.translateModelId ?? current.modelId;
    final prompt = settings.translatePrompt;
    final reasoning = settings.translateGenerationReasoningFor(assistant);
    final labels = AppLocalizations.of(context)!;
    return SelectionTranslationController(
      text: text,
      cancel: ChatApiService.cancelRequest,
      request: (text, language, requestId) async* {
        if (providerKey == null || model == null) {
          throw StateError(labels.homePagePleaseSetupTranslateModel);
        }
        final stream = ChatApiService.sendMessageStream(
          attribution: UsageAttribution(
            UsagePurpose.translate,
            conversationId: conversationId,
            messageId: messageId,
          ),
          conversationId: conversationId,
          config: settings.getProviderConfig(providerKey),
          modelId: model,
          messages: [
            {
              'role': 'user',
              'content': formatTranslationPrompt(
                prompt,
                sourceText: text,
                targetLanguage: language,
              ),
            },
          ],
          reasoning: reasoning,
          requestId: requestId,
          parseMarkdownImageLinks: false,
        );
        await for (final chunk in stream) {
          if (chunk is TextDelta) yield chunk.text;
        }
      },
    );
  }

  final String text;
  final SelectionTranslateRequest request;
  final void Function(String requestId) cancel;
  SelectionTranslationStatus status = SelectionTranslationStatus.loading;
  final _result = StreamTextBuffer();
  String get result => _result.value;
  String? error;
  String? _requestId;
  bool _disposed = false;

  Future<void> translate(String language) async {
    if (_disposed) return;
    if (_requestId case final id?) cancel(id);
    final id = 'selection-translate-${const Uuid().v4()}';
    _requestId = id;
    _result.value = '';
    error = null;
    status = SelectionTranslationStatus.loading;
    notifyListeners();
    try {
      await for (final chunk in request(text, language, id)) {
        if (_disposed || _requestId != id) return;
        if (chunk.isEmpty) continue;
        _result.add(chunk);
        status = SelectionTranslationStatus.streaming;
        notifyListeners();
      }
      if (_disposed || _requestId != id) return;
      if (result.trim().isEmpty) throw StateError('Empty translation');
      status = SelectionTranslationStatus.complete;
    } catch (failure) {
      if (_disposed || _requestId != id) return;
      error = failure.toString();
      status = SelectionTranslationStatus.failed;
    }
    if (!_disposed && _requestId == id) {
      _requestId = null;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    if (_requestId case final id?) cancel(id);
    _requestId = null;
    super.dispose();
  }
}
