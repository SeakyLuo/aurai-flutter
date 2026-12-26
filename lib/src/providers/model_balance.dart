import 'balance_authorization.dart';
import 'dart:convert';
import 'dart:io';

import '../domain/model_provider.dart';

class CurrencyBalance {
  const CurrencyBalance({
    required this.currency,
    required this.total,
    required this.toppedUp,
    required this.granted,
  });
  final String currency;
  final String total;
  final String? toppedUp;
  final String? granted;

  Map<String, Object?> toJson() => {
    'currency': currency,
    'totalBalance': total,
    if (toppedUp != null) 'toppedUpBalance': toppedUp,
    if (granted != null) 'grantedBalance': granted,
  };
}

sealed class BalanceResult {
  const BalanceResult();
  DateTime get checkedAt;
  Map<String, Object?> toJson();
}

class BalanceAuthorizationRequired extends BalanceResult {
  BalanceAuthorizationRequired(this.provider);
  final String provider;
  @override
  final checkedAt = DateTime.now();

  @override
  Map<String, Object?> toJson() => {
    'provider': provider,
    'authorizationRequired': true,
  };
}

class ModelBalance extends BalanceResult {
  const ModelBalance({
    required this.available,
    required this.provider,
    required this.balances,
    required this.checkedAt,
  });
  final String provider;
  final bool available;
  final List<CurrencyBalance> balances;
  @override
  final DateTime checkedAt;

  @override
  Map<String, Object?> toJson() => {
    'provider': provider,
    'source': '${provider} account balance API',
    'availableForApiCalls': available,
    'checkedAt': checkedAt.toUtc().toIso8601String(),
    'balances': balances.map((balance) => balance.toJson()).toList(),
  };
}

class ModelBalanceClient {
  HttpClient? _client;

  static bool supports(ModelConfig config) {
    return config.balanceConfig != null;
  }

  Future<BalanceResult> load(ModelConfig config) async {
    if (!supports(config)) {
      throw const ModelProviderException('暂未接入该模型服务的余额查询');
    }
    if (!config.isConfigured) {
      throw ModelProviderException('请先在模型设置中配置 ${config.displayName} 密钥');
    }
    if (config.usesAccountToken) {
      final auth = await BalanceAuthorization(config).read();
      if (auth == null) return BalanceAuthorizationRequired(config.displayName);
      return query(config, auth);
    }
    return query(config, (account: null, token: config.apiKey));
  }

  Future<ModelBalance> query(ModelConfig config, BalanceCredential auth) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    _client = client;
    try {
      return await _load(
        client,
        config,
        auth,
      ).timeout(const Duration(seconds: 10));
    } finally {
      client.close(force: true);
      if (identical(_client, client)) _client = null;
    }
  }

  Future<ModelBalance> _load(
    HttpClient client,
    ModelConfig config,
    BalanceCredential auth,
  ) async {
    final balanceConfig = config.balanceConfig!;
    final url = balanceConfig.url;
    final request = await client.getUrl(Uri.parse(url));
    request.followRedirects = false;
    request.headers.set(
      HttpHeaders.authorizationHeader,
      'Bearer ${auth.token}',
    );
    if (balanceConfig.accountHeader.isNotEmpty) {
      request.headers.set(balanceConfig.accountHeader, auth.account!);
    }
    final response = await request.close();
    final body = await utf8.decoder.bind(response).join();
    if (response.statusCode != 200) {
      throw ModelProviderException(
        response.reasonPhrase,
        statusCode: response.statusCode,
        detail: body,
      );
    }
    final json = jsonDecode(body) as Map;
    if (balanceConfig.successPath.isNotEmpty &&
        _valueAt(json, balanceConfig.successPath).toString() !=
            balanceConfig.successValue) {
      throw ModelProviderException(
        '余额接口返回失败状态',
        statusCode: response.statusCode,
        detail: body,
      );
    }
    if (balanceConfig.accountPath.isNotEmpty &&
        _valueAt(json, balanceConfig.accountPath).toString() != auth.account) {
      throw const ModelProviderException('账户信息与授权不匹配');
    }
    String amount(Map item, String path) {
      final value = num.parse(_valueAt(item, path).toString());
      return balanceConfig.unitsPerCurrency == 1
          ? value.toString()
          : (value / balanceConfig.unitsPerCurrency).toString();
    }

    final items = balanceConfig.itemsPath.isEmpty
        ? [json]
        : _valueAt(json, balanceConfig.itemsPath) as List;
    final balances = [
      for (final item in items)
        CurrencyBalance(
          currency: balanceConfig.currencyPath.isEmpty
              ? balanceConfig.currency
              : (_valueAt(item as Map, balanceConfig.currencyPath) as String),
          total: amount(item as Map, balanceConfig.totalPath),
          toppedUp: balanceConfig.toppedUpPath.isEmpty
              ? null
              : amount(item, balanceConfig.toppedUpPath),
          granted: balanceConfig.grantedPath.isEmpty
              ? null
              : amount(item, balanceConfig.grantedPath),
        ),
    ];
    return ModelBalance(
      provider: config.displayName,
      available: balanceConfig.availablePath.isEmpty
          ? balances.any((balance) => num.parse(balance.total) > 0)
          : _valueAt(json, balanceConfig.availablePath) as bool,
      checkedAt: DateTime.now(),
      balances: balances,
    );
  }

  Object? _valueAt(Map json, String path) {
    Object? value = json;
    for (final field in path.split('.')) {
      value = (value as Map)[field];
    }
    return value;
  }

  void close() => _client?.close(force: true);
}
