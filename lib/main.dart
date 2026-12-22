import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'auto_backup.dart';
import 'db/db.dart';
import 'state.dart';
import 'theme.dart';
import 'ui/auth_screens.dart';
import 'ui/shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Db.upgrade();
    await AppState.I.loadTerms();
    // A copy of the bank on every open (at most twice a day), kept quietly on
    // the device, so a lost file is never a lost bank.
    if (!kIsWeb) {
      try {
        await backupIfDue();
      } catch (_) {}
    }
  } catch (_) {}
  runApp(const MedQApp());
}

class MedQApp extends StatelessWidget {
  const MedQApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MedQ',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: const AuthGate(child: AppShell()),
    );
  }
}
