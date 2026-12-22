/// The browser build keeps its data in the browser's own storage, so there is
/// no folder of automatic copies here; the saved backup file covers it.
class BackupCopy {
  final String path;
  final DateTime at;
  final int bytes;

  const BackupCopy({required this.path, required this.at, required this.bytes});

  String get name => path;
  String get sizeLabel => '$bytes B';
}

Future<List<BackupCopy>> listBackups() async => const [];

Future<BackupCopy?> backupNow({int keep = 12}) async => null;

Future<void> backupIfDue({Duration every = const Duration(hours: 12)}) async {}

Future<int> restoreCopy(String path) async => 0;

Future<void> deleteCopy(String path) async {}
