import 'package:flutter/widgets.dart';

import '../../../core/services/media/media_request.dart';
import '../../../l10n/app_localizations.dart';
import '../providers/media_creation_controller.dart';
import '../../../shared/widgets/snackbar.dart';

CreationReferenceResult addCreationReferences(
  BuildContext context,
  MediaCreationController media,
  String? topicId,
  List<String> paths, {
  MediaReferenceRole? frameRole,
}) {
  final result = media.addReferencePaths(topicId, paths, frameRole: frameRole);
  final l10n = AppLocalizations.of(context)!;
  final model = media.model;
  final message = switch (result) {
    CreationReferenceResult.added => l10n.creationReferenceAdded,
    CreationReferenceResult.alreadyAdded => l10n.creationReferenceAlreadyAdded,
    CreationReferenceResult.limitReached => l10n.creationReferenceLimitReached(
      media.referenceLimitFor(topicId),
    ),
    CreationReferenceResult.unsupported =>
      model == null
          ? l10n.creationNoModelPlaceholder
          : l10n.creationReferenceUnsupported(model.spec.displayName),
    CreationReferenceResult.empty => null,
  };
  if (message != null) {
    showAppSnackBar(
      context,
      message: message,
      type: switch (result) {
        CreationReferenceResult.added => NotificationType.success,
        CreationReferenceResult.alreadyAdded => NotificationType.info,
        _ => NotificationType.warning,
      },
    );
  }
  return result;
}

String videoReferenceErrorMessage(
  AppLocalizations l,
  VideoReferenceError error,
  VideoReferenceLimits? limits,
) => switch (error) {
  VideoReferenceError.countOrDuration => l.creationVideoLimit(
    limits!.count,
    limits.seconds,
  ),
  VideoReferenceError.file => l.creationVideoLocalLimit(
    limits!.minSeconds,
    limits.seconds,
    limits.localMaxMb!,
  ),
  VideoReferenceError.combinedDuration => l.creationVideoDurationLimit(
    limits!.combinedSeconds!,
  ),
  VideoReferenceError.differentProvider => l.creationVideoDifferentProvider,
  VideoReferenceError.unsupported =>
    limits != null && limits.localMaxMb == null
        ? l.creationVideoLinkRequired
        : l.creationVideoUnsupported,
};

Future<bool> addCreationVideos(
  BuildContext context,
  MediaCreationController media,
  String? topicId,
  List<String> paths,
) async {
  final limits = media.model?.capabilities.videoReferences;
  final error = await media.addReferenceVideos(topicId, paths);
  if (!context.mounted) return false;
  final l = AppLocalizations.of(context)!;
  showAppSnackBar(
    context,
    type: error == null ? NotificationType.success : NotificationType.warning,
    message: error == null
        ? l.creationReferenceAdded
        : videoReferenceErrorMessage(l, error, limits),
  );
  return error == null;
}
