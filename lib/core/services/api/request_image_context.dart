import '../app_control/transcript.dart';
import '../../../utils/kelivo_file_uri.dart';
import '../../models/carried_original.dart';
import '../../models/native_compaction.dart';
import 'request_history_context.dart';
import 'request_tool_declarations.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';

import '../../../features/intelligent_ui/host/ui_user_context_parts.dart';
import '../../models/chat_message.dart';
import '../../models/context_operation.dart';
import '../../models/image_context.dart';
import '../../models/request_budget.dart';
import '../../models/message_part.dart';
import '../../utils/multimodal_input_utils.dart';
import '../../utils/chat_image_result.dart';
import '../../../utils/app_directories.dart';
import '../../../utils/inline_image_file.dart' show inlineImageBlockSize;
import '../../../utils/mcp_structured_image.dart';
import '../../../utils/sandbox_path_resolver.dart';
import '../../../utils/svg_image_provider.dart';
import '../mcp/mcp_image_snapshot.dart';
import '../tool_image.dart';
import '../tools/view_image_tool.dart';
import 'chat_api_helpers.dart';

/// Kept out of prompts and removed before a provider serializes a request.
const imageContextOwnerKey = '_kelivo_image_owner';
const imageContextCallKey = '_kelivo_image_call';
const _referencePrefix = 'kelivo-image-ref:';
const excludedImageContextText = '[Image excluded from context by the user.]';

String _markdownExclusionKey(String owner, String uri) =>
    ContextImageIdentity.markdown(
      owner,
      SandboxPathResolver.canonicalize(uri),
    ).key;

/// App requests identify persisted messages, while utility/API callers may
/// supply plain role/content maps. Injected lore must never receive the
/// composer's attachments or the preceding assistant's carried images.
bool isUserInputMessage(
  Map<String, dynamic> message, {
  required bool hasOwners,
}) {
  if (message['role'] != 'user') return false;
  if (!hasOwners) return true;
  final owner = message[imageContextOwnerKey];
  return owner is String &&
      owner.isNotEmpty &&
      !isCarriedMessageId(owner) &&
      !owner.startsWith(ContextOperation.summaryPrefix);
}

int lastUserInputIndex(List<Map<String, dynamic>> messages) {
  final hasOwners = messages.any((m) => m.containsKey(imageContextOwnerKey));
  return messages.lastIndexWhere(
    (message) => isUserInputMessage(message, hasOwners: hasOwners),
  );
}

class ChatContextImage {
  ChatContextImage({
    required this.identity,
    required this.uri,
    required this.source,
    required this.label,
    this.mime = '',
    this.toolCallId,
    this.workspaceSnapshot = false,
    this.workspacePath,
    this.unavailable = false,
    this.materializationKey,
    this.sourceContextKey,
    this.partOrdinal,
  });

  final ContextImageIdentity identity;
  final String uri;
  final ContextImageSource source;
  final String label;
  final String mime;
  final String? toolCallId;
  final bool workspaceSnapshot;

  /// Display only. The snapshot URI identifies the pixels and [label] is
  /// returned to the model when it lists images.
  final String? workspacePath;

  final bool unavailable;
  final String? materializationKey;
  final String? sourceContextKey;
  final int? partOrdinal;
  late final bool isRemote =
      !uri.startsWith('data:') && RequestImageContext.isRemoteHttpUrl(uri);

  bool get isViewImageSnapshot =>
      workspaceSnapshot &&
      materializationKey == null &&
      ViewImageTool.isSnapshotUri(uri);

  // Structured user attachments, generated parts and the built-in reader can
  // refer to an original. A Markdown link or ordinary tool URI grants no access.
  late final String _canonicalUri = uri.startsWith('data:')
      ? uri
      : SandboxPathResolver.canonicalize(uri);
  late final String? _pathItemId = KelivoFileUri.generationImageItemId(
    _canonicalUri,
  );
  late final String? creationItemId = switch (source) {
    ContextImageSource.user when identity.slot.startsWith('part:') =>
      _pathItemId,
    ContextImageSource.assistant when identity.slot.startsWith('creation:') =>
      identity.slot.substring('creation:'.length),
    ContextImageSource.tool when workspaceSnapshot => creationItemFromSourceKey(
      materializationKey,
    ),
    _ => null,
  };
  late final bool invalidCreationOrigin = creationItemId != _pathItemId;
  String? get creationUri =>
      creationItemId == null || invalidCreationOrigin ? null : _canonicalUri;
  // Markdown identities can contain a whole data URI. Reuse the key and
  // handle computed when indexing the image instead of rehashing it on tap.
  late final String key = identity.key;
  late final String handle = identity.handle;
  late final String exclusionKey = chatImageExclusionKey(key, uri);
  late final String? storedExclusionSourceKey =
      sourceContextKey ??
      (materializationKey == null
          ? null
          : chatImageExclusionKey(materializationKey!, uri));
  String get mediaType => mime.isNotEmpty
      ? mime
      : inferMediaMimeFromSource(uri, fallbackMime: 'image/png');
  String get reference => 'data:$mediaType;base64,$_referencePrefix$handle';
}

class ImageContextPreviewItem {
  const ImageContextPreviewItem(
    this.image, {
    required this.included,
    required this.pinned,
    this.excluded = false,
    this.inheritedExclusion = false,
    this.bytes,
    this.sizeIsEstimate = false,
  });
  final ChatContextImage image;
  final bool included;
  final bool pinned;
  final bool excluded;
  final bool inheritedExclusion;
  final int? bytes;
  final bool sizeIsEstimate;
}

/// A generation's immutable inputs plus a memoized asset reader. No eviction or
/// delivery state is persisted. Protocol histories retain references, so every
/// HTTP round can project old images again without mutating its source history.
class RequestImageContext {
  RequestImageContext({
    required this.settings,
    required List<ChatContextImage> images,
    this.latestUserId,
    this.targetMessageId = '',
    this.budget = const RequestBudget(),
    bool canRecall = true,
    bool canGenerateImages = false,
    this.canImageInput = true,
    this.loader,
    this.ownsCreationImage,
    this.inlineRemoteUsers = false,
    this.allowsRemoteUserImages = true,
    Map<String, String?> userTurns = const {},
    this.omitUserImages = false,
    this.omitImages = false,
    this.viewImageUris = const {},
  }) : canViewNewOutput =
           canGenerateImages && canRecall && canImageInput && !omitImages,
       canRecall =
           canRecall && canImageInput && settings.allowRecall && !omitImages,
       images = List.of(images),
       _userTurns = Map.of(userTurns) {
    String? user;
    for (final image in images) {
      if (image.source == ContextImageSource.user) {
        user = image.identity.messageId;
      }
      _userTurns.putIfAbsent(image.identity.messageId, () => user);
      _byHandle[image.handle] = image;
    }
  }

  final ImageContextSettings settings;
  final List<ChatContextImage> images;
  final String? latestUserId;
  String targetMessageId;
  final RequestBudget budget;
  final bool canRecall;
  final bool canViewNewOutput;
  final _newOutputHandles = <String>{};
  bool _freshOutput(ChatContextImage image) =>
      canViewNewOutput &&
      image.identity.messageId == targetMessageId &&
      _newOutputHandles.contains(image.handle);

  bool get hasRecallableImages => canRecall && images.any(_isRecallable);
  final bool canImageInput;
  final bool inlineRemoteUsers;
  final bool allowsRemoteUserImages;
  final Map<String, String?> _userTurns;
  final bool omitUserImages;

  /// A user-requested image-free retry. Applies to every HTTP/tool round only
  /// within this generation; original attachments and settings are untouched.
  final bool omitImages;
  int lastRequestImageCount = 0;
  Set<String> lastIncludedImageSources = const {};
  final Map<String, String> _localImageVersions = {};
  Map<String, String> get localImageVersions =>
      Map.unmodifiable(_localImageVersions);
  String? localImageVersion(ChatContextImage image) =>
      _localImageVersions[image.exclusionKey];
  final Set<String> viewImageUris;
  final activeHandles = <String>{};
  final _generatedReferencesInRequest = <String>{};
  final compressedOwners = <String>{};
  final Future<String?> Function(ChatContextImage)? loader;
  final Future<bool> Function(String uri)? ownsCreationImage;
  final _byHandle = <String, ChatContextImage>{};
  final _loads = <String, Future<String?>>{};
  final _sizes = <String, Future<int?>>{};
  final _localImageHashes = <String, Future<Digest?>>{};
  final _inlineImageHashes = <String, Future<Digest?>>{};
  final _unavailableSources = <String>{};
  final _legacyImageOrigins = <String, String?>{};
  final _parsedText = Expando<String>();
  final _unannotatedUploads = Expando<Map<String, dynamic>>();

  // A native compaction may replay or fork its input verbatim. Attachment IDs
  // belong to this conversation and are recalculated when a carried turn is sent.
  Map<String, dynamic> nativeCompactionMessage(Map<String, dynamic> message) {
    final original = _unannotatedUploads[message];
    return original == null ? message : {...message, ...original};
  }

  bool _isUnavailable(ChatContextImage image) =>
      image.unavailable ||
      image.invalidCreationOrigin ||
      _unavailableSources.contains(image.materializationKey ?? image.key);

  bool isGeneratedHandle(String handle) =>
      _byHandle[handle]?.identity.slot.startsWith('creation:') == true;

  String? _exclusionSourceKey(ChatContextImage image) {
    final sourceKey = image.storedExclusionSourceKey;
    if (image.sourceContextKey != null || sourceKey == null) {
      return sourceKey;
    }
    return _legacyImageOrigins.putIfAbsent(image.key, () {
      if (images.any((candidate) => candidate.exclusionKey == sourceKey)) {
        return sourceKey;
      }
      final separator = sourceKey.indexOf('|');
      if (separator < 0) return sourceKey;
      final slot = sourceKey.substring(separator);
      final uri = SandboxPathResolver.dedupeKey(image.uri);
      final matches = images
          .where(
            (candidate) =>
                candidate.materializationKey == null &&
                candidate.exclusionKey.endsWith(slot) &&
                SandboxPathResolver.dedupeKey(candidate.uri) == uri,
          )
          .take(2)
          .toList();
      // Older forks copied the snapshot's original id. Recover the link only
      // when there is exactly one local occurrence with the same URI and slot.
      return matches.length == 1 ? matches.single.exclusionKey : sourceKey;
    });
  }

  bool _inheritsExclusion(ChatContextImage image, Set<String> keys) =>
      keys.isNotEmpty &&
      (keys.contains(image.storedExclusionSourceKey) ||
          keys.contains(_exclusionSourceKey(image)));

  bool _isExcluded(ChatContextImage image, [Set<String>? exclusions]) {
    final keys = exclusions ?? settings.excluded;
    return keys.isNotEmpty &&
        (keys.contains(image.exclusionKey) || _inheritsExclusion(image, keys));
  }

  bool _isRecallable(ChatContextImage image) =>
      !_isUnavailable(image) && !_isExcluded(image);
  static bool isRemoteHttpUrl(String value) =>
      Uri.tryParse(value)?.isScheme('https') == true ||
      Uri.tryParse(value)?.isScheme('http') == true;
  static final _zoneKey = Object();
  static RequestImageContext? get current =>
      Zone.current[_zoneKey] as RequestImageContext?;

  Stream<T> run<T>(Stream<T> Function() action) => _run(this, action);
  Future<T> runFuture<T>(Future<T> Function() action) =>
      runZoned(action, zoneValues: {_zoneKey: this});
  static Stream<T> without<T>(Stream<T> Function() action) =>
      _run(null, action);
  static Stream<T> _run<T>(
    RequestImageContext? context,
    Stream<T> Function() action,
  ) => Stream<T>.multi((controller) {
    late Zone requestZone;
    final subscription = runZoned(() {
      requestZone = Zone.current;
      return action().listen(
        controller.addSync,
        onError: controller.addErrorSync,
        onDone: controller.closeSync,
      );
    }, zoneValues: {_zoneKey: context});
    // Async stream generators resume in the caller's zone. Re-enter the
    // request scope when an await-for consumer applies backpressure.
    controller.onPause = () => requestZone.run(subscription.pause);
    controller.onResume = () => requestZone.run(subscription.resume);
    controller.onCancel = () => requestZone.run(subscription.cancel);
  });

  static final _nonEmptyToolImageList = RegExp(
    r'"imageUris"\s*:\s*\[\s*[^\s\]]',
  );

  static String? _workspaceImagePath(Map<String, dynamic>? metadata) =>
      switch (metadata?['workspace']) {
        {'tool': 'view_image', 'status': 'ok', 'path': final String path} =>
          path,
        _ => null,
      };

  static List<ChatContextImage> collect(List<ChatMessage> messages) {
    final out = <ChatContextImage>[];
    for (final message in messages) {
      for (var ordinal = 0; ordinal < message.parts.length; ordinal++) {
        final part = message.parts[ordinal];
        if (part is ImagePart || part is FilePart) {
          final uri = part is ImagePart ? part.uri : (part as FilePart).uri;
          final mime = resolveMediaAttachmentMime(
            explicitMime:
                (part is ImagePart ? part.mime : (part as FilePart).mime) ?? '',
            fileName: part is FilePart ? part.name : '',
            path: uri,
          );
          if (part is FilePart && !isImageMime(mime)) continue;
          out.add(
            ChatContextImage(
              identity: _attachmentIdentity(
                message.id,
                part,
                ordinal,
                user: message.role == 'user',
              ),
              partOrdinal: ordinal,
              uri: uri,
              mime: mime,
              source: message.role == 'user'
                  ? ContextImageSource.user
                  : ContextImageSource.assistant,
              label: part is FilePart
                  ? part.name
                  : uri.startsWith('data:')
                  ? 'Image ${ordinal + 1}'
                  : Uri.tryParse(uri)?.pathSegments.lastOrNull ??
                        'Image ${ordinal + 1}',
              unavailable: part is ImagePart
                  ? part.unavailable
                  : (part as FilePart).unavailable,
            ),
          );
        } else if (part is ToolCallPart) {
          // Most tool results are text. Avoid decoding the entire payload just
          // to find a missing or empty image list. Imported JSON can escape keys.
          final payload = part.payloadJson;
          if (!_nonEmptyToolImageList.hasMatch(payload) &&
              !payload.contains(r'\u')) {
            continue;
          }
          try {
            final event = jsonDecode(payload);
            if (event is! Map) continue;
            final rawMetadata = event['metadata'];
            final metadata = rawMetadata is Map
                ? rawMetadata.cast<String, dynamic>()
                : null;
            final name = (event['name'] ?? '').toString();
            final workspace = metadata?['workspace'];
            if (workspace != null &&
                (name != 'view_image' ||
                    workspace is! Map ||
                    workspace['status'] != 'ok' ||
                    workspace['tool'] != name)) {
              continue;
            }
            final uris = mcpResultImageUris(readMcpResultMetadata(metadata));
            final call = (event['id'] ?? 'part:$ordinal').toString();
            for (var i = 0; i < uris.length; i++) {
              final restored = readChatImageMetadata(name, metadata);
              if (name == 'view_image' &&
                  metadata?['chatImage'] != null &&
                  restored == null) {
                continue;
              }
              out.add(
                ChatContextImage(
                  identity: ContextImageIdentity(message.id, 'tool:$call', i),
                  partOrdinal: ordinal,
                  uri: uris[i],
                  unavailable: uris[i] == ImagePart.deleted.uri,
                  source: ContextImageSource.tool,
                  label: '$name · ${i + 1}',
                  workspacePath: _workspaceImagePath(metadata),
                  toolCallId: call,
                  materializationKey: restored?.sourceKey,
                  sourceContextKey: restored?.contextKey,
                  mime: restored?.mime ?? '',
                  workspaceSnapshot:
                      workspace != null || restored?.directAsset == true,
                ),
              );
            }
          } on FormatException {
            // Malformed persisted tool records are not authority to read files.
          }
        }
      }
    }
    return out;
  }

  /// Mask attachments in the request's copy of history before attachment
  /// processing, so OCR and the dedicated image endpoints respect exclusions.
  static ({List<ChatMessage> messages, Set<String> affectedRevisions})
  withoutExcludedAttachments(List<ChatMessage> messages, Set<String> excluded) {
    if (excluded.isEmpty) {
      return (messages: messages, affectedRevisions: const {});
    }
    final affectedRevisions = <String>{};
    final filtered = messages.map((message) {
      List<MessagePart>? parts;
      for (final (ordinal, part) in message.parts.indexed) {
        if (part is! ImagePart && part is! FilePart) continue;
        if (!excluded.contains(
          _attachmentIdentity(
            message.id,
            part,
            ordinal,
            user: message.role == 'user',
          ).key,
        )) {
          continue;
        }
        // Keep part ordinals and leave original text intact for prompt rules.
        (parts ??= message.parts.toList())[ordinal] = const TextPart('');
      }
      if (parts == null) return message;
      affectedRevisions.add(message.id);
      return message.copyWith(parts: parts);
    }).toList();
    return (messages: filtered, affectedRevisions: affectedRevisions);
  }

  static ContextImageIdentity _attachmentIdentity(
    String messageId,
    MessagePart part,
    int ordinal, {
    bool user = false,
  }) => switch (part) {
    ImagePart(generationItemId: final itemId?) when !user =>
      ContextImageIdentity(messageId, 'creation:$itemId'),
    _ => ContextImageIdentity(messageId, 'part:$ordinal'),
  };

  String registerGeneratedImage(ImagePart part) {
    final image = _add(
      ChatContextImage(
        identity: _attachmentIdentity(targetMessageId, part, 0),
        uri: part.uri,
        source: ContextImageSource.assistant,
        label: 'Generated image',
        mime: part.mime ?? '',
      ),
    );
    _newOutputHandles.add(image.handle);
    return image.handle;
  }

  ChatContextImage? generationReference(
    String handle, {
    required Set<String> allowedMessages,
    required ImageContextSettings currentSettings,
  }) {
    final image = _byHandle[handle];
    if (omitImages ||
        image == null ||
        !allowedMessages.contains(image.identity.messageId) ||
        !_isRecallable(image) ||
        _isExcluded(image, currentSettings.excluded)) {
      return null;
    }
    final latestAttachment =
        image.source == ContextImageSource.user &&
        image.identity.messageId == latestUserId &&
        activeHandles.contains(handle);
    if (!currentSettings.allowRecall &&
        !_isGeneratedImageInRequest(image) &&
        !latestAttachment) {
      return null;
    }
    return image;
  }

  // An edit uses the image produced by the conversation's own tool. Only
  // outputs in the selected request window qualify without history recall.
  bool _isGeneratedImageInRequest(ChatContextImage image) =>
      image.source == ContextImageSource.assistant &&
      image.identity.slot.startsWith('creation:') &&
      (image.identity.messageId == targetMessageId ||
          (_generatedReferencesInRequest.contains(image.handle) &&
              !compressedOwners.contains(image.identity.messageId)));

  static Future<void> omitExcludedMarkdownImages(
    List<Map<String, dynamic>> messages,
    List<ChatMessage> original,
    Set<String> excluded,
  ) async {
    if (excluded.isEmpty) return;
    final owners = {for (final key in excluded) key.split('|').first};
    final partsByOwner = <String, List<ChatContextImage>>{};
    for (final image in collect(
      original.where((m) => owners.contains(m.id)).toList(),
    )) {
      if (image.source == ContextImageSource.tool &&
          !image.isViewImageSnapshot) {
        continue;
      }
      partsByOwner.putIfAbsent(image.identity.messageId, () => []).add(image);
    }
    for (final message in messages) {
      // The tool's own image part gets its omission notice during projection.
      if (message['role'] == 'tool' && message['name'] == ViewImageTool.name) {
        continue;
      }
      final owner = message[imageContextOwnerKey];
      final raw = message['content'];
      if (owner is! String ||
          !owners.contains(owner) ||
          raw is! String ||
          !raw.contains('![')) {
        continue;
      }
      final parsed = await parseTextAndImages(
        raw,
        literalText: internalLiteralText(message),
        allowRemoteImages: true,
        allowLocalImages: true,
        validateRemoteImages: false,
      );
      var previous = 0;
      final kept = StringBuffer();
      for (final ref in parsed.images) {
        final normalized = SandboxPathResolver.dedupeKey(ref.src);
        final matching = partsByOwner[owner]?.where(
          (image) => SandboxPathResolver.dedupeKey(image.uri) == normalized,
        );
        final selected =
            excluded.contains(_markdownExclusionKey(owner, ref.src)) ||
            (matching != null &&
                matching.isNotEmpty &&
                matching.every(
                  (image) => excluded.contains(image.exclusionKey),
                ));
        if (!selected) continue;
        kept.write(raw.substring(previous, ref.offset!));
        kept.write(excludedImageContextText);
        previous = ref.endOffset!;
      }
      if (previous > 0) {
        message['content'] = (kept..write(raw.substring(previous))).toString();
      }
    }
  }

  static Map<String, String?> userTurnsFor(List<ChatMessage> messages) {
    final turns = <String, String?>{};
    String? user;
    for (final message in messages) {
      if (message.role == 'user') user = message.id;
      turns[message.id] = user;
    }
    return turns;
  }

  /// Markdown observations belong to their original message and text-part
  /// positions, even after that message leaves the active request window.
  static Future<List<ChatContextImage>> collectHistory(
    List<ChatMessage> messages, {
    required bool parseMarkdownImages,
    required bool allowRemoteImages,
    Set<String> excluded = const {},
  }) async {
    final excludedMarkdownOwners = {
      for (final key in excluded)
        if (key.contains('|markdown:')) key.split('|').first,
    };
    if (!parseMarkdownImages && excludedMarkdownOwners.isEmpty) {
      return collect(messages);
    }
    final result = <ChatContextImage>[];
    for (final message in messages) {
      final items = collect([message]);
      final order = {
        for (final image in items) image.key: image.partOrdinal ?? 0,
      };
      final hasExcludedMarkdown = excludedMarkdownOwners.contains(message.id);
      if ((parseMarkdownImages || hasExcludedMarkdown) &&
          message.content.contains('![') &&
          message.providerArtifactSnapshot[carriedTextOnlyArtifactKind] !=
              'true') {
        final parsed = await parseTextAndImages(
          message.content,
          imageReferences: {
            for (final image in items)
              if (image.isViewImageSnapshot) image.uri: image.uri,
          },
          literalText: message.role == 'user'
              ? UiUserContextParts.read(message.parts).context?.exactText
              : null,
          allowRemoteImages: allowRemoteImages || hasExcludedMarkdown,
          allowLocalImages: true,
          validateRemoteImages: false,
        );
        final source = message.role == 'user'
            ? ContextImageSource.user
            : ContextImageSource.assistant;
        final spans = <({int end, int ordinal})>[];
        var offset = 0;
        for (var i = 0; i < message.parts.length; i++) {
          if (message.parts[i] case TextPart(:final text)) {
            offset += text.length;
            spans.add((end: offset, ordinal: i));
          }
        }
        var span = 0;
        for (final ref in parsed.images) {
          while (span + 1 < spans.length &&
              (ref.offset ?? 0) >= spans[span].end) {
            span++;
          }
          final ordinal = spans.isEmpty ? 0 : spans[span].ordinal;
          final normalized = SandboxPathResolver.dedupeKey(ref.src);
          if ((!parseMarkdownImages ||
                  (!allowRemoteImages && isRemoteHttpUrl(ref.src))) &&
              !excluded.contains(_markdownExclusionKey(message.id, ref.src))) {
            continue;
          }
          final existing = items
              .where(
                (im) =>
                    im.source == source &&
                    SandboxPathResolver.dedupeKey(im.uri) == normalized,
              )
              .firstOrNull;
          if (existing != null) {
            if (ordinal < order[existing.key]!) order[existing.key] = ordinal;
            continue;
          }
          final image = ChatContextImage(
            identity: ContextImageIdentity.markdown(message.id, normalized),
            uri: ref.src,
            source: source,
            label: 'Image',
            partOrdinal: ordinal,
          );
          items.add(image);
          order[image.key] = ordinal;
        }
      }
      final rank = {for (var i = 0; i < items.length; i++) items[i].key: i};
      items.sort((a, b) {
        final position = order[a.key]!.compareTo(order[b.key]!);
        return position != 0 ? position : rank[a.key]!.compareTo(rank[b.key]!);
      });
      result.addAll(items);
    }
    return result;
  }

  ChatContextImage _add(ChatContextImage image) {
    final existing = _byHandle[image.handle];
    if (existing != null) return existing;
    _userTurns.putIfAbsent(
      image.identity.messageId,
      () => image.source == ContextImageSource.user
          ? image.identity.messageId
          : latestUserId,
    );
    images.add(image);
    _byHandle[image.handle] = image;
    return image;
  }

  bool _preferForSending(
    ChatContextImage candidate,
    ChatContextImage? previous,
  ) {
    if (previous == null) return true;
    if (!_isRecallable(candidate)) return false;
    return !_isRecallable(previous) ||
        (settings.pinned.contains(candidate.key) &&
            !settings.pinned.contains(previous.key));
  }

  ChatContextImage _userImage(
    String owner,
    String uri,
    String mime,
    ContextImageSource source,
  ) {
    final prepared = _byHandle[referenceHandle(uri)];
    if (prepared != null &&
        prepared.identity.messageId == owner &&
        prepared.source == source) {
      activeHandles.add(prepared.handle);
      return prepared;
    }
    final normalized = SandboxPathResolver.dedupeKey(uri);
    ChatContextImage? selected;
    for (final image in images) {
      if (image.identity.messageId == owner &&
          image.source == source &&
          SandboxPathResolver.dedupeKey(image.uri) == normalized) {
        if (_preferForSending(image, selected)) selected = image;
        if (_isRecallable(image) &&
            (settings.pinned.isEmpty || settings.pinned.contains(image.key))) {
          break;
        }
      }
    }
    final added =
        selected ??
        _add(
          ChatContextImage(
            identity: ContextImageIdentity.markdown(owner, normalized),
            uri: uri,
            mime: mime,
            source: source,
            label: 'Image',
          ),
        );
    activeHandles.add(added.handle);
    return added;
  }

  // Keep both attachment and creation IDs with the message that owns them.
  // Later attachments can then extend the prompt without rewriting its tools.
  void _identifyGenerationReferences(
    List<Map<String, dynamic>> messages, {
    required bool allowRemoteImages,
  }) {
    final byOwner = <String, Map<String, ChatContextImage>>{};
    for (final image in images) {
      final include = switch (image.source) {
        // OCR removes historical upload pixels from the prepared messages.
        // Their IDs still belong to those turns for image editing.
        ContextImageSource.user =>
          activeHandles.contains(image.handle) ||
              (omitUserImages &&
                  image.identity.slot.startsWith('part:') &&
                  (allowRemoteImages || !isRemoteHttpUrl(image.uri))),
        ContextImageSource.assistant => image.identity.slot.startsWith(
          'creation:',
        ),
        ContextImageSource.tool => false,
      };
      if (include && _isRecallable(image)) {
        final owned = byOwner[image.identity.messageId] ??= {};
        final key = image.source == ContextImageSource.user
            ? SandboxPathResolver.dedupeKey(image.uri)
            : image.handle;
        if (_preferForSending(image, owned[key])) owned[key] = image;
      }
    }
    for (final message in messages.reversed) {
      if (byOwner.isEmpty) break;
      final role = message['role'];
      if (role != 'assistant' && role != 'user') continue;
      final owned = byOwner.remove(message[imageContextOwnerKey]);
      if (owned == null) continue;
      final ids = owned.values.map((image) => image.handle);
      if (role == 'assistant') {
        _generatedReferencesInRequest.addAll(ids);
        if (message.containsKey('tool_calls')) continue;
      }
      _writeGenerationIds(message, ids);
    }
  }

  void _writeGenerationIds(Map<String, dynamic> message, Iterable<String> ids) {
    if (ids.isEmpty) return;
    final upload = message['role'] == 'user';
    if (upload) {
      _unannotatedUploads[message] ??= {
        'content': message['content'],
        if (message.containsKey(carriedWireKey))
          carriedWireKey: message[carriedWireKey],
      };
    }
    final label = upload ? 'Attached image IDs' : 'Generated image IDs';
    final hint = '[$label: ${ids.join(', ')}]';
    String append(String text) {
      if (text.isEmpty) return hint;
      if (text == hint || text.endsWith('\n$hint')) return text;
      return '$text\n\n$hint';
    }

    Object? annotate(Object? content, String textType) {
      if (content is String) return append(content);
      if (content is! List) return content;
      final index = content.lastIndexWhere(
        (p) => p is Map && p['text'] is String,
      );
      if (index < 0) {
        return [
          ...content,
          {'type': textType, 'text': hint},
        ];
      }
      final part = content[index] as Map;
      return [
        ...content.take(index),
        {...part, 'text': append(part['text'] as String)},
        ...content.skip(index + 1),
      ];
    }

    message['content'] = annotate(message['content'], 'text');
    if (_parsedText[message] case final parsed?) {
      _parsedText[message] = append(parsed);
    }
    // Responses replays the frozen wire instead of the carried message's text.
    if (message[carriedWireKey] case final Map wire) {
      message[carriedWireKey] = {
        ...wire,
        'content': annotate(wire['content'], 'input_text'),
      };
    }
  }

  /// Runs after OCR and attachment descriptions, before any local inlining.
  /// The existing parser preserves code/literal blocks; no image regex rewrites
  /// user text. Metadata and side-channel paths resolve to the same occurrence.
  Future<List<String>> prepareMessages(
    List<Map<String, dynamic>> messages,
    List<String> userPaths, {
    required bool parseMarkdownImages,
    required bool allowRemoteImages,
    bool includeGeneratedReferences = false,
  }) async {
    activeHandles.clear();
    _generatedReferencesInRequest.clear();
    // Edits can move a snapshot link ahead of its tool call in the same reply.
    // Only match tool results that are actually in this request.
    final snapshots = <String, Map<String, String>>{};
    for (final message in messages) {
      if (message['role'] == 'tool') {
        final metadata = (message['metadata'] as Map?)?.cast<String, dynamic>();
        final workspace = metadata?['workspace'];
        final name = (message['name'] ?? '').toString();
        if (workspace == null ||
            (name == 'view_image' &&
                workspace is Map &&
                workspace['tool'] == name &&
                workspace['status'] == 'ok')) {
          for (final ref in toolReferences(
            name,
            mcpResultImageUris(readMcpResultMetadata(metadata)),
            metadata,
            message['tool_call_id']?.toString(),
          )) {
            final handle = referenceHandle(ref)!;
            activeHandles.add(handle);
            final image = _byHandle[handle]!;
            if (image.isViewImageSnapshot) {
              final links = snapshots[image.identity.messageId] ??= {};
              links[image.uri] = image.uri;
            }
          }
        }
      }
    }
    for (final message in messages) {
      if (message['role'] == 'tool') continue;
      final owner = message[imageContextOwnerKey]?.toString();
      if (owner == null) continue;
      final source = message['role'] == 'user'
          ? ContextImageSource.user
          : ContextImageSource.assistant;
      if (owner.startsWith(carriedPrefix)) {
        // Recover the frozen occurrences from the original history. Edits change
        // only the text, so a new Markdown link can never authorize new pixels.
        final handles =
            (message[carriedImageHandlesKey] as List?)?.whereType<String>() ??
            const <String>[];
        final sourceId = carriedSourceId(owner);
        final selected = <String, ChatContextImage>{};
        for (final handle in handles) {
          final image = _byHandle[handle];
          if (image == null ||
              image.identity.messageId != sourceId ||
              image.source != ContextImageSource.user ||
              _isUnavailable(image) ||
              (!parseMarkdownImages &&
                  image.identity.slot.startsWith('markdown:')) ||
              (!allowRemoteImages && isRemoteHttpUrl(image.uri))) {
            continue;
          }
          final uri = SandboxPathResolver.dedupeKey(image.uri);
          if (_preferForSending(image, selected[uri])) selected[uri] = image;
        }
        final refs = <Map<String, dynamic>>[];
        for (final image in selected.values) {
          activeHandles.add(image.handle);
          refs.add({'uri': image.reference, 'mime': image.mediaType});
        }
        message[multimodalInternalMediaPathsKey] = refs;
        if (includeGeneratedReferences && !omitImages) {
          _writeGenerationIds(
            message,
            selected.values.where(_isRecallable).map((image) => image.handle),
          );
        }
        continue;
      }
      final raw = message['content'];
      final links = snapshots[owner];
      // Native compaction can still parse Markdown when ordinary sends skip it.
      if (links != null && raw is String && raw.contains('![')) {
        message[multimodalInternalImageReferencesKey] = links;
      }
      if (raw is String && parseMarkdownImages) {
        final parsed = await parseTextAndImages(
          raw,
          literalText: internalLiteralText(message),
          imageReferences: links ?? const {},
          allowLocalImages: true,
          allowRemoteImages: allowRemoteImages,
          validateRemoteImages: false,
        );
        if (parsed.images.isNotEmpty) {
          _parsedText[message] = parsed.text;
          message[multimodalInternalImageReferencesKey] = {
            ...?links,
            for (final ref in parsed.images)
              ref.src: _userImage(owner, ref.src, '', source).reference,
          };
        }
      }
      final refs = parseInternalMediaRefs(
        message[multimodalInternalMediaPathsKey],
      );
      if (refs.isNotEmpty) {
        message[multimodalInternalMediaPathsKey] = [
          for (final ref in refs)
            {
              'uri':
                  isImageMime(mimeForInternalMediaRef(ref)) &&
                      (allowRemoteImages || !isRemoteHttpUrl(ref.uri))
                  ? _userImage(owner, ref.uri, ref.mime ?? '', source).reference
                  : ref.uri,
              'mime': ref.mime,
            },
        ];
      }
    }
    final paths = preparePaths(userPaths, allowRemoteImages: allowRemoteImages);
    if (includeGeneratedReferences && !omitImages) {
      _identifyGenerationReferences(
        messages,
        allowRemoteImages: allowRemoteImages,
      );
    }
    return paths;
  }

  /// The composer has a separate media channel. Resolve it to the same
  /// occurrence as message metadata so adapters deduplicate before encoding.
  List<String> preparePaths(
    List<String> paths, {
    bool allowRemoteImages = true,
  }) => [
    for (final uri in paths)
      (() {
        if (latestUserId == null ||
            (!allowRemoteImages && isRemoteHttpUrl(uri))) {
          return uri;
        }
        if (referenceHandle(uri) case final handle?) {
          final image = _byHandle[handle];
          if (image?.source == ContextImageSource.user &&
              image?.identity.messageId == latestUserId) {
            activeHandles.add(handle);
          }
          return uri;
        }
        final knownImage = images.any(
          (image) =>
              image.source == ContextImageSource.user &&
              image.identity.messageId == latestUserId &&
              SandboxPathResolver.dedupeKey(image.uri) ==
                  SandboxPathResolver.dedupeKey(uri),
        );
        if (knownImage || isImageMime(inferMediaMimeFromSource(uri))) {
          return _userImage(
            latestUserId!,
            uri,
            '',
            ContextImageSource.user,
          ).reference;
        }
        return uri;
      })(),
  ];

  List<String> toolReferences(
    String name,
    List<String> uris,
    Map<String, dynamic>? metadata,
    String? callId,
  ) {
    final restored = readChatImageMetadata(name, metadata);
    if (name == 'view_image' &&
        metadata?['chatImage'] != null &&
        restored == null) {
      return [];
    }
    final owner =
        metadata?[imageContextOwnerKey]?.toString() ?? targetMessageId;
    final call =
        metadata?[imageContextCallKey]?.toString() ??
        callId ??
        '$name:${uris.join('|')}';
    return [
      for (var i = 0; i < uris.length; i++)
        _add(
          ChatContextImage(
            identity: ContextImageIdentity(owner, 'tool:$call', i),
            uri: uris[i],
            source: ContextImageSource.tool,
            label: '$name · ${i + 1}',
            workspacePath: _workspaceImagePath(metadata),
            toolCallId: call,
            materializationKey: restored?.sourceKey,
            sourceContextKey: restored?.contextKey,
            mime: restored?.mime ?? '',
            workspaceSnapshot:
                metadata?['workspace'] != null || restored?.directAsset == true,
          ),
        ).reference,
    ];
  }

  /// Only an occurrence in this conversation after its clear boundary grants
  /// access. A caller cannot supply a filesystem path or a foreign asset ID.
  ClientToolResult readImage(
    String handle, {
    Set<String>? allowedMessages,
    Set<String> excluded = const {},
    int offset = 0,
    bool allowHistory = true,
  }) {
    if (!(canRecall && allowHistory) && !canViewNewOutput) {
      return const ClientToolResult(
        'Image recall is disabled for this request. Ask the user to attach the image again if needed.',
      );
    }
    bool available(ChatContextImage image) =>
        (canRecall && allowHistory || _freshOutput(image)) &&
        _isRecallable(image) &&
        !_isExcluded(image, excluded) &&
        (allowedMessages == null ||
            allowedMessages.contains(image.identity.messageId));
    if (handle.isEmpty) {
      final found = images.where(available).toList();
      final start = offset.clamp(0, found.length);
      final page = found.skip(start).take(30).toList();
      return ClientToolResult(
        jsonEncode({
          'images': [
            for (final image in page)
              {
                'image_id': image.handle,
                'source': image.source.name,
                'label': image.label,
              },
          ],
          if (start + page.length < found.length)
            'next_offset': start + page.length,
        }),
      );
    }
    final source = _byHandle[handle];
    if (source == null || !available(source)) {
      return ClientToolResult(
        'Image is unavailable in the current conversation context. '
        '${images.any(available) ? 'Call view_image without image_id to list available images.' : 'Ask the user to attach it again.'}',
      );
    }
    return ClientToolResult(
      'Image $handle',
      metadata: {
        kMcpResultMetadataKey: mcpResultMetadata([
          source.creationUri ?? source.uri,
        ]),
        'chatImage': {
          'version': 1,
          'sourceKey':
              source.materializationKey ??
              (source.creationItemId == null
                  ? source.key
                  : ContextImageIdentity(
                      source.identity.messageId,
                      'creation:${source.creationItemId}',
                    ).key),
          'contextKey': _exclusionSourceKey(source) ?? source.exclusionKey,
          'directAsset':
              source.source != ContextImageSource.tool ||
              source.workspaceSnapshot,
          'mime': source.mediaType,
        },
      },
    );
  }

  static bool isReadImageResult(String name, Map<String, dynamic>? metadata) =>
      readChatImageMetadata(name, metadata) != null;

  bool ownsUri(String uri) => images.any(
    (image) =>
        !_isUnavailable(image) &&
        SandboxPathResolver.dedupeKey(image.uri) ==
            SandboxPathResolver.dedupeKey(uri),
  );

  /// Resolve the MIME of a local image reference before a provider filters it.
  Future<String?> localReferenceMime(String reference, String mime) async {
    final image = _byHandle[referenceHandle(reference)];
    if (image == null) return mime;
    if (omitImages || !_isRecallable(image)) return null;
    if (isRemoteOrDataUri(image.uri)) return mime;
    final file = await _localAssetFile(image);
    if (file == null) return mime;
    return preferImageSignature(mime, await sniffMimeFromFile(file.path));
  }

  Future<bool> canReferenceSnapshot(String reference, String uri) async {
    final image = _byHandle[referenceHandle(reference)];
    return !omitImages &&
        image != null &&
        image.uri == uri &&
        image.isViewImageSnapshot &&
        _isRecallable(image) &&
        await estimatedBytes(image) != null;
  }

  String omittedText(String handle, {String? reason}) {
    if (omitImages) return '[Image omitted for this request by the user.]';
    final image = _byHandle[handle];
    if (image != null && _isExcluded(image)) {
      return excludedImageContextText;
    }
    if (reason == 'unavailable') {
      return '[Image $handle unavailable. Ask the user to attach it again.]';
    }
    final instruction =
        canImageInput && viewImageUris.contains(_byHandle[handle]?.uri)
        ? 'Use view_image on the attached Path when needed.'
        : hasRecallableImages
        ? 'Use view_image with this image_id when needed.'
        : 'Ask the user to attach it again if needed.';
    return '[Image $handle omitted. $instruction]';
  }

  Future<String?> _load(ChatContextImage image) async {
    if (_isUnavailable(image)) return null;
    // Deletion can happen between tool rounds while encoded pixels are cached.
    final original = image.creationItemId == null
        ? null
        : await _localAssetFile(image);
    if (image.creationItemId != null && original == null) {
      _loads.remove(image.key);
      _unavailableSources.add(image.materializationKey ?? image.key);
      return null;
    }
    return _loads.putIfAbsent(image.key, () async {
      final data = await _readPixels(image, original);
      if (data == null) {
        _unavailableSources.add(image.materializationKey ?? image.key);
      }
      return data;
    });
  }

  Future<String?> _snapshotDataUrl(ChatContextImage image) =>
      McpImageSnapshot.readDataUrl(
        image.uri,
        cacheKey: image.materializationKey ?? image.key,
      );

  Future<String?> _readPixels(ChatContextImage source, File? original) async {
    if (loader != null) return loader!(source);
    if (original != null) {
      if (isSvgImageSource(original.path)) {
        try {
          final png = await SvgImageProvider(original.path).pngBytes(scale: 1);
          return 'data:image/png;base64,${await Isolate.run(() => base64Encode(png))}';
        } catch (_) {
          return null;
        }
      }
      return tryEncodeBase64DataUrl(
        original.path,
        explicitMime: source.mediaType,
      );
    }
    if (source.source == ContextImageSource.tool) {
      if (source.workspaceSnapshot) {
        if (source.uri.startsWith('data:')) return source.uri;
        if (isRemoteHttpUrl(source.uri)) return _snapshotDataUrl(source);
        return tryEncodeBase64DataUrl(
          source.uri,
          explicitMime: source.mediaType,
        );
      }
      return _snapshotDataUrl(source);
    }
    if (isRemoteHttpUrl(source.uri) && inlineRemoteUsers) {
      return _snapshotDataUrl(source);
    }
    if (source.uri.startsWith('data:') || isRemoteHttpUrl(source.uri)) {
      return source.uri;
    }
    return tryEncodeBase64DataUrl(source.uri, explicitMime: source.mediaType);
  }

  Future<File?> _localAssetFile(ChatContextImage image) async {
    if (image.invalidCreationOrigin) return null;
    if (image.creationUri case final uri?) {
      if (ownsCreationImage case final check? when !await check(uri)) {
        return null;
      }
      return SandboxPathResolver.managedFile(uri);
    }
    final path = SandboxPathResolver.resolveForIo(image.uri);
    if (path == null) return null;
    if (image.source == ContextImageSource.tool && !image.workspaceSnapshot) {
      return McpImageSnapshot.localFile(image.uri);
    }
    return File(path);
  }

  Future<int?> estimatedBytes(ChatContextImage image) =>
      _sizes.putIfAbsent(image.key, () => _estimateBytes(image));

  /// Confirm the bytes that a verbatim user attachment can contribute before
  /// rejecting a request. A cached preview size can outlive a changed file.
  Future<int> _readableUserImageBytes(ChatContextImage image) async {
    if (_isUnavailable(image)) return 0;
    final cached = _loads[image.key];
    if (cached != null) return wireImageBytes(await cached ?? '');
    if (image.uri.startsWith('data:')) return wireImageBytes(image.uri);
    final file = await _localAssetFile(image);
    if (file == null) return 0;
    try {
      final handle = await file.open();
      try {
        return ImageContextPlanner.base64Bytes(await handle.length());
      } finally {
        await handle.close();
      }
    } on FileSystemException {
      return 0;
    }
  }

  Future<int?> _estimateBytes(ChatContextImage image) async {
    if (_isUnavailable(image)) return null;
    if (image.uri.startsWith('data:')) return wireImageBytes(image.uri);
    if (image.isRemote) {
      // Remote snapshots are resized before inlining. Cold previews need no fetch.
      return image.source == ContextImageSource.tool || inlineRemoteUsers
          ? math.min(
              budget.singleImageBytes,
              ImageContextPlanner.base64Bytes(ToolImage.maxEncodedBytes),
            )
          : 0;
    }
    final file = await _localAssetFile(image);
    if (file == null) return null;
    final stat = await file.stat();
    if (stat.type != FileSystemEntityType.file) return null;
    _localImageVersions[image.exclusionKey] =
        '${stat.size}:${stat.modified.microsecondsSinceEpoch}:${stat.changed.microsecondsSinceEpoch}';
    return ImageContextPlanner.base64Bytes(stat.size);
  }

  /// Native compaction can retain encoded pixels without their local reference.
  /// Only compare local candidates of matching size. Token accounting can
  /// reuse measured usage when the retained image sources match the preview.
  Future<void> _includeInlineImageSources(
    Set<String> externalUrls,
    Set<String> included,
  ) async {
    final inlineBySize = <int, List<String>>{};
    for (final url in externalUrls) {
      if (!url.startsWith('data:image/')) continue;
      final comma = url.indexOf(',');
      if (comma < 0 || !url.substring(0, comma).endsWith(';base64')) continue;
      inlineBySize.putIfAbsent(wireImageBytes(url), () => []).add(url);
    }
    if (inlineBySize.isEmpty) return;

    final candidates = <int, List<ChatContextImage>>{};
    for (final image in images) {
      final sourceKey = image.materializationKey ?? image.key;
      if (included.contains(sourceKey) || !_isRecallable(image)) continue;
      // Do not fetch remote images merely to discover whether they are visible.
      if (image.uri.startsWith('data:') || isRemoteHttpUrl(image.uri)) return;
      try {
        final size = await estimatedBytes(image);
        if (size == null || !inlineBySize.containsKey(size)) return;
        candidates.putIfAbsent(size, () => []).add(image);
      } on FileSystemException {
        return;
      }
    }
    for (final group in candidates.entries) {
      final inlineHashes = (await Future.wait([
        for (final url in inlineBySize[group.key]!)
          _inlineImageHashes.putIfAbsent(url, () => _hashInlineImage(url)),
      ])).whereType<Digest>().toSet();
      for (final image in group.value) {
        final sourceKey = image.materializationKey ?? image.key;
        final hash = await _localImageHash(image);
        if (hash == null || !inlineHashes.contains(hash)) return;
        included.add(sourceKey);
      }
    }
  }

  Future<Digest?> _localImageHash(ChatContextImage image) => _localImageHashes
      .putIfAbsent(image.materializationKey ?? image.key, () async {
        try {
          final file = await _localAssetFile(image);
          return file == null ? null : await sha256.bind(file.openRead()).first;
        } on FileSystemException {
          return null;
        }
      });

  Future<bool> _matchesRetainedImage(ChatContextImage image, String url) async {
    if (image.uri == url) return true;
    if (!url.startsWith('data:image/')) {
      return SandboxPathResolver.dedupeKey(image.uri) ==
          SandboxPathResolver.dedupeKey(url);
    }
    final inline = image.uri.startsWith('data:');
    try {
      final size = inline
          ? wireImageBytes(image.uri)
          : await estimatedBytes(image);
      if (size == null || size != wireImageBytes(url)) return false;
      final hash = await _inlineImageHashes.putIfAbsent(
        url,
        () => _hashInlineImage(url),
      );
      return hash != null &&
          hash ==
              (inline
                  ? await _inlineImageHashes.putIfAbsent(
                      image.uri,
                      () => _hashInlineImage(image.uri),
                    )
                  : await _localImageHash(image));
    } on FileSystemException {
      return false;
    }
  }

  /// Responses can replay plaintext user and tool items next to the opaque
  /// compaction result. Check their pixels within the recorded owner's images
  /// when available, and leave the opaque item itself untouched.
  Future<Map<String, dynamic>> _omitExcludedRetainedImages(
    Map<String, dynamic> body,
  ) async {
    final input = body['input'];
    bool retainedItem(Object? item) =>
        item is Map &&
        (item[nativeCompactionWireKey] == true || item[carriedWireKey] == true);
    if (settings.excluded.isEmpty ||
        input is! List ||
        !input.any(retainedItem) ||
        !images.any(_isExcluded)) {
      return body;
    }
    final byOwner = <String, List<ChatContextImage>>{};
    for (final image in images) {
      byOwner.putIfAbsent(image.identity.messageId, () => []).add(image);
    }
    Future<int?> retainedLimit(
      String url,
      List<ChatContextImage>? ownerImages,
    ) async {
      for (final candidates in [if (ownerImages != null) ownerImages, images]) {
        var hasExcluded = false;
        var allowed = 0;
        for (final image in candidates) {
          if (!await _matchesRetainedImage(image, url)) continue;
          if (_isExcluded(image)) {
            hasExcluded = true;
          } else {
            allowed++;
          }
        }
        if (!hasExcluded && allowed == 0) continue;
        // Responses can append assistant images to a user item. If its owner
        // has no matching image, mask only when every known copy is excluded.
        return hasExcluded &&
                (identical(candidates, ownerImages) || allowed == 0)
            ? allowed
            : null;
      }
      return null;
    }

    final retained = <dynamic>[];
    for (final item in input) {
      if (item is! Map || !retainedItem(item)) {
        retained.add(item);
        continue;
      }
      final field = nativeCompactionPartsField(item);
      final parts = item[field];
      if (parts is! List) {
        retained.add(item);
        continue;
      }
      final rawOwner = item[historySourceKey];
      final ownerImages = rawOwner is String
          ? byOwner[carriedSourceId(rawOwner)]
          : null;
      final remainingByUrl = <String, int?>{};
      final updated = <dynamic>[];
      for (final part in parts) {
        final url = part is Map && part['type'] == 'input_image'
            ? userImageUrl(part)
            : null;
        if (url == null || url.isEmpty) {
          updated.add(part);
          continue;
        }
        if (!remainingByUrl.containsKey(url)) {
          remainingByUrl[url] = await retainedLimit(url, ownerImages);
        }
        final remaining = remainingByUrl[url];
        if (remaining != null && remaining > 0) {
          remainingByUrl[url] = remaining - 1;
        }
        updated.add(
          remaining == 0
              ? _textPart(
                  Map<String, dynamic>.from(part as Map),
                  excludedImageContextText,
                )
              : part,
        );
      }
      retained.add({...item, field: updated});
    }
    return {...body, 'input': retained};
  }

  // Capture only the immutable URL, never the generation's context/asset cache.
  static Future<Digest?> _hashInlineImage(String url) => Isolate.run(() {
    try {
      return sha256.convert(UriData.parse(url).contentAsBytes());
    } on FormatException {
      // Opaque provider content must still be sent unchanged.
      return null;
    }
  });

  Future<Set<String>> historyOmissions() async {
    final excluded = {
      for (final image in images)
        if (_isExcluded(image)) image.key,
    };
    if (!settings.automatic) return excluded;
    // The adapters merge duplicate attachments within one message. Tool
    // results and later messages still own independent image occurrences.
    final groups =
        <(String, ContextImageSource, String), List<ChatContextImage>>{};
    for (final image in images) {
      if (excluded.contains(image.key) ||
          image.unavailable ||
          image.invalidCreationOrigin) {
        continue;
      }
      // Chat generation outputs are replayed as IDs. An explicit view_image
      // result or reattachment has its own pixel-bearing occurrence.
      if (image.source == ContextImageSource.assistant &&
          image.creationItemId != null) {
        continue;
      }
      if (image.source != ContextImageSource.tool &&
          isRemoteHttpUrl(image.uri) &&
          !allowsRemoteUserImages) {
        continue;
      }
      if (omitUserImages &&
          image.source == ContextImageSource.user &&
          !activeHandles.contains(image.handle)) {
        continue;
      }
      final ref = image.source == ContextImageSource.tool
          ? image.key
          : SandboxPathResolver.dedupeKey(image.uri);
      (groups[(image.identity.messageId, image.source, ref)] ??= []).add(image);
    }
    final candidates = <ImageContextCandidate>[];
    for (final group in groups.values) {
      final image = group.first;
      final bytes = await estimatedBytes(image);
      if (bytes == null) continue;
      candidates.add(
        ImageContextCandidate(
          key: image.key,
          source: image.source,
          encodedBytes: bytes,
          userMessageId: image.source == ContextImageSource.user
              ? image.identity.messageId
              : null,
          userTurnId: _userTurns[image.identity.messageId],
          protected: group.any((item) => settings.pinned.contains(item.key)),
        ),
      );
    }
    final omitted = ImageContextPlanner.historyOmissions(
      candidates,
      maxBytes: budget.totalImageBytes,
      maxSingleBytes: budget.singleImageBytes,
      maxImages: budget.imageCount,
      historyImageLimit: settings.historyImageLimit,
      latestUserId: latestUserId,
    );
    return {
      ...excluded,
      for (final group in groups.values)
        if (omitted.contains(group.first.key))
          for (final image in group) image.key,
    };
  }

  /// Match a deferred occurrence from an earlier carried turn to the frozen
  /// handles of its original user. Only user images may cross compression.
  bool matchesCarriedImage(
    String handle,
    Set<String> originals,
    String sourceId,
  ) {
    final img = _byHandle[handle];
    if (img == null ||
        img.source != ContextImageSource.user ||
        carriedSourceId(img.identity.messageId) != sourceId) {
      return false;
    }
    return originals.contains(
      ContextImageIdentity(
        sourceId,
        img.identity.slot,
        img.identity.imageIndex,
      ).handle,
    );
  }

  static String? userImageUrl(Map part) {
    if (part['type'] == 'input_image') {
      return (part['image_url'] ?? '').toString();
    }
    if (part['type'] == 'image_url' && part['image_url'] is Map) {
      return (part['image_url']['url'] ?? '').toString();
    }
    final source = part['source'];
    if (part['type'] == 'image' && source is Map) {
      if (source['url'] case final String url) return url;
      if (source['data'] case final String data) {
        return 'data:${source['media_type']};base64,$data';
      }
    }
    final data =
        part['inlineData'] ??
        part['inline_data'] ??
        part['fileData'] ??
        part['file_data'];
    if (data is Map) {
      final mime = data['mimeType'] ?? data['mime_type'];
      if (mime is String && mime.startsWith('image/')) {
        return (data['fileUri'] ??
                data['file_uri'] ??
                'data:$mime;base64,${data['data']}')
            .toString();
      }
    }
    return null;
  }

  static String? referenceHandle(String value) {
    final marker = value.indexOf(_referencePrefix);
    if (marker < 0 || !(value.startsWith('data:') || marker == 0)) return null;
    return value.substring(marker + _referencePrefix.length);
  }

  static int wireImageBytes(String url) {
    if (!url.startsWith('data:')) return 0;
    final comma = url.indexOf(',');
    return comma < 0 ? 0 : url.length - comma - 1;
  }

  /// Only visits protocol-owned content arrays. Tool arguments, JSON tool
  /// output, thinking/signatures and user text are never interpreted as images.
  static dynamic _mapContent(
    dynamic value,
    dynamic Function(Map<String, dynamic>, String) image,
  ) {
    if (value is! List) return value;
    return [for (final part in value) _mapPart(part, image)];
  }

  static dynamic _mapPart(
    dynamic value,
    dynamic Function(Map<String, dynamic>, String) image,
  ) {
    if (value is! Map) return value;
    final part = Map<String, dynamic>.from(value);
    final url = userImageUrl(part);
    if (url != null) return image(part, url);
    if (part['type'] == 'tool_result') {
      part['content'] = _mapContent(part['content'], image);
    }
    return part;
  }

  static Map<String, dynamic> _mapBody(
    Map<String, dynamic> body,
    dynamic Function(Map<String, dynamic>, String) image, {
    void Function(String)? nativeImage,
    bool mapNativeImages = false,
  }) {
    final result = Map<String, dynamic>.from(body);
    for (final key in ['messages', 'input', 'contents']) {
      final messages = body[key];
      if (messages is! List) continue;
      result[key] = [
        for (final value in messages)
          if (value is Map)
            (() {
              final message = Map<String, dynamic>.from(value)
                ..remove(imageContextOwnerKey)
                ..remove(multimodalInternalImageReferencesKey);
              if ((message[nativeCompactionWireKey] == true ||
                      message[carriedWireKey] == true) &&
                  !mapNativeImages) {
                if (nativeImage != null) {
                  dynamic observe(Map<String, dynamic> part, String url) {
                    nativeImage(url);
                    return part;
                  }

                  for (final field in ['content', 'parts']) {
                    _mapContent(message[field], observe);
                  }
                  if (message['type'] == 'function_call_output' ||
                      message['type'] == 'custom_tool_call_output') {
                    _mapContent(message['output'], observe);
                  }
                }
                return message;
              }
              for (final field in ['content', 'parts']) {
                if (message.containsKey(field)) {
                  message[field] = _mapContent(message[field], image);
                }
              }
              if (message['type'] == 'function_call_output' ||
                  message['type'] == 'custom_tool_call_output') {
                message['output'] = _mapContent(message['output'], image);
              }
              return message;
            })()
          else
            value,
      ];
    }
    return result;
  }

  static Map<String, dynamic> _textPart(
    Map<String, dynamic> original,
    String text,
  ) =>
      original.containsKey('inlineData') ||
          original.containsKey('inline_data') ||
          original.containsKey('fileData') ||
          original.containsKey('file_data')
      ? {'text': text}
      : {
          'type': original['type'] == 'input_image' ? 'input_text' : 'text',
          'text': text,
          if (original.containsKey('cache_control'))
            'cache_control': original['cache_control'],
        };

  static Map<String, dynamic> _replaceImage(
    Map<String, dynamic> original,
    String url,
  ) {
    final part = Map<String, dynamic>.from(original);
    final comma = url.indexOf(',');
    final data = comma < 0 ? url : url.substring(comma + 1);
    final mime = url.startsWith('data:') ? mimeFromDataUrl(url) : 'image/png';
    if (part['type'] == 'image_url') {
      part['image_url'] = {...(part['image_url'] as Map), 'url': url};
    } else if (part['type'] == 'input_image') {
      part['image_url'] = url;
    } else if (part['type'] == 'image') {
      part['source'] = isRemoteHttpUrl(url)
          ? {'type': 'url', 'url': url}
          : {
              'type': 'base64',
              'media_type': normalizeClaudeImageMime(mime),
              'data': data,
            };
    } else if (isRemoteHttpUrl(url)) {
      // Gemini's user URL path is downloaded by its provider builder. Tools
      // always resolve to a local snapshot before reaching this boundary.
      return {
        'fileData': {'mimeType': mime, 'fileUri': url},
      };
    } else {
      final key = part.containsKey('inline_data')
          ? 'inline_data'
          : 'inlineData';
      final previous = part[key] as Map;
      part[key] = {
        ...previous,
        previous.containsKey('mime_type') ? 'mime_type' : 'mimeType': mime,
        'data': data,
      };
    }
    return part;
  }

  Future<Map<String, dynamic>> project(
    Map<String, dynamic> sourceBody, {
    Set<String> excludedOwners = const {},
    bool preserveSources = false,
  }) async {
    if (omitImages) {
      lastIncludedImageSources = const {};
      lastRequestImageCount = 0;
      final projected = _projectTools(
        _mapBody(
          sourceBody,
          (part, _) =>
              _textPart(part, '[Image omitted for this request by the user.]'),
          mapNativeImages: true,
        ),
        this,
      );
      return _validateProjectedBody(
        projected,
        preserveSources: preserveSources,
      );
    }
    final body = await _omitExcludedRetainedImages(sourceBody);
    final handles = <String>{};
    final occurrences = <String, int>{};
    final external = <String, String>{};
    final wireKeys = <String>[];
    var externalIndex = 0;
    void addExternal(String url) {
      final key = 'external:${externalIndex++}';
      wireKeys.add(key);
      external[key] = url;
    }

    _mapBody(body, (part, url) {
      final handle = referenceHandle(url);
      if (handle != null && _byHandle.containsKey(handle)) {
        handles.add(handle);
        wireKeys.add(_byHandle[handle]!.key);
        occurrences.update(handle, (n) => n + 1, ifAbsent: () => 1);
      } else if (handle == null) {
        addExternal(url);
      }
      return part;
    }, nativeImage: addExternal);
    final carriedHandles = {
      for (final field in ['input', 'messages', 'contents'])
        if (body[field] case final List items)
          for (final item in items.whereType<Map>())
            if (item[historySourceKey] case final String owner
                when owner.startsWith(carriedPrefix))
              if (item[carriedImageHandlesKey] case final List handles)
                ...handles.whereType<String>(),
    };
    final omittedByCount = {
      if (handles.isNotEmpty) ...await historyOmissions(),
      for (final image in images)
        if ((compressedOwners.contains(image.identity.messageId) ||
                excludedOwners.contains(image.identity.messageId)) &&
            !(image.source == ContextImageSource.user &&
                carriedHandles.contains(image.handle)))
          image.key,
    };
    final positions = <String, int>{};
    var position = 0;
    for (final key in wireKeys) {
      if (!omittedByCount.contains(key)) {
        final index = ++position;
        positions.putIfAbsent(key, () => index);
      }
    }
    void checkSingle(int bytes, String key) {
      if (bytes <= budget.singleImageBytes) return;
      throw ImageContextBudgetException(
        kind: ImageContextBudgetKind.singleImage,
        actual: bytes,
        limit: budget.singleImageBytes,
        imageIndex: positions[key],
        imageKey: key,
        pinned: settings.pinned.contains(key),
      );
    }

    final neededImages = [
      for (final image in _byHandle.values)
        if (handles.contains(image.handle) &&
            !omittedByCount.contains(image.key))
          image,
    ];
    final neededKeys = {for (final image in neededImages) image.key};
    _loads.removeWhere((key, _) => !neededKeys.contains(key));
    // Reject impossible pinned/current selections using file sizes before
    // allocating their Base64 strings. Remote pixels are checked after fetch.
    final estimates = <ImageContextCandidate>[];
    final originalUserImages = <ChatContextImage>[];
    var estimatedUserBytes = 0;
    for (final entry in neededImages) {
      final remote = isRemoteHttpUrl(entry.uri);
      final size = remote ? 0 : await estimatedBytes(entry) ?? 0;
      checkSingle(size, entry.key);
      final bytes = size * occurrences[entry.handle]!;
      // Ordinary local user attachments are inlined verbatim. Remote and
      // converted images only count toward the body once their bytes are known.
      if (!remote &&
          loader == null &&
          entry.source == ContextImageSource.user &&
          entry.creationItemId == null) {
        originalUserImages.add(entry);
        estimatedUserBytes += bytes;
      }
      estimates.add(
        ImageContextCandidate(
          key: entry.key,
          source: entry.source,
          encodedBytes: bytes,
          // References may be unreadable. Count only resolved pixels below.
          count: 0,
        ),
      );
    }
    var externalBytes = 0;
    for (final entry in external.entries) {
      final size = wireImageBytes(entry.value);
      checkSingle(size, entry.key);
      externalBytes += size;
      estimates.add(
        ImageContextCandidate(
          key: entry.key,
          source: ContextImageSource.user,
          encodedBytes: size,
        ),
      );
    }
    final totalImageLimit = budget.totalImageBytes;
    ImageContextPlanner.validateBudget(
      estimates,
      maxBytes: totalImageLimit,
      maxImages: budget.imageCount,
      minimum: true,
    );
    validateBodyBytes(externalBytes, minimum: true);
    if (estimatedUserBytes + externalBytes > budget.bodyBytes) {
      var confirmedBytes = externalBytes;
      for (final entry in originalUserImages) {
        confirmedBytes +=
            await _readableUserImageBytes(entry) * occurrences[entry.handle]!;
      }
      validateBodyBytes(confirmedBytes, minimum: true);
    }
    final urls = <String, String?>{};
    final candidates = <ImageContextCandidate>[
      for (final item in external.entries)
        ImageContextCandidate(
          key: item.key,
          source: ContextImageSource.user,
          encodedBytes: wireImageBytes(item.value),
          protected: true,
        ),
    ];
    var resolvedBytes = externalBytes;
    var resolvedCount = candidates.length;
    final oversize = <String>{};
    for (final entry in neededImages) {
      final url = urls[entry.handle] = await _load(entry);
      if (url == null) continue;
      final singleBytes = wireImageBytes(url);
      final protected =
          settings.pinned.contains(entry.key) ||
          (entry.source == ContextImageSource.user &&
              entry.identity.messageId == latestUserId);
      if (singleBytes > budget.singleImageBytes) {
        if (protected || !settings.automatic) {
          checkSingle(singleBytes, entry.key);
        }
        oversize.add(entry.key);
        continue;
      }
      final count = occurrences[entry.handle] ?? 1;
      candidates.add(
        ImageContextCandidate(
          key: entry.key,
          source: entry.source,
          count: count,
          encodedBytes: singleBytes * count,
          protected: protected,
        ),
      );
      resolvedBytes += singleBytes * count;
      resolvedCount += count;
      if ((totalImageLimit != null && resolvedBytes > totalImageLimit) ||
          resolvedCount > budget.imageCount) {
        // Stop before reading more images. The diagnostic explicitly reports
        // a measured lower bound rather than pretending this is the full size.
        ImageContextPlanner.validateBudget(
          candidates,
          maxBytes: totalImageLimit,
          maxImages: budget.imageCount,
          minimum: true,
        );
      }
      validateBodyBytes(resolvedBytes, minimum: true);
    }
    final omitted = {...omittedByCount, ...oversize};
    // The deterministic history replay owns eviction. The final wire check is
    // a hard guard, so a changing text size cannot silently resurrect images.
    final toolNotes = <String, List<String>>{};
    final externalUrls = external.values.toSet();
    final includedImageSources = <String>{
      for (final image in images)
        if (externalUrls.contains(image.uri))
          image.materializationKey ?? image.key,
    };
    lastRequestImageCount = 0;
    final projected = _mapBody(body, (part, url) {
      final handle = referenceHandle(url);
      if (handle == null) {
        lastRequestImageCount++;
        return part;
      }
      final entry = _byHandle[handle];
      final resolved = urls[handle];
      if (entry != null && !omitted.contains(entry.key) && resolved != null) {
        lastRequestImageCount++;
        includedImageSources.add(entry.materializationKey ?? entry.key);
        return _replaceImage(part, resolved);
      }
      final text = omittedText(
        handle,
        reason: entry != null && omitted.contains(entry.key)
            ? null
            : 'unavailable',
      );
      // Chat Completions injects tool images in a synthetic user message.
      // Put omissions back in their tool result and drop the synthetic row
      // when it has no pixels left. Other protocols keep native result parts.
      if (body['messages'] is List &&
          part['type'] == 'image_url' &&
          entry?.toolCallId != null) {
        toolNotes.putIfAbsent(entry!.toolCallId!, () => []).add(text);
        return <String, dynamic>{'_kelivo_omitted_tool_image': true};
      }
      return _textPart(part, text);
    }, nativeImage: (_) => lastRequestImageCount++);
    if (toolNotes.isNotEmpty && projected['messages'] is List) {
      final messages = (projected['messages'] as List)
          .cast<Map<String, dynamic>>();
      for (final message in messages) {
        if (message['role'] == 'tool') {
          final notes = toolNotes[message['tool_call_id']];
          if (notes != null) {
            message['content'] =
                '${message['content'] ?? ''}\n${notes.join('\n')}'.trim();
          }
        }
        final content = message['content'];
        if (content is List &&
            content.any(
              (p) => p is Map && p['_kelivo_omitted_tool_image'] == true,
            )) {
          final cleaned = <dynamic>[];
          var group = <dynamic>[];
          void flush() {
            final hasPixels = group.any(
              (p) => p is Map && p['type'] == 'image_url',
            );
            for (final part in group) {
              if (part is Map && part['_kelivo_omitted_tool_image'] == true) {
                continue;
              }
              if (!hasPixels &&
                  part is Map &&
                  part['type'] == 'text' &&
                  (part['text'] ?? '').toString().startsWith(
                    'Image returned by ',
                  )) {
                continue;
              }
              cleaned.add(part);
            }
            group = [];
          }

          for (final part in content) {
            if (part is Map &&
                part['type'] == 'text' &&
                (part['text'] ?? '').toString().startsWith(
                  'Image returned by ',
                )) {
              flush();
            }
            group.add(part);
          }
          flush();
          message['content'] = cleaned;
        }
      }
      messages.removeWhere(
        (m) =>
            m['role'] == 'user' &&
            m['content'] is List &&
            (m['content'] as List).isEmpty,
      );
      projected['messages'] = messages;
    }
    if (canRecall &&
        body['tools'] is List &&
        (body['tools'] as List).any(
          (tool) => tool is Map && _containsRecallTool(tool),
        ) &&
        images.any(
          (image) => !includedImageSources.contains(
            image.materializationKey ?? image.key,
          ),
        )) {
      await _includeInlineImageSources(externalUrls, includedImageSources);
    }
    lastIncludedImageSources = includedImageSources;
    final projectedTools = _projectTools(projected, this);
    return _validateProjectedBody(
      projectedTools,
      preserveSources: preserveSources,
    );
  }

  Map<String, dynamic> _validateProjectedBody(
    Map<String, dynamic> projectedTools, {
    required bool preserveSources,
  }) {
    final request = RequestHistoryContext.stripSources(projectedTools);
    final byteCounter = _JsonByteCounter();
    final encoder = json.encoder
        .fuse(utf8.encoder)
        .startChunkedConversion(byteCounter);
    encoder.add(request);
    encoder.close();
    validateBodyBytes(byteCounter.length);
    // Compaction needs message ownership until it has selected which real
    // user items to retain. Always measure the clean wire representation.
    return preserveSources ? projectedTools : request;
  }

  /// Also checked after OAuth adapters add their final protocol fields.
  void validateBodyBytes(int bytes, {bool minimum = false}) {
    if (bytes <= budget.bodyBytes) return;
    throw ImageContextBudgetException(
      kind: ImageContextBudgetKind.requestBody,
      actual: bytes,
      limit: budget.bodyBytes,
      minimum: minimum,
    );
  }

  List<Map<String, dynamic>> withoutImageInput(
    List<Map<String, dynamic>> messages,
  ) => [
    for (final original in messages)
      (() {
        final message = Map<String, dynamic>.from(original);
        if (message['role'] == 'tool') return message;
        var text =
            _parsedText[original] ?? (message['content'] ?? '').toString();
        final seen = <String>{};
        for (final image in images) {
          final marker = '![](${image.reference})';
          if (text.contains(marker)) {
            text = text.replaceAll(marker, omittedText(image.handle));
            seen.add(image.handle);
          }
        }
        for (final reference in internalImageReferences(message).values) {
          final handle = referenceHandle(reference);
          if (handle != null && seen.add(handle)) {
            text += '\n${omittedText(handle)}';
          }
        }
        for (final ref in parseInternalMediaRefs(
          message[multimodalInternalMediaPathsKey],
        )) {
          final handle = referenceHandle(ref.uri);
          if (handle != null && seen.add(handle)) {
            text += '\n${omittedText(handle)}';
          }
        }
        message['content'] = text;
        return message;
      })(),
  ];

  /// Keep the schema stable across tool rounds. Actual image access is
  /// checked by readImage, including the scope of newly generated outputs.
  static List<Map<String, dynamic>> toolsForRequest(
    List<Map<String, dynamic>> tools, {
    required RequestImageContext? imageContext,
  }) {
    if (imageContext != null &&
        (imageContext.canRecall || imageContext.canViewNewOutput)) {
      return tools;
    }
    return [
      for (final tool in tools)
        if (_withoutRecallTool(tool) case final filtered?) filtered,
    ];
  }

  static bool _isRecallTool(Map tool) =>
      tool['name'] == 'view_image' ||
      (tool['function'] is Map && tool['function']['name'] == 'view_image');

  static bool _containsRecallTool(Map tool) =>
      _isRecallTool(tool) ||
      ['function_declarations', 'functionDeclarations'].any(
        (key) =>
            tool[key] is List &&
            (tool[key] as List).any(
              (declaration) => declaration is Map && _isRecallTool(declaration),
            ),
      );

  static Map<String, dynamic>? _withoutRecallTool(Map<String, dynamic> tool) {
    if (_isRecallTool(tool)) return ViewImageTool.withoutHistory(tool);
    var result = tool;
    for (final key in ['function_declarations', 'functionDeclarations']) {
      final declarations = tool[key];
      if (declarations is! List ||
          !declarations.any((d) => d is Map && _isRecallTool(d))) {
        continue;
      }
      final filtered = [
        for (final declaration in declarations)
          if (declaration is! Map)
            declaration
          else if (ViewImageTool.withoutHistory(
                declaration.cast<String, dynamic>(),
              )
              case final kept?)
            kept,
      ];
      result = {...result}..remove(key);
      if (filtered.isNotEmpty) result[key] = filtered;
    }
    return result.isEmpty ? null : result;
  }

  static Map<String, dynamic> _projectTools(
    Map<String, dynamic> body,
    RequestImageContext? imageContext,
  ) {
    final candidates = body['tools'];
    if (candidates is! List) return body;
    final tools = toolsForRequest(
      candidates.cast<Map<String, dynamic>>(),
      imageContext: imageContext,
    );
    if (tools.length == candidates.length &&
        Iterable<int>.generate(
          tools.length,
        ).every((i) => identical(tools[i], candidates[i]))) {
      return body;
    }
    final result = {...body};
    if (tools.isEmpty) {
      result.remove('tools');
      result.remove('tool_choice');
    } else {
      result['tools'] = tools;
      final choice = result['tool_choice'];
      if (choice is Map &&
          _isRecallTool(choice) &&
          !tools.any(_containsRecallTool)) {
        result.remove('tool_choice');
      }
    }
    final hasFunctions = tools.any(
      (tool) => [
        'function_declarations',
        'functionDeclarations',
      ].any((key) => tool[key] is List && (tool[key] as List).isNotEmpty),
    );
    if (!hasFunctions && result['toolConfig'] is Map) {
      final config = Map<String, dynamic>.from(result['toolConfig'] as Map)
        ..remove('function_calling_config')
        ..remove('functionCallingConfig')
        ..remove('includeServerSideToolInvocations');
      if (config.isEmpty) {
        result.remove('toolConfig');
      } else {
        result['toolConfig'] = config;
      }
    }
    return result;
  }

  static Future<String> encodeBody(
    Map<String, dynamic> body, {
    bool claudeOAuth = false,
  }) async => jsonEncode(await prepareBody(body, claudeOAuth: claudeOAuth));

  static Future<Map<String, dynamic>> prepareBody(
    Map<String, dynamic> body, {
    bool claudeOAuth = false,
  }) async {
    final context = current;
    final history = RequestHistoryContext.current;
    final projected = history == null ? body : await history.prepare(body);
    final declarations = RequestToolDeclarations.current;
    final prepared = declarations?.prepareRound?.call(projected) ?? projected;
    final amendments = declarations?.amendedToolResults;
    final amended = amendments == null || amendments.isEmpty
        ? prepared
        : RequestHistoryContext.projectToolResults(
            prepared,
            amendments,
            pruneRecallTool: false,
          );
    final request = context == null
        ? RequestHistoryContext.stripSources(_projectTools(amended, null))
        : await context.project(amended);
    declarations?.record(request, claudeOAuth: claudeOAuth);
    return AppControlTranscript.request(request);
  }

  Map<String, dynamic> previewMessage(Map<String, dynamic> message) {
    final text = _parsedText[message];
    return text == null ? message : {...message, 'content': text};
  }

  Future<List<ImageContextPreviewItem>> preview() async {
    final omitted = await historyOmissions();
    final result = <ImageContextPreviewItem>[];
    for (final image in images) {
      final bytes = await estimatedBytes(image);
      result.add(
        ImageContextPreviewItem(
          image,
          included:
              canImageInput &&
              activeHandles.contains(image.handle) &&
              bytes != null &&
              !_isUnavailable(image) &&
              !omitted.contains(image.key),
          pinned: settings.pinned.contains(image.key),
          excluded: _isExcluded(image),
          inheritedExclusion: _inheritsExclusion(image, settings.excluded),
          bytes: bytes,
          sizeIsEstimate:
              image.isRemote &&
              (image.source == ContextImageSource.tool || inlineRemoteUsers),
        ),
      );
    }
    return result;
  }

  /// A preview may inspect an existing local image, but must not fetch or save
  /// pixels just because its row became visible. Keep the same MCP file gate
  /// as explicit reattachment.
  Future<String?> localAttachmentPath(String handle) async {
    final image = _byHandle[handle];
    if (image == null || _isUnavailable(image)) return null;
    if (image.uri.startsWith('data:') || image.isRemote) return null;
    final file = await _localAssetFile(image);
    return file != null && await file.exists() ? file.path : null;
  }

  /// Resolve just the tapped image. Unlike reattachment, viewing an inline or
  /// remote image must not create a permanent copy in the images directory.
  Future<String?> previewSource(String handle) async {
    final image = _byHandle[handle];
    if (image == null || _isUnavailable(image)) return null;
    final String? data;
    if (image.uri.startsWith('data:')) {
      data = image.uri;
    } else if (image.isRemote) {
      // The viewer has a bounded, sanitizing SVG provider. The snapshot
      // decoder accepts raster formats only.
      if (image.source != ContextImageSource.tool &&
          isSvgImageSource(image.uri)) {
        return image.uri;
      }
      data = await _snapshotDataUrl(image);
    } else {
      return localAttachmentPath(handle);
    }
    if (data == null || !data.startsWith('data:')) return null;
    // As in the chat timeline, decode large data URIs in bounded blocks.
    if (data.length <= inlineImageBlockSize) return data;
    final cached = await AppDirectories.cacheChatImageUri(data);
    // A percent-encoded SVG is not a base64 stream.
    return cached ?? (data.startsWith('data:image/svg+xml') ? data : null);
  }

  Future<String?> attachmentPath(String handle) async {
    final image = _byHandle[handle];
    if (image == null || _isUnavailable(image)) return null;
    final local = await localAttachmentPath(handle);
    if (local != null) return local;
    final data = image.isRemote
        ? await _snapshotDataUrl(image)
        : await _load(image);
    if (data == null || !data.startsWith('data:')) return null;
    final saved = await McpImageSnapshot.save(
      data.substring(data.indexOf(',') + 1),
    );
    return saved == null ? null : SandboxPathResolver.resolveForIo(saved);
  }
}

/// Count serialized UTF-8 bytes without retaining another full JSON string and
/// byte buffer alongside the image payload. encodeBody performs the final encode.
class _JsonByteCounter implements Sink<List<int>> {
  int length = 0;
  @override
  void add(List<int> data) => length += data.length;
  @override
  void close() {}
}
