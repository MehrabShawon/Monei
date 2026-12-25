import 'dart:io';
import 'package:isar_community/isar.dart';
import 'json_backup.dart';
import 'models.dart';
import 'state.dart' show kSchemas;

/// Restore support for .isar backup files (old auto-backups and any
/// manual .isar backup) alongside JSON (v1.0.4).
///
/// The picked file is NEVER opened in place and never touches live
/// data during validation: it is copied to a temp folder, opened
/// under a unique instance name (so no "Instance has already been
/// opened"), read fully, and converted with the exact same JSON
/// serializer as manual backup. The caller then feeds that JSON to
/// JsonBackup.importInto after user confirmation, so .isar restore
/// inherits the strict validation + ID/link preservation of JSON
/// restore. A corrupt or incompatible file throws FormatException
/// before anything is changed.
Future<String> isarBackupToJson(File picked) async {
  if (!await picked.exists() || await picked.length() == 0) {
    throw const FormatException('That .isar file is empty or missing.');
  }
  final tmp = await Directory.systemTemp.createTemp('monei_isar_restore_');
  Isar? db;
  try {
    await picked.copy('${tmp.path}/restore-db.isar');
    db = await Isar.open(kSchemas,
        directory: tmp.path, name: 'restore-db');
    final accounts = await db.accounts.where().findAll();
    final categories = await db.categorys.where().findAll();
    final transactions = await db.transactions.where().findAll();
    final transfers = await db.transfers.where().findAll();
    final budgets = await db.budgets.where().findAll();
    final users = await db.users.where().findAll();
    if (accounts.isEmpty && categories.isEmpty && transactions.isEmpty) {
      throw const FormatException(
          'That .isar file has no Monei data in it.');
    }
    final text = JsonBackup.encodeToString(
      accounts: accounts,
      categories: categories,
      transactions: transactions,
      transfers: transfers,
      budgets: budgets,
      user: users.isEmpty ? null : users.first,
    );
    JsonBackup.decodeAndValidate(text); // strict check before confirm
    return text;
  } on FormatException {
    rethrow;
  } catch (e) {
    throw FormatException(
        'That .isar file is not a valid Monei backup ($e).');
  } finally {
    try {
      await db?.close(deleteFromDisk: true);
    } catch (_) {}
    try {
      await tmp.delete(recursive: true);
    } catch (_) {}
  }
}
