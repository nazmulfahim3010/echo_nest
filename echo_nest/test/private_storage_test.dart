import 'dart:io';

import 'package:echo_nest/core/files/private_storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tempRoot;
  late PrivateStorageService storage;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('echo_nest_storage_test_');
    storage = PrivateStorageService(rootOverride: tempRoot);
  });

  tearDown(() async {
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  test('validates supported extensions and audio magic headers', () async {
    expect(storage.isSupportedExtension('song.mp3'), isTrue);
    expect(storage.isSupportedExtension('track.FLAC'), isTrue);
    expect(storage.isSupportedExtension('notes.txt'), isFalse);

    final validMp3 = File(p.join(tempRoot.path, 'valid.mp3'));
    await validMp3.writeAsBytes([0x49, 0x44, 0x33, 0x03, 0x00, 0x00, 0, 0, 0, 0, 0, 0]);
    expect(await storage.hasValidAudioHeader(validMp3), isTrue);

    final fakeMp3 = File(p.join(tempRoot.path, 'fake.mp3'));
    await fakeMp3.writeAsString('not really an mp3 file at all');
    expect(await storage.hasValidAudioHeader(fakeMp3), isFalse);
  });

  test('copies audio atomically and refuses deleting outside private root', () async {
    final source = File(p.join(tempRoot.path, 'external.wav'));
    await source.writeAsBytes([0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x41, 0x56, 0x45]);

    final copied = await storage.copyAudioToPrivateStorage(
      sourceFile: source,
      targetFileName: 'stored.wav',
    );
    expect(await copied.exists(), isTrue);
    expect(p.isWithin((await storage.audioDir).path, copied.path), isTrue);

    await expectLater(
      storage.deletePrivateFile(source.path),
      throwsArgumentError,
    );
  });
}

