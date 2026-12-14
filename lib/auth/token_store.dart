import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class TokenStore {
  static const _key = 'quant_jwt';

  final FlutterSecureStorage _storage;

  TokenStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  Future<String?> getToken() async {
    final expected = _revision;
    final token = await _storage.read(key: _key);
    if (expected != _revision) throw StateError('Økten er endret.');
    return token;
  }

  int _revision = 0;
  int get revision => _revision;

  Future<void> setToken(String token) {
    _revision++;
    return _storage.write(key: _key, value: token);
  }

  Future<void> clear() {
    _revision++;
    return _storage.delete(key: _key);
  }
}
