import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Tokens and guest credentials, kept in the platform keychain/keystore.
class SessionStore {
  SessionStore([FlutterSecureStorage? storage]) : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  String? _access;
  String? _refresh;
  bool _loaded = false;

  static const _kAccess = 'vb_access';
  static const _kRefresh = 'vb_refresh';
  static const _kGuestId = 'vb_guest_id';
  static const _kGuestSecret = 'vb_guest_secret';

  Future<void> _load() async {
    if (_loaded) return;
    _access = await _storage.read(key: _kAccess);
    _refresh = await _storage.read(key: _kRefresh);
    _loaded = true;
  }

  Future<String?> accessToken() async {
    await _load();
    return _access;
  }

  Future<String?> refreshToken() async {
    await _load();
    return _refresh;
  }

  Future<void> saveTokens({required String access, String? refresh}) async {
    _access = access;
    await _storage.write(key: _kAccess, value: access);
    if (refresh != null) {
      _refresh = refresh;
      await _storage.write(key: _kRefresh, value: refresh);
    }
    _loaded = true;
  }

  Future<void> clearTokens() async {
    _access = null;
    _refresh = null;
    await _storage.delete(key: _kAccess);
    await _storage.delete(key: _kRefresh);
  }

  Future<void> saveGuest(int id, String secret) async {
    await _storage.write(key: _kGuestId, value: '$id');
    await _storage.write(key: _kGuestSecret, value: secret);
  }

  Future<(int, String)?> guest() async {
    final id = int.tryParse(await _storage.read(key: _kGuestId) ?? '');
    final secret = await _storage.read(key: _kGuestSecret);
    return (id == null || secret == null) ? null : (id, secret);
  }

  Future<void> clearGuest() async {
    await _storage.delete(key: _kGuestId);
    await _storage.delete(key: _kGuestSecret);
  }
}
