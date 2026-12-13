import 'dart:ffi';
import 'dart:io';

import 'package:path/path.dart' as p;

enum UpdateTarget {
  macos,
  windowsSetup,
  windowsPortable,
  linuxAppImage,
  linuxDeb,
  linuxRpm,
  linuxTarGz,
  android,
  appStore,
  releasePage;

  bool get isLinuxManualPackage =>
      this == linuxDeb || this == linuxRpm || this == linuxTarGz;

  bool get external => this == appStore || this == releasePage;
}

class UpdatePlatform {
  const UpdatePlatform(
    this.target, {
    this.arch = '',
    this.noImpeller = false,
    this.appImagePath,
  });

  final UpdateTarget target;
  final String arch;
  final bool noImpeller;
  final String? appImagePath;

  static Future<UpdatePlatform> detect() async {
    const skia = bool.fromEnvironment('KELIVO_NO_IMPELLER');
    if (Platform.isIOS) return const UpdatePlatform(UpdateTarget.appStore);
    if (Platform.isMacOS) {
      return const UpdatePlatform(UpdateTarget.macos, noImpeller: skia);
    }
    if (Platform.isWindows) {
      final dir = p.dirname(Platform.resolvedExecutable);
      final installed = await File(p.join(dir, 'unins000.exe')).exists();
      return UpdatePlatform(
        installed ? UpdateTarget.windowsSetup : UpdateTarget.windowsPortable,
        noImpeller: skia,
      );
    }
    final abi = Abi.current();
    if (Platform.isAndroid) {
      final arch = {
        Abi.androidArm: 'armeabi-v7a',
        Abi.androidArm64: 'arm64-v8a',
        Abi.androidX64: 'x86_64',
      }[abi];
      if (arch != null) return UpdatePlatform(UpdateTarget.android, arch: arch);
    }
    if (Platform.isLinux) {
      return detectLinux(
        Platform.environment,
        Platform.resolvedExecutable,
        abi,
        noImpeller: skia,
      );
    }
    return const UpdatePlatform(UpdateTarget.releasePage);
  }

  static Future<UpdatePlatform> detectLinux(
    Map<String, String> environment,
    String executable,
    Abi abi, {
    required bool noImpeller,
  }) async {
    const external = UpdatePlatform(UpdateTarget.releasePage);
    final arch = {Abi.linuxX64: 'x86_64', Abi.linuxArm64: 'aarch64'}[abi];
    final mount = environment['APPDIR'];
    final image = environment['APPIMAGE'];
    if (arch == null) return external;
    try {
      final runner = await File(executable).resolveSymbolicLinks();
      if (mount != null &&
          image != null &&
          p.isAbsolute(mount) &&
          p.isAbsolute(image)) {
        // Only our own mounted runner can replace the outer AppImage.
        final mountedDir = Directory(mount);
        if (await mountedDir.exists() &&
            runner ==
                p.join(
                  await mountedDir.resolveSymbolicLinks(),
                  'usr',
                  'bin',
                  'kelivo',
                )) {
          final path = await File(image).resolveSymbolicLinks();
          if (await FileSystemEntity.type(path) != FileSystemEntityType.file) {
            return external;
          }
          return UpdatePlatform(
            UpdateTarget.linuxAppImage,
            arch: arch,
            noImpeller: noImpeller,
            appImagePath: path,
          );
        }
      }
      // DEB and RPM share an install path. CI records the package format
      // beside the runner, including in portable tarballs.
      final marker = File(p.join(p.dirname(runner), 'kelivo-package-format'));
      if (!await marker.exists()) return external;
      final format = (await marker.readAsString()).trim();
      final target = switch (format) {
        'deb' => UpdateTarget.linuxDeb,
        'rpm' when abi == Abi.linuxX64 => UpdateTarget.linuxRpm,
        'tar.gz' when abi == Abi.linuxX64 => UpdateTarget.linuxTarGz,
        _ => UpdateTarget.releasePage,
      };
      return UpdatePlatform(
        target,
        arch: abi == Abi.linuxArm64 ? 'arm64' : 'amd64',
        noImpeller: noImpeller,
      );
    } on FileSystemException {
      return external;
    }
  }
}

class UpdateNoteSection {
  const UpdateNoteSection(this.title, this.items);
  final String? title;
  final List<String> items;

  factory UpdateNoteSection.fromJson(Map<String, dynamic> json) =>
      UpdateNoteSection(
        json['title'] as String?,
        (json['items'] as List).cast<String>().toList(growable: false),
      );
  Map<String, Object?> toJson() => {
    if (title != null) 'title': title,
    'items': items,
  };
}

class UpdateManifest {
  const UpdateManifest({
    required this.version,
    required this.build,
    required this.date,
    required this.notes,
  });

  final String version;
  final int build;
  final DateTime date;
  final Map<String, List<UpdateNoteSection>> notes;

  List<UpdateNoteSection> notesFor(String languageCode) =>
      notes[languageCode == 'zh' ? 'zh' : 'en']!;

  static final _versionPattern = RegExp(r'^\d{1,8}(?:\.\d{1,8}){0,2}$');
  static int compareVersions(String first, String second) {
    List<int> parts(String version) {
      if (!_versionPattern.hasMatch(version)) {
        throw FormatException('Invalid release version', version);
      }
      return [...version.split('.').map(int.parse), 0, 0];
    }

    final a = parts(first);
    final b = parts(second);
    for (var i = 0; i < 3; i++) {
      if (a[i] != b[i]) return a[i].compareTo(b[i]);
    }
    return 0;
  }

  factory UpdateManifest.fromJson(Map<String, dynamic> json) {
    final version = json['version'];
    final build = json['build'];
    if (version is! String ||
        !_versionPattern.hasMatch(version) ||
        build is! int ||
        build <= 0) {
      throw const FormatException('Invalid release identity');
    }
    final notes = json['notes'] as Map<String, dynamic>;
    return UpdateManifest(
      version: version,
      build: build,
      date: DateTime.parse(json['date'] as String),
      notes: {
        for (final lang in ['zh', 'en'])
          lang: (notes[lang] as List)
              .map((s) => UpdateNoteSection.fromJson(s as Map<String, dynamic>))
              .toList(growable: false),
      },
    );
  }
  Map<String, Object?> toJson() => {
    'version': version,
    'build': build,
    'date': date.toIso8601String(),
    'notes': {
      for (final entry in notes.entries)
        entry.key: entry.value.map((s) => s.toJson()).toList(),
    },
  };

  String? filename(UpdatePlatform platform) {
    final id = '$version+$build';
    final suffix = platform.noImpeller ? '-NoImpeller' : '';
    return switch (platform.target) {
      UpdateTarget.macos => 'Kelivo_macos_$id$suffix.dmg',
      UpdateTarget.windowsSetup => 'Kelivo_windows_$id${suffix}_setup.exe',
      UpdateTarget.windowsPortable => 'Kelivo_windows_$id$suffix.zip',
      UpdateTarget.linuxAppImage =>
        'Kelivo-$id$suffix-${platform.arch}.AppImage',
      UpdateTarget.linuxDeb => 'Kelivo_linux_$id${suffix}_${platform.arch}.deb',
      UpdateTarget.linuxRpm => 'Kelivo_linux_$id$suffix.rpm',
      UpdateTarget.linuxTarGz => 'Kelivo_linux_$id$suffix.tar.gz',
      UpdateTarget.android => 'Kelivo_android_${id}_${platform.arch}.apk',
      UpdateTarget.appStore || UpdateTarget.releasePage => null,
    };
  }

  static Uri releasePage(String version) =>
      Uri.https('github.com', '/Chevey339/kelivo/releases/tag/v$version');
  static final downloadPage = Uri.https('kelivo.psycheas.top', '/downloads');
  static final appStore = Uri.https('apps.apple.com', '/app/id6752122930');
  List<Uri> packageUrls(UpdatePlatform platform) {
    final name = filename(platform);
    if (name == null) return const [];
    return [
      Uri.https('kelivo.psycheas.top', '/dl/v$version/$name'),
      if (!platform.target.isLinuxManualPackage)
        Uri.https(
          'github.com',
          '/Chevey339/kelivo/releases/download/v$version/$name',
        ),
    ];
  }
}
