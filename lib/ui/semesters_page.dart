import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'save_file.dart';
import 'widgets.dart';

/// Every semester in one place: the active one, and what can be done to each.
class SemestersPage extends StatefulWidget {
  const SemestersPage({super.key});

  @override
  State<SemestersPage> createState() => _SemestersPageState();
}

class _SemestersPageState extends State<SemestersPage> {
  List<Term> terms = const [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final t = await Dao.terms();
    if (!mounted) return;
    setState(() {
      terms = t;
      loading = false;
    });
  }

  void _say(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: error ? const Color(0xFFB3261E) : null,
      duration: Duration(seconds: error ? 8 : 4),
    ));
  }

  Future<String?> _ask(String title, String initial) {
    final c = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(labelText: 'Name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Save')),
        ],
      ),
    );
  }

  Future<void> _makeActive(Term t) async {
    await AppState.I.setTerm(t.id);
    await _load();
    _say('${t.name} is the active semester.');
  }

  Future<void> _rename(Term t) async {
    final name = await _ask('Rename semester', t.name);
    if (name == null || name.isEmpty) return;
    await Dao.renameTerm(t.id, name);
    await AppState.I.loadTerms();
    await _load();
    _say('Renamed to $name.');
  }

  Future<void> _copy(Term t) async {
    final name = await _ask('Copy semester', '${t.name} (copy)');
    if (name == null || name.isEmpty) return;
    final id = await Dao.copyTerm(t.id, name);
    await AppState.I.loadTerms();
    await _load();
    _say('Copied to $name.');
    if (id > 0) await AppState.I.setTerm(id);
  }

  Future<void> _export(Term t) async {
    try {
      final data = await Dao.exportTerm(t.id);
      final bytes = Uint8List.fromList(utf8.encode(const JsonEncoder.withIndent('  ').convert(data)));
      final path = await saveBytes('MedQ semester ${t.name}.json', bytes);
      _say('Semester exported to $path');
    } catch (e) {
      _say('Could not export it: $e', error: true);
    }
  }

  Future<void> _delete(Term t) async {
    final held = await Dao.termContents(t.id);
    final lines = <String>[
      '${held['modules'] ?? 0} modules and ${held['topics'] ?? 0} topics',
      '${held['questions'] ?? 0} questions, with their options and answers',
      '${held['exams'] ?? 0} exams and their attempts',
      '${held['sessions'] ?? 0} timetable sessions, and its week states',
      'its course specifications, blueprint and exam days',
    ];
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete "${t.name}"?', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Everything in this semester goes with it:',
                style: TextStyle(fontSize: 13, height: 1.5)),
            const SizedBox(height: 8),
            for (final l in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('•  ', style: TextStyle(fontSize: 13)),
                    Expanded(child: Text(l, style: const TextStyle(fontSize: 13, height: 1.4))),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            const Text('Nothing moves to another semester, and this cannot be undone.',
                style: TextStyle(fontSize: 12.5, height: 1.5, color: Color(0xFF8A4B2A))),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB3261E)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete it'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final before = terms.length;
    await Dao.deleteTerm(t.id);
    await AppState.I.loadTerms();
    await _load();
    if (terms.length == before) {
      _say('The last semester cannot be deleted: MedQ needs one to keep the bank in.', error: true);
      return;
    }
    final next = terms.isEmpty ? null : terms.first;
    if (next != null) await AppState.I.setTerm(next.id);
    _say('Deleted ${t.name}.');
  }

  Future<void> _new() async {
    final name = await _ask('New semester', 'New semester');
    if (name == null || name.isEmpty) return;
    await AppState.I.newTerm(name);
    await _load();
    _say('$name created and made active.');
  }

  Future<void> _import() async {
    try {
      final picked = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['json']);
      final file = picked.firstOrNull;
      final bytes = file == null ? null : await file.readAsBytes();
      if (bytes == null) return;
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, Object?>) {
        _say('That file is not a MedQ semester file.', error: true);
        return;
      }
      final suggested = (decoded['term'] is Map) ? '${(decoded['term'] as Map)['name']} (imported)' : 'Imported semester';
      final name = await _ask('Import semester', suggested);
      if (name == null || name.isEmpty) return;
      final id = await Dao.importTerm(decoded, name);
      await AppState.I.loadTerms();
      await _load();
      await AppState.I.setTerm(id);
      _say('Imported $name.');
    } catch (e) {
      _say('Import failed: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PageHeader(title: 'Semesters', subtitle: 'Each semester keeps its own modules, questions, exams and schedule'),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (loading)
                  const Padding(padding: EdgeInsets.symmetric(vertical: 18), child: Center(child: CircularProgressIndicator()))
                else
                  for (final t in terms) _row(t),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(onPressed: _new, icon: const Icon(Icons.add, size: 17), label: const Text('New semester')),
                    OutlinedButton.icon(
                      onPressed: _import,
                      icon: const Icon(Icons.file_upload_outlined, size: 16),
                      label: const Text('Import a semester file'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(Term t) {
    final active = t.id == AppState.I.currentTermId;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: T.borderSoft))),
      child: Row(
        children: [
          Icon(active ? Icons.radio_button_checked : Icons.radio_button_unchecked,
              size: 17, color: active ? T.indigo : T.faint),
          const SizedBox(width: 10),
          Expanded(
            child: Text(t.name, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: T.ink)),
          ),
          if (active)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(color: T.indigoSoft, borderRadius: BorderRadius.circular(6)),
                child: Text('ACTIVE', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: T.indigoDeep)),
              ),
            ),
          PopupMenuButton<String>(
            tooltip: 'Actions',
            onSelected: (v) {
              switch (v) {
                case 'active':
                  _makeActive(t);
                  break;
                case 'rename':
                  _rename(t);
                  break;
                case 'copy':
                  _copy(t);
                  break;
                case 'export':
                  _export(t);
                  break;
                case 'delete':
                  _delete(t);
                  break;
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'active', child: Text('Make active', style: TextStyle(fontSize: 13))),
              PopupMenuItem(value: 'rename', child: Text('Rename…', style: TextStyle(fontSize: 13))),
              PopupMenuItem(value: 'copy', child: Text('Copy…', style: TextStyle(fontSize: 13))),
              PopupMenuItem(value: 'export', child: Text('Export a file…', style: TextStyle(fontSize: 13))),
              PopupMenuItem(value: 'delete', child: Text('Delete…', style: TextStyle(fontSize: 13))),
            ],
          ),
        ],
      ),
    );
  }
}
