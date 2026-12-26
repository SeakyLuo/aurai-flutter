import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/model_provider.dart';

typedef BalanceCredential = ({String token, String? account});

/// Scope the plaintext credential to the approved endpoint and model key.
class BalanceAuthorization {
  BalanceAuthorization(ModelConfig config) : _key = _storageKey(config);
  static final _storage = SharedPreferencesAsync();
  final String _key;

  static String _storageKey(ModelConfig config) {
    final balance = config.balanceConfig!;
    final scope = jsonEncode([
      config.service.name,
      config.apiKey,
      config.baseUrl,
      balance.url,
      balance.accountHeader,
    ]);
    return 'balance.${sha256.convert(utf8.encode(scope))}';
  }

  bool matches(ModelConfig config) =>
      config.usesAccountToken && _key == _storageKey(config);

  Future<void> disconnect() => _storage.remove(_key);

  Future<BalanceCredential?> read() async {
    final stored = await _storage.getString(_key);
    if (stored == null) return null;
    final auth = jsonDecode(stored) as Map;
    return (
      account: auth['account'] as String?,
      token: auth['token'] as String,
    );
  }

  Future<void> apply(BalanceCredential? credential) => credential == null
      ? disconnect()
      : _storage.setString(
          _key,
          jsonEncode({
            'account': credential.account,
            'token': credential.token,
          }),
        );
}
