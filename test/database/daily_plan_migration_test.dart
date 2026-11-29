import 'dart:io';

import 'package:careerops/core/database/database.dart';
import 'package:careerops/features/tasks/data/task_store.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('upgrade schema 1 file to schema 2 preserves tasks', () async {
    final directory = await Directory.systemTemp.createTemp('careerops-migration-');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/test.sqlite');
    final original = AppDatabase(NativeDatabase(file));
    try {
      await original.saveTask(title: '기존 데이터', category: 'GENERAL', date: '2026-11-29', priority: 1);
      // Reconstruct the previous schema: same managed tables and indexes, no link table.
      await original.customStatement('DROP TABLE daily_plan_links');
      await original.customStatement('PRAGMA user_version = 1');
    } finally {
      await original.close();
    }
    final upgraded = AppDatabase(NativeDatabase(file));
    addTearDown(upgraded.close);
    expect((await upgraded.select(upgraded.tasks).get()).single.title, '기존 데이터');
    expect(await upgraded.customSelect('SELECT * FROM daily_plan_links').get(), isEmpty);
    expect((await upgraded.customSelect('PRAGMA user_version').getSingle()).read<int>('user_version'), 2);
  });
}
