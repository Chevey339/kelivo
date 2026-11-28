abstract final class TextAttachmentLimit {
  static const bytesPerMiB = 1024 * 1024;
  static const defaultMiB = 32;
  static const defaultBytes = defaultMiB * bytesPerMiB;

  // Keep the byte count representable in settings backups and requests.
  static bool isValidMiB(int value) =>
      value > 0 && value <= 9007199254740991 ~/ bytesPerMiB;
}
