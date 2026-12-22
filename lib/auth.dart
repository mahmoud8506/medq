import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'db/db.dart';

class User {
  final int id;
  final String username;
  final String role;
  final bool active;
  const User({required this.id, required this.username, required this.role, required this.active});

  bool get isAdmin => role == 'admin';
  bool get canEdit => role == 'admin' || role == 'editor';
  String get roleLabel => switch (role) {
        'admin' => 'Admin',
        'editor' => 'Editor',
        _ => 'Viewer',
      };
}

/// Local accounts. Passwords are salted and hashed; nothing leaves the device.
class AuthService {
  static String _hash(String password, String salt) {
    return sha256.convert(utf8.encode('$salt:$password')).toString();
  }

  static String _newSalt() {
    final rnd = Random.secure();
    final bytes = List<int>.generate(16, (_) => rnd.nextInt(256));
    return base64Url.encode(bytes);
  }

  static Future<int> userCount() async {
    final db = await Db.backend();
    final rows = await db.rawQuery('SELECT COUNT(*) AS n FROM users');
    return (rows.first['n'] as num).toInt();
  }

  static Future<User?> createUser({
    required String username,
    required String password,
    required String role,
  }) async {
    final db = await Db.backend();
    final salt = _newSalt();
    final id = await db.insert('users', {
      'username': username.trim().toLowerCase(),
      'password_hash': _hash(password, salt),
      'salt': salt,
      'role': role,
      'active': 1,
      'created_at': DateTime.now().toIso8601String(),
    });
    return User(id: id, username: username.trim(), role: role, active: true);
  }

  static Future<User?> login(String username, String password) async {
    final db = await Db.backend();
    final rows = await db.rawQuery(
      'SELECT * FROM users WHERE username = ? AND active = 1',
      [username.trim().toLowerCase()],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    if (_hash(password, row['salt'] as String) != row['password_hash']) return null;
    return User(
      id: row['id'] as int,
      username: row['username'] as String,
      role: (row['role'] ?? 'viewer') as String,
      active: (row['active'] ?? 1) == 1,
    );
  }

  static Future<List<User>> users() async {
    final db = await Db.backend();
    final rows = await db.rawQuery('SELECT * FROM users ORDER BY id ASC');
    return rows
        .map((r) => User(
              id: r['id'] as int,
              username: r['username'] as String,
              role: (r['role'] ?? 'viewer') as String,
              active: (r['active'] ?? 1) == 1,
            ))
        .toList();
  }

  static Future<void> setRole(int id, String role) async {
    final db = await Db.backend();
    await db.update('users', {'role': role}, where: 'id = ?', whereArgs: [id]);
  }

  static Future<void> setActive(int id, bool active) async {
    final db = await Db.backend();
    await db.update('users', {'active': active ? 1 : 0}, where: 'id = ?', whereArgs: [id]);
  }

  static Future<void> setPassword(int id, String password) async {
    final db = await Db.backend();
    final salt = _newSalt();
    await db.update('users', {'password_hash': _hash(password, salt), 'salt': salt},
        where: 'id = ?', whereArgs: [id]);
  }

  static Future<void> deleteUser(int id) async {
    final db = await Db.backend();
    await db.delete('users', where: 'id = ?', whereArgs: [id]);
  }

  // ------------------------------------------------------------- session
  /// The account signed in on this device, kept in the database so closing,
  /// minimizing or reloading the app does not ask for the password again.
  static const _sessionKey = 'session_user_id';

  static Future<User?> currentSession() async {
    final db = await Db.backend();
    final rows = await db.select('settings', columns: ['value'], where: 'key = ?', whereArgs: [_sessionKey]);
    if (rows.isEmpty) return null;
    final id = int.tryParse('${rows.first['value'] ?? ''}');
    if (id == null) return null;
    final u = await db.select('users', where: 'id = ? AND active = 1', whereArgs: [id]);
    if (u.isEmpty) return null;
    final r = u.first;
    return User(
      id: r['id'] as int,
      username: r['username'] as String,
      role: (r['role'] ?? 'viewer') as String,
      active: (r['active'] ?? 1) == 1,
    );
  }

  static Future<void> saveSession(int userId) async {
    final db = await Db.backend();
    final existing = await db.select('settings', columns: ['key'], where: 'key = ?', whereArgs: [_sessionKey]);
    if (existing.isEmpty) {
      await db.insert('settings', {'key': _sessionKey, 'value': '$userId'});
    } else {
      await db.update('settings', {'value': '$userId'}, where: 'key = ?', whereArgs: [_sessionKey]);
    }
  }

  static Future<void> clearSession() async {
    final db = await Db.backend();
    await db.delete('settings', where: 'key = ?', whereArgs: [_sessionKey]);
  }
}
