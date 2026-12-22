import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'auto_backup.dart';
import 'db/dao.dart';
import 'db/db.dart';
import 'state.dart';
import 'theme.dart';
import 'ui/auth_screens.dart';
import 'ui/shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Db.upgrade();
    // The theme he picked last time, before the first frame is drawn.
    try {
      T.use(paletteById(await Dao.setting('theme')));
    } catch (_) {}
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

class MedQApp extends StatefulWidget {
  const MedQApp({super.key});

  @override
  State<MedQApp> createState() => _MedQAppState();
}

class _MedQAppState extends State<MedQApp> {
  @override
  void initState() {
    super.initState();
    // A theme change repaints the whole app, not only the screen that set it.
    AppState.I.addListener(_onState);
  }

  @override
  void dispose() {
    AppState.I.removeListener(_onState);
    super.dispose();
  }

  void _onState() {
    if (mounted) setState(() {});
  }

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
