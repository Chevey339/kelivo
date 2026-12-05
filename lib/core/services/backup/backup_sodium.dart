import 'dart:ffi';

import 'package:sodium/sodium.ffi.dart' show LibSodiumFFI;

// The Android arm64 binary is compiled with -march=armv8-a+crypto. Its
// own CPU probe assumes those optional instructions can already run.
@Native<UnsignedLong Function(UnsignedLong)>(symbol: 'getauxval', isLeaf: true)
external int _getauxval(int type);

bool supportsBackupArm64Crypto(int hwcap) {
  // Linux AArch64 HWCAP_AES, HWCAP_PMULL, HWCAP_SHA1 and HWCAP_SHA2.
  const crypto = (1 << 3) | (1 << 4) | (1 << 5) | (1 << 6);
  return hwcap & crypto == crypto;
}

final LibSodiumFFI? backupSodium = () {
  const atHwcap = 16;
  if (Abi.current() == Abi.androidArm64 &&
      !supportsBackupArm64Crypto(_getauxval(atHwcap))) {
    return null;
  }
  const sodium = LibSodiumFFI();
  if (sodium.sodium_init() < 0) throw StateError('sodium_init');
  return sodium;
}();
