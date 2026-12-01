enum BackupEncryptionAlgorithm {
  aes256Gcm('AES-256-GCM', 3),
  chacha20Poly1305('ChaCha20-Poly1305', 4);

  const BackupEncryptionAlgorithm(this.standardName, this.archiveVersion);

  final String standardName;
  final int archiveVersion;
  static const preferenceKey = 'backup_encryption_algorithm_v1';

  static BackupEncryptionAlgorithm fromPreference(Object? value) =>
      values.firstWhere(
        (algorithm) => algorithm.standardName == value,
        orElse: () => aes256Gcm,
      );

  static BackupEncryptionAlgorithm fromArchiveVersion(int version) {
    if (version == 2) return aes256Gcm; // PBKDF2 instead of Argon2id.
    return values.firstWhere(
      (algorithm) => algorithm.archiveVersion == version,
      orElse: () => throw const FormatException('backup_encryption_version'),
    );
  }
}
