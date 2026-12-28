import 'package:flutter/material.dart';

import '../auth.dart';
import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'medq_dialog.dart';
import 'widgets.dart';
import 'system.dart';

/// Admin: groups of accounts, so an exam can be sent to a whole group at once.
class GroupsPage extends StatefulWidget {
  const GroupsPage({super.key});

  @override
  State<GroupsPage> createState() => _GroupsPageState();
}

class _GroupsPageState extends State<GroupsPage> {
  List<Map<String, Object?>> groups = [];
  List<User> users = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final g = await Dao.groups();
    final u = await AuthService.users();
    if (mounted) {
      setState(() {
        groups = g;
        users = u;
        loading = false;
      });
    }
  }

  Future<void> _create() async {
    final name = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => MedqDialog(
        title: 'New group',
        subtitle: 'A teaching group that exams and sessions can be sent to.',
        saveLabel: 'Create',
        onCancel: () => Navigator.pop(ctx, false),
        onSave: () async {
          if (name.text.trim().isEmpty) return;
          await Dao.createGroup(name.text.trim());
          if (ctx.mounted) Navigator.pop(ctx, true);
        },
        child: TextField(
            controller: name,
            autofocus: true,
            decoration:
                const InputDecoration(hintText: 'e.g. Group A - Tuesday')),
      ),
    );
    if (ok == true) _load();
  }

  Future<void> _editMembers(Map<String, Object?> group) async {
    final groupId = (group['id'] as num).toInt();
    final selected = (await Dao.groupMemberIds(groupId)).toSet();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => MedqAlertDialog(
          title: Text(group['name'] as String,
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final u in users)
                  CheckboxListTile(
                    dense: true,
                    value: selected.contains(u.id),
                    title:
                        Text(u.username, style: const TextStyle(fontSize: 13)),
                    subtitle:
                        Text(u.roleLabel, style: const TextStyle(fontSize: 11)),
                    onChanged: (v) => setLocal(() {
                      if (v == true) {
                        selected.add(u.id);
                      } else {
                        selected.remove(u.id);
                      }
                    }),
                  ),
                if (users.isEmpty)
                  Text('No accounts yet.',
                      style: TextStyle(fontSize: 12.5, color: T.muted)),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                await Dao.setGroupMembers(groupId, selected.toList());
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: 'Groups',
                  subtitle:
                      'Send an exam to a group instead of one account at a time',
                ),
                if (loading)
                  const Padding(
                      padding: EdgeInsets.all(40),
                      child: Center(child: CircularProgressIndicator()))
                else
                  AppCard(
                    title: 'Groups',
                    subtitle: '${groups.length} groups',
                    child: groups.isEmpty
                        ? const EmptyState(
                            icon: Icons.groups_outlined,
                            title: 'No groups yet',
                            message:
                                'Create a group, add accounts to it, then assign an exam to the group.',
                          )
                        : Column(
                            children: [
                              for (final g in groups)
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 8),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 30,
                                        height: 30,
                                        decoration: BoxDecoration(
                                            color: T.indigoSoft,
                                            borderRadius:
                                                BorderRadius.circular(8)),
                                        child: Icon(Icons.groups_outlined,
                                            size: 16, color: T.indigo),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(g['name'] as String,
                                                style: TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w600,
                                                    color: T.ink)),
                                            Text(
                                                '${g['member_count']} accounts',
                                                style: TextStyle(
                                                    fontSize: 10.5,
                                                    color: T.muted)),
                                          ],
                                        ),
                                      ),
                                      TextButton(
                                          onPressed: () => _editMembers(g),
                                          child: const Text('Members')),
                                      IconButton(
                                        onPressed: () async {
                                          await Dao.deleteGroup(
                                              (g['id'] as num).toInt());
                                          _load();
                                        },
                                        icon: Icon(Icons.delete_outline,
                                            size: 17, color: T.muted),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                  ),
              ],
            ),
          ),
        ),
        PrimaryBar(
          child: PrimaryAction(
            label: 'New group',
            icon: Icons.group_add_outlined,
            onTap: _create,
          ),
        ),
      ],
    );
  }
}

/// Opens the "send this exam" dialog. Returns true when something was saved.
Future<bool> showAssignDialog(BuildContext context, ExamRow exam) async {
  final users = await AuthService.users();
  final groups = await Dao.groups();
  int? userId = users.isEmpty ? null : users.first.id;
  int? groupId = groups.isEmpty ? null : (groups.first['id'] as num).toInt();
  bool toGroup = groups.isNotEmpty;
  final attempts = TextEditingController(text: '1');
  String? deadline;
  if (!context.mounted) return false;
  final saved = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => MedqAlertDialog(
        title: Text('Send "${exam.title}"',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ChoiceChip(
                    label: const Text('To an account'),
                    selected: !toGroup,
                    onSelected: (_) => setLocal(() => toGroup = false),
                    selectedColor: T.indigoSoft,
                    showCheckmark: false,
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('To a group'),
                    selected: toGroup,
                    onSelected: groups.isEmpty
                        ? null
                        : (_) => setLocal(() => toGroup = true),
                    selectedColor: T.indigoSoft,
                    showCheckmark: false,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (toGroup)
                DropdownButtonFormField<int>(
                  initialValue: groupId,
                  decoration: const InputDecoration(hintText: 'Group'),
                  items: [
                    for (final g in groups)
                      DropdownMenuItem(
                          value: (g['id'] as num).toInt(),
                          child: Text(g['name'] as String,
                              style: const TextStyle(fontSize: 13))),
                  ],
                  onChanged: (v) => setLocal(() => groupId = v),
                )
              else
                DropdownButtonFormField<int>(
                  initialValue: userId,
                  decoration: const InputDecoration(hintText: 'Account'),
                  items: [
                    for (final u in users)
                      DropdownMenuItem(
                          value: u.id,
                          child: Text('${u.username} (${u.roleLabel})',
                              style: const TextStyle(fontSize: 13))),
                  ],
                  onChanged: (v) => setLocal(() => userId = v),
                ),
              const SizedBox(height: 12),
              TextField(
                controller: attempts,
                keyboardType: TextInputType.number,
                decoration:
                    const InputDecoration(labelText: 'Attempts allowed'),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: ctx,
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 365)),
                  );
                  if (picked != null)
                    setLocal(() => deadline = picked.toIso8601String());
                },
                icon: const Icon(Icons.event_outlined, size: 16),
                label: Text(deadline == null
                    ? 'Set a deadline (optional)'
                    : 'Deadline: ${deadline!.substring(0, 10)}'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (toGroup && groupId == null) return;
              if (!toGroup && userId == null) return;
              await Dao.createAssignment(
                examId: exam.id,
                userId: toGroup ? null : userId,
                groupId: toGroup ? groupId : null,
                deadline: deadline,
                attemptsAllowed: int.tryParse(attempts.text.trim()) ?? 1,
              );
              if (ctx.mounted) Navigator.pop(ctx, true);
            },
            child: const Text('Send'),
          ),
        ],
      ),
    ),
  );
  return saved == true;
}

/// Shared card that lists what has been sent and to whom.
class AssignmentsCard extends StatefulWidget {
  const AssignmentsCard({super.key});

  @override
  State<AssignmentsCard> createState() => _AssignmentsCardState();
}

class _AssignmentsCardState extends State<AssignmentsCard> {
  List<Map<String, Object?>> rows = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await Dao.assignments();
    if (mounted) setState(() => rows = list);
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      title: 'Sent exams',
      subtitle: rows.isEmpty ? null : '${rows.length} assignments',
      child: rows.isEmpty
          ? const EmptyState(
              icon: Icons.send_outlined,
              title: 'Nothing sent yet',
              message:
                  'Use Assign on an exam to send it to an account or a group.',
            )
          : Column(
              children: [
                for (final a in rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Icon(Icons.send_outlined, size: 15, color: T.faint),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text((a['exam_title'] ?? 'Exam') as String,
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: T.ink)),
                              Text(
                                '${a['group_name'] != null ? 'Group: ${a['group_name']}' : 'Account: ${a['username']}'}'
                                ' · ${a['attempts_allowed']} attempt(s)'
                                '${a['deadline'] != null ? ' · due ${(a['deadline'] as String).substring(0, 10)}' : ''}',
                                style:
                                    TextStyle(fontSize: 10.5, color: T.muted),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () async {
                            await Dao.deleteAssignment(
                                (a['id'] as num).toInt());
                            _load();
                          },
                          icon: Icon(Icons.delete_outline,
                              size: 16, color: T.muted),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
