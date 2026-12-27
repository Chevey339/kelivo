import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:Kelivo/core/models/media_creation.dart';
import 'package:Kelivo/core/services/api/chat_api_helpers.dart';
import 'package:Kelivo/core/services/media/adapters/google_media_route.dart';
import 'package:Kelivo/core/services/media/media_adapter.dart';
import 'package:Kelivo/core/services/media/media_file_store.dart';
import 'package:Kelivo/core/services/media/media_request.dart';
import 'package:Kelivo/core/utils/multimodal_input_utils.dart';
import 'package:Kelivo/utils/app_directories.dart';
import 'package:Kelivo/utils/kelivo_file_uri.dart';

import '../../../support/storage_images_test_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'ISO image extensions round trip as published generation references',
    () {
      for (final mime in [
        'image/heic',
        'image/heif',
        'image/heic-sequence',
        'image/heif-sequence',
        'image/avif',
      ]) {
        final ext = AppDirectories.extFromMime(mime);
        final uri = 'kelivo-file:///generations/batch/item.$ext';
        expect(mimeFromPath(uri), mime);
        expect(KelivoFileUri.generationImageItemId(uri), 'item');
      }
    },
  );

  Future<void> check(String path, List<int> bytes) async {
    final ref = MediaReference(path);
    final uri = UriData.parse(await mediaReferenceDataUri(ref));
    final google = await googleImageInput(ref);
    expect(uri.mimeType, 'image/heic');
    expect(google.mime, 'image/heic');
    expect(uri.contentAsBytes(), bytes);
    expect(base64Decode(google.base64), bytes);
  }

  test(
    'generated HEIC references retain their MIME even under an old PNG name',
    () async {
      final fixture = await StorageImagesFixture.create();
      addTearDown(fixture.dispose);
      final bytes = await File('test/fixtures/images/pair.heic').readAsBytes();
      final ext = AppDirectories.extFromMime(sniffMimeFromBytes(bytes)!);
      expect(ext, 'heic');
      final root = await AppDirectories.getGenerationsDirectory();
      for (final suffix in [ext, 'png']) {
        final file = File('${root.path}/batch/item.$suffix');
        await file.parent.create(recursive: true);
        await file.writeAsBytes(bytes);
        await check('kelivo-file:///generations/batch/item.$suffix', bytes);
      }
    },
  );

  test(
    'MediaFileStore publishes pair.heic for both reference serializers',
    () async {
      final fixture = await StorageImagesFixture.create();
      addTearDown(fixture.dispose);
      final client = http.Client();
      addTearDown(client.close);
      final bytes = await File('test/fixtures/images/pair.heic').readAsBytes();
      final item = await const MediaFileStore().store(
        batchId: 'batch',
        ordinal: 0,
        mode: MediaMode.image,
        result: MediaResult(mime: 'image/png', bytes: bytes),
        downloadClient: client,
        publish: (_) async {},
      );
      expect(item.mime, 'image/heic');
      expect(item.path, endsWith('.heic'));
      expect(KelivoFileUri.generationImageItemId(item.path), item.id);
      await check(item.path, bytes);
    },
    skip: !Platform.isMacOS,
  );
}
