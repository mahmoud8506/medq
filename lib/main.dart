import 'package:flutter/material.dart';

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
