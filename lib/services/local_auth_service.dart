import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Device-local auth. Nothing leaves the phone.
///
/// Persistence: uses SharedPreferences, which on Android is covered by
/// Auto Backup for Apps. If the user signs in with the same Google account
/// on a new install, Android restores the backup and they're signed back
/// in automatically.
class LocalUser {
  final String name;
  final String email;
  const LocalUser({required this.name, required this.email});
}

class LocalAuthService {
  static const _kUsers = 'local_users_v1';
  static const _kCurrent = 'current_user_email_v1';

  static String _hash(String password, String salt) =>
      sha256.convert(utf8.encode('$salt|$password')).toString();

  static String _norm(String email) => email.trim().toLowerCase();

  static Future<Map<String, dynamic>> _loadUsers() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kUsers);
    if (raw == null || raw.isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic>
          ? decoded
          : <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  static Future<void> _saveUsers(Map<String, dynamic> users) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kUsers, jsonEncode(users));
  }

  static Future<LocalUser> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final cleanName = name.trim();
    final cleanEmail = _norm(email);
    if (cleanName.isEmpty) throw Exception('Please enter your name');
    if (!cleanEmail.contains('@') || !cleanEmail.contains('.')) {
      throw Exception('Please enter a valid email');
    }
    if (password.length < 6) {
      throw Exception('Password must be at least 6 characters');
    }

    final users = await _loadUsers();
    if (users.containsKey(cleanEmail)) {
      throw Exception('An account with this email already exists');
    }

    final salt = DateTime.now().microsecondsSinceEpoch.toString();
    users[cleanEmail] = {
      'name': cleanName,
      'salt': salt,
      'passhash': _hash(password, salt),
    };
    await _saveUsers(users);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kCurrent, cleanEmail);

    return LocalUser(name: cleanName, email: cleanEmail);
  }

  static Future<LocalUser> signIn({
    required String email,
    required String password,
  }) async {
    final cleanEmail = _norm(email);
    final users = await _loadUsers();
    final rec = users[cleanEmail] as Map<String, dynamic>?;
    if (rec == null) throw Exception('No account found for this email');
    final salt = (rec['salt'] ?? '').toString();
    if (_hash(password, salt) != rec['passhash']) {
      throw Exception('Incorrect password');
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kCurrent, cleanEmail);

    return LocalUser(
      name: (rec['name'] ?? '').toString(),
      email: cleanEmail,
    );
  }

  static Future<LocalUser?> currentUser() async {
    final prefs = await SharedPreferences.getInstance();
    final email = prefs.getString(_kCurrent);
    if (email == null) return null;
    final users = await _loadUsers();
    final rec = users[email] as Map<String, dynamic>?;
    if (rec == null) return null;
    return LocalUser(
      name: (rec['name'] ?? '').toString(),
      email: email,
    );
  }

  static Future<void> signOut() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kCurrent);
  }

  /// True if any account exists on this device.
  static Future<bool> hasAnyAccount() async {
    final users = await _loadUsers();
    return users.isNotEmpty;
  }
}
