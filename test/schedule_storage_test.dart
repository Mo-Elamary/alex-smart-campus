import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:smart_campus/storage/schedule_storage.dart';

void main() {
  late Directory directory;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('secure_schedule_test_');
    Hive.init(directory.path);
  });
  tearDown(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test(
    'migrates schedules for multiple accounts into an encrypted box',
    () async {
      const recordA = {
        'uid': 'user-a',
        'course': 'PRIVATE-COURSE-ALPHA',
        'day': 'Sunday',
        'time': '10:00',
        'room': 'A1',
      };
      const recordB = {
        'uid': 'user-b',
        'course': 'PRIVATE-COURSE-BETA',
        'day': 'Monday',
        'time': '11:00',
        'room': 'B1',
      };
      final legacy = await Hive.openBox(ScheduleStorage.legacyBoxName);
      await legacy.putAll({'a': recordA, 'b': recordB});
      await legacy.close();
      final key = Hive.generateSecureKey();
      final box = await ScheduleStorage.openAndMigrate(key);
      expect(box.get('a'), recordA);
      expect(box.get('b'), recordB);
      expect(await Hive.boxExists(ScheduleStorage.legacyBoxName), isFalse);
      await box.close();
      final data = await File(
        '${directory.path}/${ScheduleStorage.boxName}.hive',
      ).readAsBytes();
      expect(
        String.fromCharCodes(data).contains('PRIVATE-COURSE-ALPHA'),
        isFalse,
      );
      final reopened = await Hive.openBox(
        ScheduleStorage.boxName,
        encryptionCipher: HiveAesCipher(key),
      );
      expect(reopened.get('b'), recordB);
    },
  );

  test(
    'resumes an interrupted migration without losing existing entries',
    () async {
      final legacy = await Hive.openBox(ScheduleStorage.legacyBoxName);
      await legacy.putAll({
        'a': {'uid': 'a', 'course': 'Course A'},
        'b': {'uid': 'b', 'course': 'Course B'},
      });
      await legacy.close();
      final key = Uint8List.fromList(List.generate(32, (i) => i + 1));
      final partial = await Hive.openBox(
        ScheduleStorage.boxName,
        encryptionCipher: HiveAesCipher(key),
      );
      await partial.put('a', {'uid': 'a', 'course': 'Course A'});
      await partial.close();
      final encrypted = await ScheduleStorage.openAndMigrate(key);
      expect(encrypted.length, 2);
      expect((encrypted.get('b') as Map)['course'], 'Course B');
      expect(await Hive.boxExists(ScheduleStorage.legacyBoxName), isFalse);
    },
  );

  test('keeps the legacy data when an existing entry conflicts', () async {
    final legacy = await Hive.openBox(ScheduleStorage.legacyBoxName);
    await legacy.put('a', {'course': 'Original'});
    await legacy.close();
    final key = Hive.generateSecureKey();
    final partial = await Hive.openBox(
      ScheduleStorage.boxName,
      encryptionCipher: HiveAesCipher(key),
    );
    await partial.put('a', {'course': 'Different'});
    await partial.close();
    await expectLater(ScheduleStorage.openAndMigrate(key), throwsStateError);
    expect(await Hive.boxExists(ScheduleStorage.legacyBoxName), isTrue);
    expect(
      (Hive.box(ScheduleStorage.legacyBoxName).get('a') as Map)['course'],
      'Original',
    );
  });
}
