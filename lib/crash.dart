import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'db/db.dart';
import 'state.dart';
import 'theme.dart';
import 'ui/save_file.dart';
import 'version.dart';

/// What MedQ does when something throws and the app would otherwise close with
/// nothing to show: the whole report is written to a file in the export folder
/// and kept on the device, and the next launch opens on a readable screen with
/// the text, a copy action and a way to send it on.
///
/// Nothing is sent anywhere: the phone has no Google services, so the file the
/// person can share - or the share sheet itself - is the whole reporting route.
class CrashLog {
  static const _name = 'medq-crash';

  /// The last report, kept after it has been shown once, so it can still be
  /// sent from Settings a week later.
  static const _lastName = 'medq-crash-last';
  static bool _busy = false;

  /// Hooks both the Flutter errors and the ones that escape to the platform.
  static Future<void> install() async {
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      recordDetails(details);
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

  static Future<File?> _lastFile() async {
    if (kIsWeb) return null;
    try {
      final dir = await getApplicationSupportDirectory();
      return File('${dir.path}/$_lastName.txt');
    } catch (_) {
      return null;
    }
  }

  /// The build and the device, so a report read later still says where it came
  /// from: the version is the one number every fix is checked against.
  static String _device() {
    final sql = Db.sqliteVersion.trim();
    final sqlPart = sql.isEmpty ? '' : ' · sqlite $sql';
    if (kIsWeb) return 'web$sqlPart';
    try {
      return '${Platform.operatingSystem} ${Platform.operatingSystemVersion}$sqlPart';
    } catch (_) {
      return 'unknown device$sqlPart';
    }
  }

  /// Where in the app it broke: a stack says where in the code, this says which
  /// page, and which editor or paper was open over it.
  static String _where() {
    try {
      final s = AppState.I;
      final bits = <String>['page ${s.nav} (${AppState.pageTitle(s.nav)})'];
      void add(String name, Object? id) {
        if (id is int && id != 0) bits.add('$name $id');
      }

      add('question editor', s.questionEditorId);
      add('module editor', s.moduleEditorId);
      add('paper', s.paperExamId);
      add('exam editor', s.examEditorId);
      add('chapter', s.topicPageId);
      add('topic', s.topicHubId);
      add('week', s.weekPageNo);
      add('topic questions', s.topicQuestionsId);
      add('module topics', s.moduleTopicsId);
      add('book', s.bookModuleId);
      add('book search', s.searchModuleId);
      return bits.join(' · ');
    } catch (_) {
      return 'page unknown';
    }
  }

  /// A Flutter error, with the widget chain that produced it. That chain is
  /// what makes a build error readable: the exception alone rarely says which
  /// page drew it.
  static void recordDetails(FlutterErrorDetails details) {
    _record(
      details.exceptionAsString(),
      details.stack,
      context: details.context?.toString(),
      library: details.library,
      information: _information(details),
    );
  }

  static String? _information(FlutterErrorDetails details) {
    try {
      final collect = details.informationCollector;
      if (collect == null) return null;
      final lines = <String>[];
      for (final d in collect()) {
        final line = d.toString().trim();
        if (line.isNotEmpty) lines.add(line);
      }
      return lines.isEmpty ? null : lines.join('\n');
    } catch (_) {
      return null;
    }
  }

  static String _fileName(DateTime stamp) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '$_name-${stamp.year}${two(stamp.month)}${two(stamp.day)}'
        '-${two(stamp.hour)}${two(stamp.minute)}.txt';
  }

  static void _record(String message,
      StackTrace? stack, {
      String? context,
      String? library,
      String? information,
    }) {
    if (_busy) return;
    _busy = true;
    final stamp = DateTime.now();
    final lines = <String>[
      'MedQ crash',
      stamp.toIso8601String(),
      'MedQ $appVersion',
      _device(),
      _where(),
      '',
      message,
    ];
    if (context != null && context.trim().isNotEmpty) {
      lines..add('')..add('context: ${context.trim()}');
    }
    if (library != null && library.trim().isNotEmpty) {
      lines.add('library: ${library.trim()}');
    }
    if (information != null && information.trim().isNotEmpty) {
      lines..add('')..add('details:')..add(information.trim());
    }
    lines..add('')..add('stack:')..add('${stack ?? StackTrace.empty}');
    final body = lines.join('\n');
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
        final last = await _lastFile();
        if (last != null) {
          await last.parent.create(recursive: true);
          await last.writeAsString(body);
        }
      } catch (_) {}
      try {
        await saveBytes(_fileName(stamp), Uint8List.fromList(utf8.encode(body)));
      } catch (_) {}
      _busy = false;
    }();
  }

  /// The crash kept from the last run, if there is one. Reading it clears the
  /// pending one and keeps a copy as the last report.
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

  /// The last report kept on the device, whether or not it was shown.
  static Future<String?> lastText() async {
    try {
      final f = await _lastFile();
      if (f == null || !await f.exists()) return null;
      final text = await f.readAsString();
      return text.trim().isEmpty ? null : text;
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearLast() async {
    try {
      final f = await _lastFile();
      if (f != null && await f.exists()) await f.delete();
    } catch (_) {}
  }

  /// Sends the report through the phone's own share sheet, so it reaches
  /// Telegram or WhatsApp without anyone opening the file manager.
  static Future<String> shareText(String text) async {
    try {
      final stamp = DateTime.now();
      if (kIsWeb) {
        await Share.share(text);
        return 'the share sheet';
      }
      final tmp = await getTemporaryDirectory();
      final file = File('${tmp.path}${Platform.pathSeparator}${_fileName(stamp)}');
      await file.writeAsString(text, flush: true);
      await Share.shareXFiles([XFile(file.path)], text: 'MedQ crash report');
      return 'the share sheet - pick Files, Drive or WhatsApp to send $text';
    } catch (e) {
      return 'Could not open the share sheet: $e';
    }
  }

  static Future<String> shareLast() async {
    final text = await lastText();
    if (text == null) return 'no report is kept on this device';
    return shareText(text);
  }

  static Future<String> save(String text) async {
    try {
      return await saveBytes(
          _fileName(DateTime.now()), Uint8List.fromList(utf8.encode(text)));
    } catch (e) {
      return 'Could not save the file: $e';
    }
  }
}

/// The screen the app opens on after a crash, so the person can read what
/// happened, copy it, or send it on.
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
                'This is what went wrong last time. Send it, copy it or save it, so it can be looked at. '
                'The file goes to the MedQ folder on the phone, or to Download/MedQ when All files access is off.',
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
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: onDismiss,
                    icon: const Icon(Icons.check, size: 16),
                    label: const Text('Continue'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final how = await CrashLog.shareText(text);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text('Sent through $how')));
                    },
                    icon: const Icon(Icons.ios_share, size: 16),
                    label: const Text('Share'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final saved = await CrashLog.save(text);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text('Saved to $saved')));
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

/// Settings > Crash report: the last one MedQ kept, with the two ways to send
/// it, so a crash seen at three in the morning can still be reported later.
class CrashReportCard extends StatefulWidget {
  const CrashReportCard({super.key});

  @override
  State<CrashReportCard> createState() => _CrashReportCardState();
}

class _CrashReportCardState extends State<CrashReportCard> {
  String? text;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final kept = await CrashLog.lastText();
    if (mounted) {
      setState(() {
        text = kept;
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Padding(
          padding: EdgeInsets.all(12), child: LinearProgressIndicator());
    }
    final kept = text;
    if (kept == null) {
      return Text(
        'Nothing kept. MedQ writes the whole report here the next time it closes unexpectedly.',
        style: TextStyle(fontSize: 12.5, color: T.muted, height: 1.5),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          constraints: const BoxConstraints(maxHeight: 200),
          decoration: BoxDecoration(
            color: T.canvas,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: T.border),
          ),
          child: SingleChildScrollView(
            child: SelectableText(
              kept,
              style: const TextStyle(
                  fontSize: 11, height: 1.45, fontFamily: 'monospace'),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () async {
                final how = await CrashLog.shareLast();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text('Sent through $how')));
              },
              icon: const Icon(Icons.ios_share, size: 16),
              label: const Text('Send the report'),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                final saved = await CrashLog.save(kept);
                if (!context.mounted) return;
                ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text('Saved to $saved')));
              },
              icon: const Icon(Icons.save_alt, size: 16),
              label: const Text('Save the file'),
            ),
            TextButton(
              onPressed: () async {
                await CrashLog.clearLast();
                await _load();
              },
              child: const Text('Clear'),
            ),
          ],
        ),
      ],
    );
  }
}
