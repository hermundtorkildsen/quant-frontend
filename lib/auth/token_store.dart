import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class TokenStore {
  static const _key = 'quant_jwt';

  final FlutterSecureStorage _storage;

  TokenStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  Future<String?> getToken() => _storage.read(key: _key);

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
