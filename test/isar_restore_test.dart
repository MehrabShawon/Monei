import 'dart:ffi';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:monei/auto_backup.dart';
import 'package:monei/isar_restore.dart';
import 'package:monei/json_backup.dart';
import 'package:monei/models.dart';
import 'package:monei/state.dart';

Future<Map<String, Object>> snapshot(Isar isar) async {
  final accounts = await isar.accounts.where().findAll();
  final categories = await isar.categorys.where().findAll();
  final txs = await isar.transactions.where().findAll();
  final transfers = await isar.transfers.where().findAll();
  final budgets = await isar.budgets.where().findAll();
  double sum(String type) =>
      txs.where((t) => t.type == type).fold(0.0, (s, t) => s + t.amount);
  int linkedAccount = 0, linkedCategory = 0;
  for (final a in accounts) {
    await a.transactions.load();
    linkedAccount += a.transactions.length;
  }
  for (final c in categories) {
    await c.transactions.load();
    linkedCategory += c.transactions.length;
  }
  return {
    'accounts': accounts.length,
    'incomeCategories': categories.where((c) => c.type == 'income').length,
    'expenseCategories': categories.where((c) => c.type == 'expense').length,
    'incomeTx': txs.where((t) => t.type == 'income').length,
    'expenseTx': txs.where((t) => t.type == 'expense').length,
    'transfers': transfers.length,
    'budgets': budgets.length,
    'incomeTotal': sum('income'),
    'expenseTotal': sum('expense'),
    'linkedAccount': linkedAccount,
    'linkedCategory': linkedCategory,
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  setUpAll(() async {
    await Isar.initializeIsarCore(libraries: {
      Abi.linuxX64: '/home/hatch/workspace/xpense-clone/test_libs/libisar.so'
    });
    tmp = await Directory.systemTemp.createTemp('monei_isar_restore_');
  });

  test('.isar restore + JSON auto-backup round-trip on real backup copy',
      () async {
    final src =
        File('/home/hatch/workspace/your_files/xpense-merged-08_Nov_2026.isar');
    expect(await src.exists(), isTrue);

    // Ground truth from a copy opened directly.
    final dir0 = Directory('${tmp.path}/truth')..createSync(recursive: true);
    await src.copy('${dir0.path}/xpense-db.isar');
    final truth = await Isar.open(kSchemas,
        directory: dir0.path, name: 'xpense-db');
    final before = await snapshot(truth);
    await truth.close();

    // 1) .isar picked file -> validated JSON -> import into fresh DB.
    final picked = File('${tmp.path}/monei-auto-backup-2026-12-24.isar');
    await src.copy(picked.path);
    final jsonFromIsar = await isarBackupToJson(picked);
    final dir1 = Directory('${tmp.path}/fresh1')..createSync(recursive: true);
    final fresh1 =
        await Isar.open(kSchemas, directory: dir1.path, name: 'fresh1');
    JsonBackup.importInto(fresh1, jsonFromIsar);
    // Double-restore safe.
    JsonBackup.importInto(fresh1, jsonFromIsar);
    final afterIsar = await snapshot(fresh1);
    // ignore: avoid_print
    print('ISAR RESTORE before=$before after=$afterIsar');
    expect(afterIsar, before);
    await fresh1.close();

    // 2) JSON auto-backup file written by performAutoBackup restores
    //    identically via the normal JSON path.
    final destDir = Directory('${tmp.path}/Monei backups');
    final autoFile = await performAutoBackup(
        jsonText: jsonFromIsar,
        destDir: destDir,
        day: DateTime(2026, 12, 25));
    expect(autoFile.path, endsWith('monei-auto-backup-2026-12-25.json'));
    final dir2 = Directory('${tmp.path}/fresh2')..createSync(recursive: true);
    final fresh2 =
        await Isar.open(kSchemas, directory: dir2.path, name: 'fresh2');
    JsonBackup.importInto(fresh2, await autoFile.readAsString());
    expect(await snapshot(fresh2), before);
    await fresh2.close();

    // 3) Corrupt .isar rejected, and picked original untouched.
    final corrupt = File('${tmp.path}/corrupt.isar')
      ..writeAsStringSync('not an isar database at all, just text........');
    await expectLater(
        isarBackupToJson(corrupt), throwsA(isA<FormatException>()));
    expect(await picked.length(), await src.length());
  });
}
