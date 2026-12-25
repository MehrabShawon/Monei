import 'dart:io';

/// Local auto backup (v1.0.5, Shawon Dec 14): every day at 11:55 PM a JSON backup (same format as manual
/// Create JSON backup) is written to the app external-files folder
/// (Android/data/com.shawon.monei/files/Monei backups/). Every daily
/// file is kept indefinitely (Shawon, Dec 14: no auto deletion; he
/// deletes manually if wanted). No cloud/Drive. Scheduling is native
/// (AlarmManager + BroadcastReceiver, see AutoBackup.kt); this file holds
/// the naming/due logic shared by the Dart catch-up path and
/// unit tests. The native receiver mirrors the same rules.

const autoBackupHour = 23;
const autoBackupMinute = 55;

final _autoBackupNameRe =
    RegExp(r'^(?:monei|xpense)-auto-backup-(\d{4}-\d{2}-\d{2})\.(?:json|isar)$');

String autoBackupFileName(DateTime day) {
  String two(int v) => v.toString().padLeft(2, '0');
  return 'monei-auto-backup-${day.year}-${two(day.month)}-${two(day.day)}.json';
}

bool isAutoBackupFileName(String name) => _autoBackupNameRe.hasMatch(name);

/// Next 11:55 PM strictly after [now].
DateTime nextAutoBackupTime(DateTime now) {
  var t = DateTime(now.year, now.month, now.day, autoBackupHour,
      autoBackupMinute);
  if (!t.isAfter(now)) t = t.add(const Duration(days: 1));
  return t;
}

/// Most recent 11:55 PM at or before [now].
DateTime lastAutoBackupSlot(DateTime now) {
  var t = DateTime(now.year, now.month, now.day, autoBackupHour,
      autoBackupMinute);
  if (t.isAfter(now)) t = t.subtract(const Duration(days: 1));
  return t;
}

/// Catch-up rule: a backup is due when the last successful auto backup
/// predates the most recent 11:55 PM slot (or never happened). This
/// covers the phone being off/asleep or the alarm being deferred.
bool autoBackupDue(DateTime? last, DateTime now) =>
    last == null || last.isBefore(lastAutoBackupSlot(now));

/// Write [jsonText] (manual-backup serializer output) as the auto
/// backup for [day], atomically via a .tmp rename so a crash mid-write
/// never leaves a half-written backup. Nothing is ever deleted.
/// Returns the written file.
Future<File> performAutoBackup({
  required String jsonText,
  required Directory destDir,
  required DateTime day,
}) async {
  await destDir.create(recursive: true);
  final dest = File('${destDir.path}/${autoBackupFileName(day)}');
  final tmp = File('${dest.path}.tmp');
  await tmp.writeAsString(jsonText, flush: true);
  await tmp.rename(dest.path);
  return dest;
}
