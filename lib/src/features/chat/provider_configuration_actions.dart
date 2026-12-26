part of 'chat_controller.dart';

extension ProviderConfigurationActions on ChatController {
  Future<void> saveProviderIcon(ModelService service, String? icon) =>
      _serializeModelSettings(() async {
        final old = modelSettings.profile(service);
        final details = _updatedProviderDetails(
          old,
          icon: icon,
          modelReasoning: old.details?.modelReasoning ?? const {},
        );
        await _saveConfig(
          old.copyWith(details: details),
          defaultService: modelSettings.activeService,
        );
      });

  ProviderDetails _updatedProviderDetails(
    ModelConfig old, {
    required String? icon,
    required Map<String, ModelReasoning> modelReasoning,
  }) => ProviderDetails(
    name: old.displayName,
    website: old.website,
    protocol: old.protocol,
    models: old.savedModels,
    autoSyncModels: old.autoSyncModels,
    requestAdapters: old.details?.requestAdapters ?? const {},
    modelContextOverrides: old.details?.modelContextOverrides ?? const {},
    modelPurposes: old.details?.modelPurposes ?? const {},
    modelPurposeField: old.details?.modelPurposeField ?? '',
    modelTypeMappings: old.details?.modelTypeMappings ?? const {},
    modelReasoning: modelReasoning,
    speechApi: old.speechApi,
    speechApiKey: old.details?.speechApiKey ?? '',
    modelCatalog: old.details?.modelCatalog ?? const [],
    modelApiNames: old.details?.modelApiNames ?? const {},
    balance: old.details?.balance,
    icon: icon,
  );

  Future<void> saveModelReasoning(
    ModelService service,
    String model,
    ModelReasoning value,
  ) => _serializeModelSettings(() async {
    final account = modelSettings.profile(service);
    final overrides = {...?account.details?.modelReasoning};
    if (value == ModelReasoning.inherit) {
      overrides.remove(model);
    } else {
      overrides[model] = value;
    }
    final details = _updatedProviderDetails(
      account,
      icon: account.icon,
      modelReasoning: overrides,
    );
    await _saveConfig(
      account.copyWith(details: details),
      defaultService: modelSettings.activeService,
    );
  });

  Future<void> saveProviderBalanceConfig(
    ModelService service,
    ProviderBalanceConfig? balance,
  ) => _serializeModelSettings(() async {
    final old = modelSettings.profile(service);
    final details = ProviderDetails(
      name: old.displayName,
      website: old.website,
      protocol: old.protocol,
      models: old.savedModels,
      autoSyncModels: old.autoSyncModels,
      requestAdapters: old.details?.requestAdapters ?? const {},
      modelContextOverrides: old.details?.modelContextOverrides ?? const {},
      modelPurposes: old.details?.modelPurposes ?? const {},
      modelPurposeField: old.details?.modelPurposeField ?? '',
      modelTypeMappings: old.details?.modelTypeMappings ?? const {},
      modelReasoning: old.details?.modelReasoning ?? const {},
      speechApi: old.speechApi,
      speechApiKey: old.details?.speechApiKey ?? '',
      modelCatalog: old.details?.modelCatalog ?? const [],
      modelApiNames: old.details?.modelApiNames ?? const {},
      balance: balance,
      icon: old.details?.icon,
    );
    await _saveConfig(
      old.copyWith(details: details),
      defaultService: modelSettings.activeService,
    );
  });

  Future<void> removeProviderConfiguration(
    ModelService service, {
    required bool delete,
  }) => _serializeModelSettings(() async {
    final old = modelSettings.profile(service);
    if (!delete) {
      await _saveConfig(
        ModelConfig(
          service: service,
          apiKey: '',
          model: old.model,
          baseUrl: old.baseUrl,
          reasoning: old.reasoning,
        ),
        defaultService: modelSettings.activeService,
      );
      return;
    }
    if (modelSettings.activeService == service ||
        modelSettings.modelDefaults.values.any(
          (value) => value.service == service,
        ) ||
        imageGeneration?.service == service) {
      throw StateError('该供应商仍用于默认模型，请先在模型设置中更换供应商');
    }
    final next = ModelSettings(
      activeService: modelSettings.activeService,
      profiles: {...modelSettings.profiles}..remove(service),
      systemPrompt: modelSettings.systemPrompt,
      customInstructions: modelSettings.customInstructions,
      responsePreferences: modelSettings.responsePreferences,
      modelDefaults: modelSettings.modelDefaults,
    );
    final encoded = jsonEncode(next.toJson());
    await _store.database.transaction((txn) async {
      final profiles = await txn.query(
        'ai_profiles',
        columns: ['provider', 'preferences'],
      );
      if (profiles.any(
        (profile) =>
            profile['provider'] == service.name ||
            (jsonDecode(profile['preferences'] as String)
                    as Map)['speech']?['service'] ==
                service.name,
      ))
        throw StateError('还有联系人使用该供应商，请先在联系人的模型设置中更换供应商');
      final runs = await txn.query(
        'agent_runs',
        columns: ['id'],
        where: 'provider = ? AND status = ?',
        whereArgs: [service.name, 'running'],
        limit: 1,
      );
      if (runs.isNotEmpty) throw StateError('该供应商仍有任务执行中，请结束任务后再删除');
      await txn.rawInsert(
        'INSERT INTO app_state(key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value',
        ['model_config_json', encoded],
      );
    });
    modelSettings = next;
    _conversationChanged();
    if (old.usesAccountToken) await BalanceAuthorization(old).disconnect();
  });

  Future<void> addModelProvider({
    required String name,
    required String baseUrl,
    required String apiKey,
    String website = '',
    ProviderProtocol protocol = ProviderProtocol.openaiChatCompletions,
    List<String> models = const [],
    bool autoSyncModels = true,
    String modelPurposeField = '',
    Map<String, ModelPurpose> modelTypeMappings = const {},
    String? icon,
    String model = '',
    SpeechApiConfig? speechApi,
    String speechApiKey = '',
    List<({String id, String name})> modelCatalog = const [],
    Map<String, String> modelApiNames = const {},
  }) => _serializeModelSettings(() async {
    final details = ProviderDetails(
      name: name.trim(),
      website: website.trim(),
      protocol: protocol,
      models: models,
      autoSyncModels: autoSyncModels,
      modelPurposeField: modelPurposeField,
      modelTypeMappings: modelTypeMappings,
      speechApi: speechApi,
      speechApiKey: speechApiKey,
      modelCatalog: modelCatalog,
      modelApiNames: modelApiNames,
      icon: icon,
    );
    validateProviderDetails(details, baseUrl);
    await _saveConfig(
      ModelConfig(
        service: ModelService.create(),
        apiKey: apiKey.trim(),
        model: model,
        baseUrl: baseUrl,
        details: details,
      ),
      defaultService: modelSettings.activeService,
    );
  });

  Map<String, Object?> _providerSummary(ModelConfig config) => {
    'provider': config.service.name,
    'name': config.displayName,
    'website': config.website,
    'models': config.savedModels,
    'autoSyncModels': config.autoSyncModels,
    'modelTypeMappings': {
      for (final e
          in (config.details?.modelTypeMappings ??
                  const <String, ModelPurpose>{})
              .entries)
        e.key: e.value.name,
    },
    'modelPurposes': {
      for (final e
          in (config.details?.modelPurposes ??
                  const <String, Set<ModelPurpose>>{})
              .entries)
        e.key: e.value.map((v) => v.name).toList(),
    },
    'baseUrl': config.baseUrl,
    'model': config.model,
    'configured': config.isConfigured,
    'protocol': config.protocol.name,
    'modelPurposeField': config.details?.modelPurposeField ?? '',
    'icon': config.icon == null
        ? 'default'
        : config.icon!.startsWith('file:')
        ? 'customImage'
        : config.icon,
    'balance': config.balanceConfig?.toJson(),
    'rechargeUrl': config.rechargeUrl,
  };

  Future<Map<String, Object?>> _configureProvider(
    String operation,
    Map<String, Object?> args,
    ValueNotifier<bool> cancelled,
  ) async {
    if (operation == 'listModelProviders') {
      return {
        'detailTargets': [
          for (final config in modelSettings.profiles.values)
            ToolDetailTarget(
              type: ToolDetailType.provider,
              id: config.service.name,
              name: config.displayName,
            ).toJson(),
        ],
        'providers': modelSettings.profiles.values
            .map(_providerSummary)
            .toList(),
      };
    }
    if (operation == 'configureModelProvider') {
      final name = (args['name'] as String).trim();
      final url = (args['baseUrl'] as String).trim();
      late ModelConfig saved;
      await _serializeModelSettings(() async {
        if (cancelled.value) throw StateError('操作已取消');
        final service = args['provider'] != null
            ? ModelService.byName(args['provider'] as String)
            : modelSettings.profiles.values
                      .where(
                        (p) =>
                            p.protocol.supportsChatModels &&
                            p.displayName.toLowerCase() == name.toLowerCase(),
                      )
                      .firstOrNull
                      ?.service ??
                  ModelService.create();
        final old = args['provider'] != null
            ? modelSettings.profile(service)
            : modelSettings.profiles[service];
        final details = ProviderDetails(
          requestAdapters: old?.details?.requestAdapters ?? const {},
          modelPurposes: args['modelPurposes'] == null
              ? old?.details?.modelPurposes ?? const {}
              : {
                  for (final e in (args['modelPurposes'] as Map).entries)
                    e.key as String: {
                      for (final v in e.value as List)
                        ModelPurpose.values.byName(v as String),
                    },
                },
          modelTypeMappings: args['modelTypeMappings'] == null
              ? old?.details?.modelTypeMappings ?? const {}
              : {
                  for (final e in (args['modelTypeMappings'] as Map).entries)
                    e.key as String: ModelPurpose.values.byName(
                      e.value as String,
                    ),
                },
          modelPurposeField:
              (args['modelPurposeField'] as String? ??
                      old?.details?.modelPurposeField ??
                      '')
                  .trim(),
          modelReasoning: old?.details?.modelReasoning ?? const {},
          modelContextOverrides:
              old?.details?.modelContextOverrides ?? const {},
          speechApi: old?.speechApi,
          speechApiKey: old?.details?.speechApiKey ?? '',
          modelCatalog: old?.details?.modelCatalog ?? const [],
          modelApiNames: old?.details?.modelApiNames ?? const {},
          balance: old?.details?.balance,
          icon: old?.details?.icon,
          name: name,
          website: (args['website'] as String? ?? old?.website ?? '').trim(),
          protocol: ProviderProtocol.values.byName(args['protocol'] as String),
          autoSyncModels:
              args['autoSyncModels'] as bool? ?? old?.autoSyncModels ?? true,
          models: args['models'] == null
              ? old?.savedModels ?? const []
              : List<String>.from(args['models'] as List),
        );
        if (!details.protocol.supportsChatModels) {
          throw ArgumentError('该协议不提供聊天模型');
        }
        validateProviderDetails(details, url);
        saved = ModelConfig(
          service: service,
          apiKey: old?.baseUrl == url ? old!.apiKey : '',
          model: (args['model'] as String).trim(),
          baseUrl: url,
          reasoning: old?.reasoning ?? ModelReasoning.automatic,
          details: details,
        );
        await _saveConfig(saved, defaultService: modelSettings.activeService);
      });
      return {..._providerSummary(saved), 'saved': true};
    }
    if (operation == 'configureProviderBalance') {
      final service = ModelService.byName(args['provider'] as String);
      final balance = args['balance'] == null
          ? null
          : ProviderBalanceConfig.fromJson(
              Map<String, dynamic>.from(args['balance'] as Map),
            );
      if (cancelled.value) throw StateError('操作已取消');
      await saveProviderBalanceConfig(service, balance);
      return {
        ..._providerSummary(modelSettings.profile(service)),
        'saved': true,
      };
    }
    if (operation == 'configureProviderIcon') {
      final service = ModelService.byName(args['provider'] as String);
      if (cancelled.value) throw StateError('操作已取消');
      final source = args['imagePath'] as String?;
      final icon = source == null
          ? null
          : 'file:${await ProviderIconStore.import(source)}';
      await saveProviderIcon(service, icon);
      return {
        ..._providerSummary(modelSettings.profile(service)),
        'saved': true,
      };
    }
    final service = ModelService.byName(args['provider'] as String);
    final config = modelSettings.profile(service);
    if (!config.protocol.supportsChatModels) {
      throw ArgumentError('该协议不提供聊天模型');
    }
    if (operation == 'requestModelProviderKey') {
      final navigate = openAppPage;
      if (navigate == null) throw StateError('请先回到 Aurai 再填写密钥');
      final request = <String, Object?>{
        'page': 'providerKey',
        'service': service.name,
        'baseUrl': config.baseUrl,
        'cancelled': cancelled,
        'saved': false,
      };
      await navigate(request);
      return {
        'provider': service.name,
        'saved': request['saved'],
        'cancelled': request['saved'] != true,
      };
    }
    if (!config.isConfigured)
      throw StateError('请先使用 requestModelProviderKey 请用户填写密钥');
    if (operation == 'listProviderModels') {
      final catalog = ModelCatalog();
      try {
        final models = await catalog.loadFor(config, textOnly: true);
        return {
          'provider': service.name,
          'models': models,
          'modelPurposes': {
            for (final model in models)
              if (modelPurposesFor(config, model).isNotEmpty)
                model: [
                  for (final purpose in modelPurposesFor(config, model))
                    purpose.name,
                ],
          },
          'chatVerified': false,
        };
      } finally {
        catalog.close();
      }
    }
    if (operation == 'checkModelProvider')
      return checkProviderConnection(config, args['model'] as String);
    throw ArgumentError('不支持的供应商操作');
  }

  Future<void> saveProviderKey(
    ModelService service,
    String baseUrl,
    String key,
    ValueNotifier<bool> cancelled,
  ) => _serializeModelSettings(() async {
    if (cancelled.value) throw StateError('操作已取消');
    final old = modelSettings.profile(service);
    if (old.baseUrl != baseUrl) throw StateError('供应商地址已修改，请重新打开密钥填写弹框');
    if (key.trim().isEmpty) throw ArgumentError('请输入 API 密钥');
    await _saveConfig(
      ModelConfig(
        service: service,
        apiKey: key.trim(),
        baseUrl: old.baseUrl,
        model: old.model,
        reasoning: old.reasoning,
        details: old.details,
      ),
      defaultService: modelSettings.activeService,
    );
  });
}
