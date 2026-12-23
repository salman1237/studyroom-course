import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Where the Campus365 access token lives (Rule B3): secure storage only, never plain preferences or logs.
abstract interface class TokenStore {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> clear();
}

class SecureTokenStore implements TokenStore {
  const SecureTokenStore(this._storage, {this._key = 'c365_access_token'});

  final String _key;
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String token) => _storage.write(key: _key, value: token);

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

final tokenStoreProvider = Provider<TokenStore>((ref) => const SecureTokenStore(FlutterSecureStorage()));

/// The signed-in student's Campus365 uid (Data_Model §2: secure storage, `c365_user_uid`), saved at sign-in and at each
/// launch check that reaches Campus365, so an exam started offline still knows its owner (F039, D-037). Wiped at sign-out.
final uidStoreProvider = Provider<TokenStore>(
  (ref) => const SecureTokenStore(FlutterSecureStorage(), key: 'c365_user_uid'),
);
