import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../config.dart';
import 'account_api.dart';
import 'token_store.dart';

/// Who is playing: a guest (dev-mode token, matches the server's AUTH_MODE=dev) or a signed-in
/// account (username + password; the server token is kept in secure storage).
/// Online, accounts connect with "jwt:<accountId>:<token>"; on the same Wi-Fi everyone uses the
/// guest form, so "token.split(':')[1]" is always the player id.
class AuthenticationManager extends ChangeNotifier {
  AuthenticationManager({TokenStore? store, AccountApi? api})
      : _store = store ?? SecureTokenStore(),
        _apiOverride = api;

  final TokenStore _store;
  final AccountApi? _apiOverride;
  AccountApi? _api;
  AccountApi get api => _apiOverride ?? (_api ??= AccountApi());

  String? _id;
  String? _name;
  String? _accountToken;

  bool get signedIn => _id != null;
  /// Signed in with a username and password (ranked on the leaderboard).
  bool get isAccount => _accountToken != null;
  String? get accountToken => _accountToken;
  String get userId => _id ?? '';
  String get displayName => _name ?? '';
  String get token => isAccount && AppConfig.mode == ServerMode.online
      ? 'jwt:$_id:$_accountToken'
      : 'dev:$_id:$_name';

  Future<bool> restore() async {
    final account = await _store.read();
    if (account != null) {
      _id = account.id;
      _name = account.username;
      _accountToken = account.token;
    } else {
      final p = await SharedPreferences.getInstance();
      _id = p.getString('uid');
      _name = p.getString('name');
      _accountToken = null;
    }
    notifyListeners();
    return signedIn;
  }

  Future<void> signInAsGuest(String name) async {
    final p = await SharedPreferences.getInstance();
    final rnd = Random.secure();
    _id = p.getString('uid') ??
        List.generate(12, (_) => rnd.nextInt(36).toRadixString(36)).join();
    final clean = name.trim().replaceAll(':', '');
    _name = clean.length > 20 ? clean.substring(0, 20) : clean;
    await p.setString('uid', _id!);
    await p.setString('name', _name!);
    if (isAccount) await _store.clear();
    _accountToken = null;
    notifyListeners();
  }

  /// Signs in to an existing account. Throws [AccountException].
  Future<void> signIn(String username, String password) async =>
      _useAccount(await api.login(username.trim(), password));

  /// Creates an account and signs in. Throws [AccountException].
  Future<void> register(String username, String password) async =>
      _useAccount(await api.register(username.trim(), password));

  Future<void> _useAccount(AuthResult r) async {
    await _store.write(StoredAccount(r.id, r.username, r.token));
    _id = r.id;
    _name = r.username;
    _accountToken = r.token;
    notifyListeners();
  }

  /// Deletes the account on the server (password needed again), then signs out.
  Future<void> deleteAccount(String password) async {
    final t = _accountToken;
    if (t == null) return;
    await api.deleteAccount(t, password);
    await signOut();
  }

  /// The server no longer accepts the token (expired, deleted elsewhere): sign out.
  Future<void> accountExpired() async {
    if (!isAccount) return;
    await signOut();
  }

  Future<void> signOut() async {
    final p = await SharedPreferences.getInstance();
    await p.remove('uid');
    await p.remove('name');
    await _store.clear();
    _id = null;
    _name = null;
    _accountToken = null;
    notifyListeners();
  }
}
