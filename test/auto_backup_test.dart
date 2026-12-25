import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:monei/auto_backup.dart';

void main() {
  test('auto backup naming', () {
    expect(autoBackupFileName(DateTime(2026, 12, 14)),
        'monei-auto-backup-2026-12-14.json');
    expect(autoBackupFileName(DateTime(2027, 1, 5)),
        'monei-auto-backup-2027-01-05.json');
    expect(isAutoBackupFileName('monei-auto-backup-2026-12-14.json'), isTrue);
    expect(isAutoBackupFileName('monei-auto-backup-2026-12-14.isar'), isTrue); // old files still recognised
    expect(isAutoBackupFileName('xpense-backup-14_Dec_2026.json'), isFalse);
    expect(isAutoBackupFileName('monei-auto-backup-2026-12-14.isar.tmp'),
        isFalse);
  });

  test('next/last 11:55 PM slot', () {
    final morning = DateTime(2026, 12, 14, 9, 0);
    expect(nextAutoBackupTime(morning), DateTime(2026, 12, 14, 23, 55));
    expect(lastAutoBackupSlot(morning), DateTime(2026, 12, 13, 23, 55));
    final night = DateTime(2026, 12, 14, 23, 56);
    expect(nextAutoBackupTime(night), DateTime(2026, 12, 15, 23, 55));
    expect(lastAutoBackupSlot(night), DateTime(2026, 12, 14, 23, 55));
    final exact = DateTime(2026, 12, 14, 23, 55);
    expect(nextAutoBackupTime(exact), DateTime(2026, 12, 15, 23, 55));
    expect(lastAutoBackupSlot(exact), exact);
  });

  test('catch-up due rule', () {
    final now = DateTime(2026, 12, 14, 9, 0); // last slot Dec 13 23:55
    expect(autoBackupDue(null, now), isTrue);
    expect(autoBackupDue(DateTime(2026, 12, 13, 23, 55), now), isFalse);
    expect(autoBackupDue(DateTime(2026, 12, 13, 23, 54), now), isTrue);
    expect(autoBackupDue(DateTime(2026, 12, 14, 8, 0), now), isFalse);
  });

  test('perform writes JSON, keeps every daily backup, nothing deleted',
      () async {
    final tmp = await Directory.systemTemp.createTemp('monei-autobk');
    addTearDown(() => tmp.delete(recursive: true));
    final dest = Directory('${tmp.path}/Monei backups');
    await dest.create(recursive: true);
    for (var d = 1; d <= 9; d++) {
      File('${dest.path}/${autoBackupFileName(DateTime(2026, 12, d))}')
          .writeAsStringSync('old$d');
    }
    // An old .isar auto-backup must be left untouched.
    File('${dest.path}/monei-auto-backup-2026-12-24.isar')
        .writeAsStringSync('isar-bytes');
    File('${dest.path}/keep-me.txt').writeAsStringSync('x');

    final written = await performAutoBackup(
        jsonText: '{"format":1}',
        destDir: dest,
        day: DateTime(2026, 12, 25));
    expect(written.path, endsWith('monei-auto-backup-2026-12-25.json'));
    expect(await written.readAsString(), '{"format":1}');
    expect(File('${written.path}.tmp').existsSync(), isFalse);

    final names = dest
        .listSync()
        .map((e) => e.uri.pathSegments.last)
        .toList()
      ..sort();
    expect(names.length, 12); // 9 old + isar + keep-me + new json
    expect(names, contains('monei-auto-backup-2026-12-24.isar'));
    expect(names, contains('monei-auto-backup-2026-12-25.json'));
  });
}
