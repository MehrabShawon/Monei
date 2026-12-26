import 'dart:ffi';
import 'dart:io';
import 'package:isar_community/isar.dart';

/// Portable Isar core init for tests: downloads the correct binary
/// into test_libs/ on first run (run `flutter test -j 1` so parallel
/// test files don't race the download).
Future<void> initIsarForTests() async {
  // TestWidgetsFlutterBinding mocks HttpClient (400s); allow the
  // one-time Isar core download to use the real network.
  HttpOverrides.global = null;
  await Directory('test_libs').create(recursive: true);
  await Isar.initializeIsarCore(
    download: true,
    libraries: {Abi.linuxX64: 'test_libs/libisar.so'},
  );
}

/// Real-data backup fixture: personal file, not in the repo.
/// Point MONEI_TEST_BACKUP at it locally; CI skips those tests.
File get realBackupFile => File(
    Platform.environment['MONEI_TEST_BACKUP'] ??
        'test/fixtures/xpense-merged.isar');

bool get hasRealBackup => realBackupFile.existsSync();
const realBackupSkipReason =
    'real backup fixture not present (set MONEI_TEST_BACKUP)';
