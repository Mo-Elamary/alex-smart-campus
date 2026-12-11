import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_flutter/hive_flutter.dart';

/// Protects schedule data at rest and migrates the old unencrypted box once.
class ScheduleStorage {
  static const legacyBoxName = 'schedules';
  static const boxName = 'schedules_secure';
  static const _keyName = 'schedule_encryption_key_v1';
  static const _storage = FlutterSecureStorage();

  static Future<void> initialize() async {
    final stored = await _storage.read(key: _keyName);
    if (stored == null && await Hive.boxExists(boxName)) {
      throw StateError('The schedule encryption key is unavailable.');
    }
    final List<int> key;
    if (stored == null) {
      key = Hive.generateSecureKey();
      await _storage.write(key: _keyName, value: base64UrlEncode(key));
    } else {
      key = base64Url.decode(stored);
      if (key.length != 32) {
        throw StateError('The schedule encryption key is invalid.');
      }
    }
    await openAndMigrate(key);
  }

  /// Separated from platform key storage to make migration testable.
  static Future<Box<dynamic>> openAndMigrate(List<int> key) async {
    final encrypted = await Hive.openBox<dynamic>(
      boxName,
      encryptionCipher: HiveAesCipher(key),
    );
    if (await Hive.boxExists(legacyBoxName)) {
      final legacy = await Hive.openBox<dynamic>(legacyBoxName);
      for (final entry in legacy.toMap().entries) {
        if (!encrypted.containsKey(entry.key)) {
          await encrypted.put(entry.key, entry.value);
        }
      }
      await encrypted.flush();
      // Confirm each legacy entry was safely copied before deleting the old box.
      for (final entry in legacy.toMap().entries) {
        if (!encrypted.containsKey(entry.key) ||
            jsonEncode(encrypted.get(entry.key)) != jsonEncode(entry.value)) {
          throw StateError('Schedule migration could not be verified.');
        }
      }
      await legacy.deleteFromDisk();
    }
    return encrypted;
  }
}
