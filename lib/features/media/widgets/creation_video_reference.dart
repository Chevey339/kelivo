import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/services/media/media_file_store.dart';
import '../../../core/services/media/media_request.dart';
import '../../../l10n/app_localizations.dart';
import 'creation_picker.dart';
import 'creation_video_player.dart';

Future<String?> pickCreationVideoLink(
  BuildContext context,
  VideoReferenceLimits limits, {
  int? retryIndex,
  String initial = '',
}) async {
  final l = AppLocalizations.of(context)!;
  final value = await showCreationTextDialog(
    context,
    title: retryIndex != null
        ? l.creationVideoReenter(retryIndex)
        : limits.allowAsset
        ? l.creationVideoLinkOrAsset
        : l.creationVideoLink,
    initialValue: TextEditingValue(text: initial),
    keyboardType: TextInputType.url,
    hint: limits.allowAsset ? 'https://…  /  asset://…' : 'https://…',
    helper:
        '${l.creationVideoLimit(limits.count, limits.seconds)}\n${l.creationVideoLinkHint}',
    isValid: (value) => limits.acceptsLink(value.trim()),
  );
  return value?.trim();
}

void previewCreationVideo(BuildContext context, MediaReference reference) {
  if (reference.isVideoLink) return;
  showCreationDialog<void>(
    context,
    maxWidth: 760,
    child: CreationVideoPlayer.reference(reference.path),
  );
}

/// Never initiate playback or fetch a remote URL to render a thumbnail.
class ReferenceVideoCover extends StatefulWidget {
  const ReferenceVideoCover({
    super.key,
    required this.reference,
    required this.index,
  });
  final MediaReference reference;
  final int index;

  @override
  State<ReferenceVideoCover> createState() => _ReferenceVideoCoverState();
}

class _ReferenceVideoCoverState extends State<ReferenceVideoCover> {
  late final Future<Uint8List?>? _thumbnail = widget.reference.isVideoLink
      ? null
      : MediaFileStore.videoThumbnail(widget.reference.path);

  @override
  Widget build(BuildContext context) {
    final reference = widget.reference;
    final ms = reference.durationMs;
    return ColoredBox(
      color: Colors.black54,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_thumbnail != null)
            FutureBuilder<Uint8List?>(
              future: _thumbnail,
              builder: (_, snapshot) => snapshot.data == null
                  ? const SizedBox.shrink()
                  : Image.memory(
                      snapshot.data!,
                      fit: BoxFit.cover,
                      cacheWidth: 140,
                    ),
            ),
          Center(
            child: Icon(
              reference.isVideoLink ? LucideIcons.link : LucideIcons.play,
              color: Colors.white,
              size: 16,
            ),
          ),
          PositionedDirectional(
            start: 2,
            bottom: 2,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Text(
                  ms == null
                      ? '#${widget.index}'
                      : '#${widget.index}  ${(ms / 1000).ceil()}s',
                  maxLines: 1,
                  style: const TextStyle(color: Colors.white, fontSize: 10),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
