import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'auto_backup.dart';
import 'crash.dart';
import 'db/dao.dart';
import 'db/db.dart';
import 'state.dart';
import 'theme.dart';
import 'ui/auth_screens.dart';
import 'ui/shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Every uncaught error is written to a file the person can share, and the
  // next launch says what happened instead of closing silently.
  await CrashLog.install();
  // If a page ever throws while it builds, show what went wrong instead of
  // Flutter's plain grey box, so the message can be read and reported.
  ErrorWidget.builder = (details) {
    // A page that could not be drawn is a crash too: it is written to the
    // report so it can be read later, not only seen on the screen.
    CrashLog.recordDetails(details);
    return Material(
        color: const Color(0xFFF7F2EA),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Text(
              'This page could not be drawn.\n\n${details.exception}',
              style: const TextStyle(fontSize: 12.5, color: Color(0xFF8C2F2F), height: 1.5),
            ),
          ),
        ),
      );
  };
  try {
    await Db.upgrade();
    await AppState.I.loadTerms();
  } catch (_) {}
  String? crash;
  try {
    crash = await CrashLog.take();
  } catch (_) {}
  runApp(MedQApp(lastCrash: crash));
  // A copy of the database at most once a day, after the first frame: opening
  // the app is never held up by a full export of every table and image.
  if (!kIsWeb) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      startAutoBackup();
    });
  }
}

class MedQApp extends StatefulWidget {
  final String? lastCrash;
  const MedQApp({super.key, this.lastCrash});

  @override
  State<MedQApp> createState() => _MedQAppState();
}

class _MedQAppState extends State<MedQApp> {
  late String? crash = widget.lastCrash;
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
      home: crash == null
          ? const AuthGate(child: AppShell())
          : CrashScreen(
              text: crash!,
              onDismiss: () => setState(() => crash = null),
            ),
    );
  }
}
