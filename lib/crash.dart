import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'theme.dart';
import 'ui/save_file.dart';

/// What MedQ does when something throws and the app would otherwise close with
/// nothing to show: the stack trace is written to a file in the export folder
/// and kept on the device, and the next launch opens on a readable screen with
/// the text, a copy action and a way to save it again.
///
/// Nothing is sent anywhere: the phone has no Google services, so the file the
/// person can share is the whole reporting route.
class CrashLog {
  static const _name = 'medq-crash';
  static bool _busy = false;

  /// Hooks both the Flutter errors and the ones that escape to the platform.
  static Future<void> install() async {
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      _record(details.exceptionAsString(), details.stack);
      if (previous != null) {
        previous(details);
      } else {
        FlutterError.presentError(details);
      }
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      _record('$error', stack);
      return true;
    };
  }

  static Future<File?> _pendingFile() async {
    if (kIsWeb) return null;
    try {
      final dir = await getApplicationSupportDirectory();
      return File('${dir.path}/$_name.txt');
    } catch (_) {
      return null;
    }
  }

  static void _record(String message, StackTrace? stack) {
    if (_busy) return;
    _busy = true;
    final stamp = DateTime.now();
    final body = 'MedQ crash\n${stamp.toIso8601String()}\n\n$message\n\n${stack ?? StackTrace.empty}';
    // Never let the reporting itself throw: every step is guarded.
    () async {
      try {
        final f = await _pendingFile();
        if (f != null) {
          await f.parent.create(recursive: true);
          await f.writeAsString(body);
        }
      } catch (_) {}
      try {
        await saveBytes(
          'medq-crash-${stamp.year}${stamp.month.toString().padLeft(2, '0')}${stamp.day.toString().padLeft(2, '0')}'
          '-${stamp.hour.toString().padLeft(2, '0')}${stamp.minute.toString().padLeft(2, '0')}.txt',
          Uint8List.fromList(utf8.encode(body)),
        );
      } catch (_) {}
      _busy = false;
    }();
  }

  /// The crash kept from the last run, if there is one. Reading it clears it.
  static Future<String?> take() async {
    try {
      final f = await _pendingFile();
      if (f == null || !await f.exists()) return null;
      final text = await f.readAsString();
      await f.delete();
      return text.trim().isEmpty ? null : text;
    } catch (_) {
      return null;
    }
  }

  static Future<String> save(String text) async {
    try {
      final now = DateTime.now();
      return await saveBytes(
        'medq-crash-${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}'
        '-${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}.txt',
        Uint8List.fromList(utf8.encode(text)),
      );
    } catch (e) {
      return 'Could not save the file: $e';
    }
  }
}

/// The screen the app opens on after a crash, so the person can read what
/// happened, copy it, or save it to send on.
class CrashScreen extends StatelessWidget {
  final String text;
  final VoidCallback onDismiss;
  const CrashScreen({super.key, required this.text, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: T.canvas,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.error_outline, size: 22, color: T.red),
                  const SizedBox(width: 8),
                  Text('MedQ closed unexpectedly',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: T.ink)),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'This is what went wrong last time. Copy it or save it, so it can be looked at.',
                style: TextStyle(fontSize: 12.5, color: T.muted, height: 1.45),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: T.card,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: T.border),
                ),
                child: SelectableText(
                  text,
                  style: const TextStyle(fontSize: 11.5, height: 1.45, fontFamily: 'monospace'),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  FilledButton.icon(
                    onPressed: onDismiss,
                    icon: const Icon(Icons.check, size: 16),
                    label: const Text('Continue'),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final saved = await CrashLog.save(text);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Saved to $saved')));
                    },
                    icon: const Icon(Icons.save_alt, size: 16),
                    label: const Text('Save the file'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
