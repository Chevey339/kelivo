import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

import '../../../utils/windows_file_path.dart';

/// A metadata change stamp for comparing two observations of the same path.
/// dart:io returns creation time for FileStat.changed on Windows.
int? storageFileChangeStamp(File file, FileStat stat) {
  if (stat.type != FileSystemEntityType.file) return null;
  if (!Platform.isWindows) return stat.changed.microsecondsSinceEpoch;
  return using((arena) {
    final path = extendedWindowsFilePath(
      file.absolute.path,
    ).toNativeUtf16(allocator: arena);
    const readAttributes = 0x80, shareReadWriteDelete = 7, openExisting = 3;
    final handle = _createFile(
      path,
      readAttributes,
      shareReadWriteDelete,
      nullptr,
      openExisting,
      0,
      0,
    );
    if (handle == -1) return null;
    try {
      final info = arena<_FileBasicInfo>();
      const fileBasicInfo = 0;
      final ok = _getFileInfo(
        handle,
        fileBasicInfo,
        info,
        sizeOf<_FileBasicInfo>(),
      );
      return ok != 0 && info.ref.changeTime != 0 ? info.ref.changeTime : null;
    } finally {
      _closeHandle(handle);
    }
  });
}

final class _FileBasicInfo extends Struct {
  @Int64()
  external int creationTime;
  @Int64()
  external int accessTime;
  @Int64()
  external int writeTime;
  @Int64()
  external int changeTime;
  @Uint32()
  external int attributes;
}

final _kernel32 = DynamicLibrary.open('kernel32.dll');
final _createFile = _kernel32
    .lookupFunction<
      IntPtr Function(
        Pointer<Utf16>,
        Uint32,
        Uint32,
        Pointer<Void>,
        Uint32,
        Uint32,
        IntPtr,
      ),
      int Function(Pointer<Utf16>, int, int, Pointer<Void>, int, int, int)
    >('CreateFileW');
final _getFileInfo = _kernel32
    .lookupFunction<
      Int32 Function(IntPtr, Int32, Pointer<_FileBasicInfo>, Uint32),
      int Function(int, int, Pointer<_FileBasicInfo>, int)
    >('GetFileInformationByHandleEx');
final _closeHandle = _kernel32
    .lookupFunction<Int32 Function(IntPtr), int Function(int)>('CloseHandle');
