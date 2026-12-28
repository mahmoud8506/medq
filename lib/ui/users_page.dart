import 'package:flutter/material.dart';

import '../auth.dart';
import '../state.dart';
import '../theme.dart';
import 'widgets.dart';
import 'system.dart';
import 'medq_dialog.dart';

/// Admin only: accounts and what each one is allowed to do.
class UsersPage extends StatefulWidget {
  const UsersPage({super.key});

  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  List<User>? users;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await AuthService.users();
    if (mounted) setState(() => users = list);
  }

  Future<void> _addUser() async {
    final username = TextEditingController();
    final password = TextEditingController();
    String role = 'editor';
    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => MedqAlertDialog(
          title: const Text('New account',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Username',
                    style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: T.muted)),
                const SizedBox(height: 6),
                TextField(
                    controller: username,
                    decoration:
                        const InputDecoration(hintText: 'e.g. dr.ahmed')),
                const SizedBox(height: 12),
                Text('Password',
                    style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: T.muted)),
                const SizedBox(height: 6),
                TextField(
                    controller: password,
                    obscureText: true,
                    decoration: const InputDecoration(
                        hintText: 'At least 6 characters')),
                const SizedBox(height: 12),
                Text('Role',
                    style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: T.muted)),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  initialValue: role,
                  items: const [
                    DropdownMenuItem(
                        value: 'admin', child: Text('Admin - everything')),
                    DropdownMenuItem(
                        value: 'editor',
                        child: Text('Editor - content, no users')),
                    DropdownMenuItem(
                        value: 'viewer',
                        child: Text('Viewer - read and practice')),
                  ],
                  onChanged: (v) => setLocal(() => role = v ?? role),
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
                if (username.text.trim().length < 3 || password.text.length < 6)
                  return;
                await AuthService.createUser(
                    username: username.text,
                    password: password.text,
                    role: role);
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
    if (created == true) _load();
  }

  Future<void> _resetPassword(User u) async {
    final password = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => MedqAlertDialog(
        title: Text('New password for ${u.username}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: TextField(
            controller: password,
            obscureText: true,
            decoration:
                const InputDecoration(hintText: 'At least 6 characters')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (password.text.length < 6) return;
              await AuthService.setPassword(u.id, password.text);
              if (ctx.mounted) Navigator.pop(ctx, true);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Password changed for ${u.username}.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = AppState.I.user;
    final list = users;
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: 'Users & roles',
                  subtitle:
                      'Admin manages everything · Editor adds modules, questions and exams · Viewer reads and practises',
                ),
                AppCard(
                  title: 'Accounts',
                  subtitle: list == null
                      ? 'Loading...'
                      : '${list.length} accounts on this device',
                  child: list == null
                      ? const Padding(
                          padding: EdgeInsets.all(30),
                          child: Center(child: CircularProgressIndicator()))
                      : Column(
                          children: [
                            for (final u in list)
                              Container(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 10),
                                decoration: BoxDecoration(
                                    border: Border(
                                        bottom:
                                            BorderSide(color: T.borderSoft))),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 30,
                                      height: 30,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: u.isAdmin
                                            ? T.indigo
                                            : const Color(0xFFF1F2F6),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Text(
                                          u.username
                                              .substring(0, 1)
                                              .toUpperCase(),
                                          style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: u.isAdmin
                                                  ? Colors.white
                                                  : T.muted)),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Text(u.username,
                                                  style: TextStyle(
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: T.ink)),
                                              if (me != null &&
                                                  me.id == u.id) ...[
                                                const SizedBox(width: 6),
                                                Pill('You',
                                                    color: T.teal,
                                                    bg: T.tealSoft,
                                                    small: true),
                                              ],
                                            ],
                                          ),
                                          Text(u.active ? 'Active' : 'Disabled',
                                              style: TextStyle(
                                                  fontSize: 10.5,
                                                  color: u.active
                                                      ? T.green
                                                      : T.red)),
                                        ],
                                      ),
                                    ),
                                    DropdownButton<String>(
                                      value: u.role,
                                      underline: const SizedBox.shrink(),
                                      style: TextStyle(
                                          fontSize: 12.5,
                                          color: T.inkSoft,
                                          fontWeight: FontWeight.w600),
                                      items: const [
                                        DropdownMenuItem(
                                            value: 'admin',
                                            child: Text('Admin')),
                                        DropdownMenuItem(
                                            value: 'editor',
                                            child: Text('Editor')),
                                        DropdownMenuItem(
                                            value: 'viewer',
                                            child: Text('Viewer')),
                                      ],
                                      onChanged: (v) async {
                                        if (v == null) return;
                                        await AuthService.setRole(u.id, v);
                                        _load();
                                      },
                                    ),
                                    IconButton(
                                      tooltip: u.active
                                          ? 'Disable account'
                                          : 'Enable account',
                                      onPressed: () async {
                                        await AuthService.setActive(
                                            u.id, !u.active);
                                        _load();
                                      },
                                      icon: Icon(
                                          u.active
                                              ? Icons.toggle_on
                                              : Icons.toggle_off_outlined,
                                          size: 22,
                                          color: u.active ? T.green : T.faint),
                                    ),
                                    IconButton(
                                      tooltip: 'Change password',
                                      onPressed: () => _resetPassword(u),
                                      icon: Icon(Icons.key_outlined,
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
            label: 'New account',
            icon: Icons.person_add_alt_1,
            onTap: _addUser,
          ),
        ),
      ],
    );
  }
}
