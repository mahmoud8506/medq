/// Automatic, silent copies of the bank kept on the device itself, so a wrong
/// delete or a broken file is one tap away from being undone. The web build has
/// no such folder, so it gets an empty list there.
export 'auto_backup_io.dart' if (dart.library.html) 'auto_backup_web.dart';
