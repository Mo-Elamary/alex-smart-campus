import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:smart_campus/screens/home_screen.dart';
import 'package:smart_campus/storage/schedule_storage.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('schedule_users_');
    Hive.init(dir.path);
    final box = await Hive.openBox(ScheduleStorage.boxName);
    await box.putAll({
      'one': {
        'uid': 'user-1',
        'course': 'Math',
        'day': 'Sunday',
        'time': '10:00',
        'room': 'A',
      },
      'two': {
        'uid': 'user-2',
        'course': 'Physics',
        'day': 'Monday',
        'time': '12:00',
        'room': 'B',
      },
    });
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  testWidgets('each account only sees its own classes', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SchedulePage(uid: 'user-1')),
      ),
    );
    expect(find.text('Math'), findsOneWidget);
    expect(find.text('Physics'), findsNothing);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SchedulePage(uid: 'user-2')),
      ),
    );
    expect(find.text('Math'), findsNothing);
    expect(find.text('Physics'), findsOneWidget);
  });
}
