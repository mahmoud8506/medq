import 'package:flutter/material.dart';

import '../auth.dart';
import '../state.dart';
import '../theme.dart';

/// First run asks for the admin account; after that the app opens on a sign-in.
class AuthGate extends StatefulWidget {
  final Widget child;
  const AuthGate({super.key, required this.child});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool? hasUsers;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final n = await AuthService.userCount();
    // A session saved on this device: sign straight back in, so reloading the
    // page or reopening the app does not ask for the password again.
    final saved = await AuthService.currentSession();
    if (saved != null) AppState.I.setUser(saved);
    if (mounted) setState(() => hasUsers = n > 0);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppState.I,
      builder: (context, _) {
        if (hasUsers == null) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (AppState.I.user != null) return widget.child;
        return hasUsers!
            ? LoginScreen(onSignedIn: (u) async {
                await AuthService.saveSession(u.id);
                AppState.I.setUser(u);
              })
            : AdminSetupScreen(onCreated: (u) async {
                await AuthService.saveSession(u.id);
                AppState.I.setUser(u);
              });
      },
    );
  }
}

class _AuthCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<Widget> children;
  const _AuthCard({required this.title, required this.subtitle, required this.children});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: T.canvas,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: T.border),
                boxShadow: T.cardShadow,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.asset('assets/icon/medq.png', width: 36, height: 36, fit: BoxFit.cover),
                      ),
                      const SizedBox(width: 10),
                      const Text('MedQ',
                          style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: T.ink, letterSpacing: -0.3)),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: T.ink, letterSpacing: -0.3)),
                  const SizedBox(height: 4),
                  Text(subtitle, style: const TextStyle(fontSize: 12.5, color: T.muted, height: 1.5)),
                  const SizedBox(height: 20),
                  ...children,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AdminSetupScreen extends StatefulWidget {
  final ValueChanged<User> onCreated;
  const AdminSetupScreen({super.key, required this.onCreated});

  @override
  State<AdminSetupScreen> createState() => _AdminSetupScreenState();
}

class _AdminSetupScreenState extends State<AdminSetupScreen> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  String? error;
  bool busy = false;

  Future<void> _create() async {
    final name = _username.text.trim();
    if (name.length < 3) {
      setState(() => error = 'Username must be at least 3 characters.');
      return;
    }
    if (_password.text.length < 6) {
      setState(() => error = 'Password must be at least 6 characters.');
      return;
    }
    if (_password.text != _confirm.text) {
      setState(() => error = 'The two passwords do not match.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    final user = await AuthService.createUser(username: name, password: _password.text, role: 'admin');
    if (!mounted) return;
    setState(() => busy = false);
    if (user != null) widget.onCreated(user);
  }

  @override
  Widget build(BuildContext context) {
    return _AuthCard(
      title: 'Create the admin account',
      subtitle: 'This is the first run. The admin account manages users, modules, questions and exams. Everything stays on this device.',
      children: [
        _label('Username'),
        TextField(controller: _username, decoration: const InputDecoration(hintText: 'e.g. dr.mahmoud')),
        const SizedBox(height: 14),
        _label('Password'),
        TextField(controller: _password, obscureText: true, onSubmitted: (_) => _create(), decoration: const InputDecoration(hintText: 'At least 6 characters')),
        const SizedBox(height: 14),
        _label('Confirm password'),
        TextField(controller: _confirm, obscureText: true, onSubmitted: (_) => _create(), decoration: const InputDecoration(hintText: 'Repeat the password')),
        if (error != null) ...[
          const SizedBox(height: 12),
          Text(error!, style: const TextStyle(fontSize: 12, color: T.red)),
        ],
        const SizedBox(height: 20),
        FilledButton(onPressed: busy ? null : _create, child: Text(busy ? 'Creating...' : 'Create account and continue')),
      ],
    );
  }
}

class LoginScreen extends StatefulWidget {
  final ValueChanged<User> onSignedIn;
  const LoginScreen({super.key, required this.onSignedIn});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  String? error;
  bool busy = false;

  Future<void> _login() async {
    setState(() {
      busy = true;
      error = null;
    });
    final user = await AuthService.login(_username.text, _password.text);
    if (!mounted) return;
    setState(() => busy = false);
    if (user == null) {
      setState(() => error = 'Wrong username or password, or the account is disabled.');
      return;
    }
    widget.onSignedIn(user);
  }

  @override
  Widget build(BuildContext context) {
    return _AuthCard(
      title: 'Sign in',
      subtitle: 'Your question bank is on this device.',
      children: [
        _label('Username'),
        TextField(controller: _username, decoration: const InputDecoration(hintText: 'Username')),
        const SizedBox(height: 14),
        _label('Password'),
        TextField(
          controller: _password,
          obscureText: true,
          onSubmitted: (_) => _login(),
          decoration: const InputDecoration(hintText: 'Password'),
        ),
        if (error != null) ...[
          const SizedBox(height: 12),
          Text(error!, style: const TextStyle(fontSize: 12, color: T.red)),
        ],
        const SizedBox(height: 20),
        FilledButton(onPressed: busy ? null : _login, child: Text(busy ? 'Signing in...' : 'Sign in')),
      ],
    );
  }
}

Widget _label(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(text, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: T.muted)),
    );
