import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// The signed-in account kept on the phone: id, username and the server token.
class StoredAccount {
  final String id, username, token;
  const StoredAccount(this.id, this.username, this.token);
}

/// Where the account token lives. [SecureTokenStore] in the app, [MemoryTokenStore] in tests.
abstract class TokenStore {
  Future<StoredAccount?> read();
  Future<void> write(StoredAccount account);
  Future<void> clear();
}

/// Android Keystore / iOS Keychain backed storage. Never shared preferences.
class SecureTokenStore implements TokenStore {
  SecureTokenStore([FlutterSecureStorage? storage])
      : _s = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _s;
  static const _kId = 'account_id', _kName = 'account_username', _kToken = 'account_token';

  @override
  Future<StoredAccount?> read() async {
    try {
      final id = await _s.read(key: _kId);
      final name = await _s.read(key: _kName);
      final token = await _s.read(key: _kToken);
      if (id == null || name == null || token == null) return null;
      return StoredAccount(id, name, token);
    } catch (_) {
      // Keystore data can't be read (e.g. restored onto a new phone): start signed out.
      await clear();
      return null;
    }
  }

  @override
  Future<void> write(StoredAccount a) async {
    await _s.write(key: _kId, value: a.id);
    await _s.write(key: _kName, value: a.username);
    await _s.write(key: _kToken, value: a.token);
  }

  @override
  Future<void> clear() async {
    try {
      await _s.delete(key: _kId);
      await _s.delete(key: _kName);
      await _s.delete(key: _kToken);
    } catch (_) {}
  }
}

class MemoryTokenStore implements TokenStore {
  StoredAccount? value;
  MemoryTokenStore([this.value]);
  @override
  Future<StoredAccount?> read() async => value;
  @override
  Future<void> write(StoredAccount a) async => value = a;
  @override
  Future<void> clear() async => value = null;
}
