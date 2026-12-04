import 'package:Kelivo/core/services/media/media_model_overrides.dart';
import 'package:Kelivo/core/services/media/media_request.dart';
import 'package:flutter_test/flutter_test.dart';

MediaCapabilities _base({bool requiresFirstFrame = false}) => MediaCapabilities(
  aspectRatios: const ['16:9'],
  frameRoles: const [
    MediaReferenceRole.firstFrame,
    MediaReferenceRole.lastFrame,
  ],
  protocolFrameRoles: const [
    MediaReferenceRole.firstFrame,
    MediaReferenceRole.lastFrame,
  ],
  requiresFirstFrame: requiresFirstFrame,
);

void main() {
  test('first and last frames stay on by default', () {
    final caps = const MediaModelOverrides().apply(_base(), video: true);
    expect(caps.frameRoles, [
      MediaReferenceRole.firstFrame,
      MediaReferenceRole.lastFrame,
    ]);
    expect(caps.usesReferenceImages, isFalse);
  });

  test('reference mode enables reference images without touching frames', () {
    final caps = const MediaModelOverrides(
      referenceMode: true,
    ).apply(_base(), video: true);
    expect(caps.referenceMode, isTrue);
    expect(caps.usesReferenceImages, isTrue);
    expect(caps.maxReferences, 4);
    expect(caps.frameRoles, isNotEmpty);
  });

  test('reference mode can run with frames disabled', () {
    final caps = const MediaModelOverrides(
      referenceMode: true,
      firstFrame: false,
      lastFrame: false,
    ).apply(_base(), video: true);
    expect(caps.referenceMode, isTrue);
    expect(caps.frameRoles, isEmpty);
    expect(caps.usesReferenceImages, isTrue);
  });

  test('reference mode keeps a custom reference limit', () {
    final caps = const MediaModelOverrides(
      referenceMode: true,
      maxReferences: 6,
    ).apply(_base(), video: true);
    expect(caps.maxReferences, 6);
  });

  test('explicit false detaches reference images only', () {
    final caps = const MediaModelOverrides(
      referenceMode: false,
    ).apply(_base(), video: true);
    expect(caps.referenceMode, isFalse);
    expect(caps.maxReferenceImages, 0);
    expect(caps.frameRoles, isNotEmpty);
  });

  test('reference mode is ignored when a frame is mandatory', () {
    final caps = const MediaModelOverrides(
      referenceMode: true,
    ).apply(_base(requiresFirstFrame: true), video: true);
    expect(caps.frameRoles, isNotEmpty);
  });

  test('frame overrides restore frames from a reference-only base', () {
    final referenceBase = const MediaModelOverrides(
      referenceMode: true,
      firstFrame: false,
      lastFrame: false,
    ).apply(_base(), video: true);
    final caps = const MediaModelOverrides(
      referenceMode: false,
      firstFrame: true,
      lastFrame: true,
    ).apply(referenceBase, video: true);
    expect(caps.frameRoles, [
      MediaReferenceRole.firstFrame,
      MediaReferenceRole.lastFrame,
    ]);
    expect(caps.usesReferenceImages, isFalse);
  });
}
