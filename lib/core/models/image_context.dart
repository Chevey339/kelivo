import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';

import 'request_budget.dart';

enum ContextImageSource { user, tool, assistant }

/// An occurrence, not a file: the same asset can be attached more than once.
class ContextImageIdentity {
  const ContextImageIdentity(this.messageId, this.slot, [this.imageIndex = 0]);

  final String messageId;
  final String slot;
  final int imageIndex;

  String get key => '$messageId|$slot|$imageIndex';
  String get handle {
    // The tool result and the generated attachment can be copied into a fork.
    final identity = slot.startsWith('creation:') ? slot : key;
    return 'img_${sha256.convert(utf8.encode(identity)).toString().substring(0, 20)}';
  }

  static ContextImageIdentity markdown(
    String messageId,
    String normalizedUri,
  ) => ContextImageIdentity(
    messageId,
    'markdown:${base64Url.encode(utf8.encode(normalizedUri))}',
  );

  static String? remapKey(String key, Map<String, String> messages) {
    final separator = key.indexOf('|');
    if (separator < 1) return null;
    final replacement = messages[key.substring(0, separator)];
    return replacement == null
        ? null
        : '$replacement${key.substring(separator)}';
  }
}

class ImageContextSettings {
  const ImageContextSettings({
    this.automatic = false,
    this.historyImageLimit = defaultHistoryImageLimit,
    this.allowRecall = false,
    this.pinned = const {},
    this.excluded = const {},
  }) : assert(historyImageLimit >= 0);

  static const entityKind = 'conversationImageContext';
  static const defaultHistoryImageLimit = 20;
  final bool automatic;

  /// Zero uses only the model's sending budget.
  final int historyImageLimit;
  final bool allowRecall;
  final Set<String> pinned;
  final Set<String> excluded;

  factory ImageContextSettings.fromJson(Map<String, dynamic> json) =>
      ImageContextSettings(
        automatic: json['automatic'] == true,
        historyImageLimit: switch (json['historyImageLimit']) {
          final int count when count >= 0 => count,
          _ => defaultHistoryImageLimit,
        },
        allowRecall: json['allowRecall'] == true,
        pinned: Set.unmodifiable(
          (json['pinned'] as List? ?? const []).whereType<String>(),
        ),
        excluded: Set.unmodifiable(
          (json['excluded'] as List? ?? const []).whereType<String>(),
        ),
      );

  Map<String, dynamic> toJson() => {
    'automatic': automatic,
    if (historyImageLimit != defaultHistoryImageLimit)
      'historyImageLimit': historyImageLimit,
    'allowRecall': allowRecall,
    'pinned': pinned.toList()..sort(),
    if (excluded.isNotEmpty) 'excluded': excluded.toList()..sort(),
  };

  ImageContextSettings remap(
    Map<String, String> messages, {
    Set<String> retainedOrigins = const {},
  }) {
    Set<String> remapKeys(Set<String> keys) => {
      for (final key in keys)
        if (ContextImageIdentity.remapKey(key, messages) case final mapped?)
          mapped,
    };
    return copyWith(
      pinned: remapKeys(pinned),
      excluded: {
        ...remapKeys(excluded),
        ...excluded.intersection(retainedOrigins),
      },
    );
  }

  ImageContextSettings copyWith({
    bool? automatic,
    int? historyImageLimit,
    bool? allowRecall,
    Set<String>? pinned,
    Set<String>? excluded,
  }) => ImageContextSettings(
    automatic: automatic ?? this.automatic,
    historyImageLimit: historyImageLimit ?? this.historyImageLimit,
    allowRecall: allowRecall ?? this.allowRecall,
    pinned: pinned ?? this.pinned,
    excluded: excluded ?? this.excluded,
  );

  ImageContextSettings pin(String key, bool value) =>
      copyWith(pinned: value ? {...pinned, key} : pinned.difference({key}));

  ImageContextSettings exclude(Set<String> keys, bool value) => copyWith(
    excluded: value ? excluded.union(keys) : excluded.difference(keys),
  );
}

class ImageContextCandidate {
  const ImageContextCandidate({
    required this.key,
    required this.source,
    required this.encodedBytes,
    this.protected = false,
    this.count = 1,
    this.userMessageId,
    this.userTurnId,
  });

  final String key;
  final ContextImageSource source;
  final int encodedBytes;
  final bool protected;
  final int count;
  final String? userMessageId;
  final String? userTurnId;
}

enum ImageContextBudgetKind {
  singleImage,
  totalImages,
  imageCount,
  requestBody,
}

class ImageContextBudgetException implements Exception {
  const ImageContextBudgetException({
    required this.kind,
    required this.actual,
    required this.limit,
    this.imageIndex,
    this.imageKey,
    this.pinned = false,
    this.minimum = false,
  });

  final ImageContextBudgetKind kind;
  final int actual;
  final int limit;
  final int? imageIndex;
  final String? imageKey;
  final bool pinned;
  // A guard may stop loading as soon as the measured prefix exceeds a limit.
  final bool minimum;

  @override
  String toString() =>
      'Kelivo local preflight: ${kind.name}'
      '${imageIndex == null ? '' : ' (image $imageIndex${pinned ? ', pinned' : ''})'}'
      ' exceeds the configured limit: ${minimum ? 'at least ' : ''}$actual > $limit '
      '${kind == ImageContextBudgetKind.imageCount ? 'images' : 'bytes'}. '
      '${kind == ImageContextBudgetKind.requestBody ? 'Shorten the context or adjust the request body budget.' : 'Review Image context, reduce images or unpin old images, or adjust the image budget.'}';
}

/// Deterministic replay. Always give [historyOmissions] the original branch's
/// ordered image occurrences, before applying a message-count window.
abstract final class ImageContextPlanner {
  static int base64Bytes(int rawBytes) => ((rawBytes + 2) ~/ 3) * 4;

  /// Replay every append, rather than choosing a fresh suffix at the end.
  /// Count pruning can free bytes, but cannot bring back a prior byte eviction.
  static Set<String> historyOmissions(
    List<ImageContextCandidate> history, {
    required int? maxBytes,
    required int maxSingleBytes,
    int maxImages = RequestBudget.defaultImageCount,
    int historyImageLimit = ImageContextSettings.defaultHistoryImageLimit,
    String? latestUserId,
  }) {
    final retained = <ImageContextCandidate>[];
    final omitted = <String>{};
    final countLimit = historyImageLimit == 0
        ? maxImages
        : math.min(maxImages, historyImageLimit);
    String? currentUser;
    bool protected(ImageContextCandidate item) =>
        item.protected ||
        (item.userMessageId != null && item.userMessageId == currentUser);
    void trim({ImageContextCandidate? newest}) {
      for (final old in List<ImageContextCandidate>.of(retained)) {
        if (old.encodedBytes > maxSingleBytes && !protected(old)) {
          omitted.add(old.key);
          retained.remove(old);
        }
      }
      var bytes = retained.fold<int>(0, (sum, item) => sum + item.encodedBytes);
      bool exceeds(int targetCount) =>
          (maxBytes != null && bytes > maxBytes) ||
          retained.length > targetCount;
      // Make room for a few future appends on count overflow. Byte pressure
      // alone retires only as many images as needed.
      final batchSize = (countLimit ~/ 4).clamp(1, 5);
      final targetCount = retained.length > countLimit
          ? countLimit + 1 - batchSize
          : countLimit;
      for (final user in [false, true]) {
        for (final old in List<ImageContextCandidate>.of(retained)) {
          if (!exceeds(targetCount)) break;
          if (protected(old) ||
              identical(old, newest) ||
              (old.source == ContextImageSource.user) != user) {
            continue;
          }
          omitted.add(old.key);
          retained.remove(old);
          bytes -= old.encodedBytes;
        }
      }
      if (newest != null &&
          exceeds(countLimit) &&
          !protected(newest) &&
          newest.source == ContextImageSource.user) {
        omitted.add(newest.key);
        retained.remove(newest);
      }
    }

    for (final image in history) {
      if (currentUser != image.userTurnId) {
        currentUser = image.userTurnId;
        // Release the previous user's protection without rebuilding retained
        // images. Later batch eviction must not resurrect a prior omission.
        trim();
      }
      retained.add(image);
      trim(newest: image);
    }
    if (latestUserId != currentUser) {
      currentUser = latestUserId;
      trim();
    }
    return omitted;
  }

  static void validateBudget(
    List<ImageContextCandidate> images, {
    required int? maxBytes,
    int maxImages = RequestBudget.defaultImageCount,
    bool minimum = false,
  }) {
    if (maxBytes != null) {
      final bytes = images.fold<int>(
        0,
        (sum, image) => sum + image.encodedBytes,
      );
      if (bytes > maxBytes) {
        throw ImageContextBudgetException(
          kind: ImageContextBudgetKind.totalImages,
          actual: bytes,
          limit: maxBytes,
          minimum: minimum,
        );
      }
    }
    final count = images.fold<int>(0, (sum, image) => sum + image.count);
    if (count > maxImages) {
      throw ImageContextBudgetException(
        kind: ImageContextBudgetKind.imageCount,
        actual: count,
        limit: maxImages,
        minimum: minimum,
      );
    }
  }
}
