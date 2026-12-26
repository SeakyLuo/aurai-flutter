part of 'chat_controller.dart';

class UsedModelSelection {
  const UsedModelSelection({required this.model, required this.impact});

  final DefaultModelSelection model;
  final ModelReplacementImpact impact;
}

class ModelReplacementTarget {
  const ModelReplacementTarget({
    required this.model,
    required this.supportedPurposes,
    required this.supportsText,
    this.imageGeneration,
  });

  final DefaultModelSelection model;
  final Set<ModelPurpose> supportedPurposes;
  final bool supportsText;
  final ImageGenerationModel? imageGeneration;
}

class ModelReplacementImpact {
  const ModelReplacementImpact({required this.aiCount, required this.purposes});

  final int aiCount;
  final Set<ModelPurpose> purposes;
  bool get hasChanges => aiCount > 0 || purposes.isNotEmpty;
}

extension ModelConfigActions on ChatController {
  Future<T> _serializeModelSettings<T>(Future<T> Function() operation) {
    final result = _modelSettingsWrite.then((_) async {
      final value = await operation();
      MemoryEvents.wakeQueue();
      return value;
    });
    _modelSettingsWrite = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    return result;
  }

  Future<void> reorderModelProviders(
    List<ModelService> order,
  ) => _serializeModelSettings(() async {
    final next = ModelSettings(
      activeService: modelSettings.activeService,
      profiles: {
        for (final service in order) service: modelSettings.profile(service),
      },
      systemPrompt: modelSettings.systemPrompt,
      customInstructions: modelSettings.customInstructions,
      responsePreferences: modelSettings.responsePreferences,
      modelDefaults: modelSettings.modelDefaults,
    );
    final encoded = jsonEncode(next.toJson());
    await _store.database.rawInsert(
      'INSERT INTO app_state(key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value',
      ['model_config_json', encoded],
    );
    modelSettings = next;
    _conversationChanged();
  });

  Future<void> saveDefaultModel(
    ModelPurpose purpose,
    DefaultModelSelection selection,
  ) => _serializeModelSettings(() => _saveDefaultModel(purpose, selection));

  Future<void> saveConfig(
    ModelConfig newConfig, {
    String? senderId,
    List<ModelConfig> profiles = const [],
    required ModelService defaultService,
  }) => _serializeModelSettings(
    () => _saveConfig(
      newConfig,
      senderId: senderId,
      profiles: profiles,
      defaultService: defaultService,
    ),
  );

  Future<List<UsedModelSelection>> usedModels(ModelPurpose purpose) async {
    final rows = purpose == ModelPurpose.text
        ? await _store.database.query(
            'ai_profiles',
            columns: ['provider', 'model', 'COUNT(*) AS count'],
            where: 'provider IS NOT NULL',
            groupBy: 'provider, model',
          )
        : const <Map<String, Object?>>[];
    final selections = <String, DefaultModelSelection>{};
    final aiCounts = <String, int>{};
    String key(ModelService service, String model) => '${service.name}\n$model';
    void add(
      ModelService service,
      String model, {
      required String name,
      int aiCount = 0,
    }) {
      final id = key(service, model);
      selections[id] = DefaultModelSelection(
        service: service,
        model: model,
        name: name,
      );
      aiCounts[id] = (aiCounts[id] ?? 0) + aiCount;
    }

    for (final row in rows) {
      add(
        ModelService.byName(row['provider']! as String),
        row['model']! as String,
        name: modelDisplayName(row['model']! as String),
        aiCount: row['count']! as int,
      );
    }
    final result = [
      for (final entry in selections.entries)
        UsedModelSelection(
          model: entry.value,
          impact: ModelReplacementImpact(
            aiCount: aiCounts[entry.key] ?? 0,
            purposes: const {},
          ),
        ),
    ];
    result.sort((a, b) {
      final provider = modelSettings
          .profile(a.model.service)
          .displayName
          .compareTo(modelSettings.profile(b.model.service).displayName);
      return provider != 0 ? provider : a.model.name.compareTo(b.model.name);
    });
    return result;
  }

  Future<ModelReplacementImpact> modelReplacementImpact({
    required ModelPurpose purpose,
    DefaultModelSelection? from,
    DefaultModelSelection? to,
  }) async {
    if (to != null && _sameModelSelection(from, to)) {
      return const ModelReplacementImpact(aiCount: 0, purposes: {});
    }
    final aiRows = purpose == ModelPurpose.text
        ? await _store.database.query(
            'ai_profiles',
            columns: ['COUNT(*) AS count'],
            where: from == null
                ? to == null
                      ? 'provider IS NOT NULL'
                      : 'provider IS NOT NULL AND (provider != ? OR model != ?)'
                : 'provider = ? AND model = ?',
            whereArgs: from == null
                ? to == null
                      ? null
                      : [to.service.name, to.model]
                : [from.service.name, from.model],
          )
        : const <Map<String, Object?>>[];
    final aiCount = purpose == ModelPurpose.text
        ? aiRows.single['count']! as int
        : 0;
    return ModelReplacementImpact(aiCount: aiCount, purposes: const {});
  }

  Future<ModelReplacementImpact> replaceModels({
    required ModelPurpose purpose,
    DefaultModelSelection? from,
    required ModelReplacementTarget to,
  }) => _serializeModelSettings(() async {
    if (_sameModelSelection(from, to.model)) throw StateError('新旧模型不能相同');
    final targetAccount = modelSettings.profile(to.model.service);
    if (!targetAccount.isConfigured) throw StateError('请先配置新模型的供应商');
    final impact = await modelReplacementImpact(
      purpose: purpose,
      from: from,
      to: to.model,
    );
    if (!impact.hasChanges) throw StateError('当前没有联系人使用该模型');
    if (impact.aiCount > 0 && !to.supportsText) throw StateError('新模型不支持文字回复');
    final unsupported = impact.purposes.difference(to.supportedPurposes);
    if (unsupported.isNotEmpty)
      throw StateError(
        '新模型不支持${unsupported.first.label.replaceFirst('模型', '')}',
      );

    final defaults = {...modelSettings.modelDefaults};
    for (final purpose in impact.purposes) {
      if (purpose != ModelPurpose.imageGeneration) defaults[purpose] = to.model;
    }
    final nextSettings = ModelSettings(
      activeService: impact.purposes.contains(ModelPurpose.text)
          ? to.model.service
          : modelSettings.activeService,
      profiles: modelSettings.profiles,
      systemPrompt: modelSettings.systemPrompt,
      customInstructions: modelSettings.customInstructions,
      responsePreferences: modelSettings.responsePreferences,
      modelDefaults: defaults,
    );
    final encoded = jsonEncode(nextSettings.toJson());
    final nextImageGeneration =
        impact.purposes.contains(ModelPurpose.imageGeneration)
        ? ImageGenerationConfig(
            service: to.model.service,
            model: to.imageGeneration!,
          )
        : imageGeneration;
    final now = DateTime.now().microsecondsSinceEpoch;
    final affected = await _store.database.transaction((txn) async {
      final rows = purpose == ModelPurpose.text
          ? await txn.query(
              'ai_profiles',
              columns: ['sender_id', 'preferences'],
              where: from == null
                  ? 'provider IS NOT NULL AND (provider != ? OR model != ?)'
                  : 'provider = ? AND model = ?',
              whereArgs: from == null
                  ? [to.model.service.name, to.model.model]
                  : [from.service.name, from.model],
            )
          : const <Map<String, Object?>>[];
      if (purpose == ModelPurpose.text) {
        await txn.update(
          'ai_profiles',
          {
            'provider': to.model.service.name,
            'model': to.model.model,
            'base_url': targetAccount.baseUrl,
            'updated_at': now,
          },
          where: from == null
              ? 'provider IS NOT NULL AND (provider != ? OR model != ?)'
              : 'provider = ? AND model = ?',
          whereArgs: from == null
              ? [to.model.service.name, to.model.model]
              : [from.service.name, from.model],
        );
      }
      if (impact.purposes.any(
        (purpose) => purpose != ModelPurpose.imageGeneration,
      )) {
        await txn.rawInsert(
          'INSERT INTO app_state(key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value',
          ['model_config_json', encoded],
        );
      }
      if (impact.purposes.contains(ModelPurpose.imageGeneration)) {
        await txn.rawInsert(
          'INSERT INTO app_state(key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value',
          ['image_generation', jsonEncode(nextImageGeneration!.toJson())],
        );
      }
      return rows;
    });

    modelSettings = nextSettings;
    imageGeneration = nextImageGeneration;
    final targetSelection = AiModelSelection(
      provider: to.model.service,
      model: to.model.model,
      baseUrl: targetAccount.baseUrl,
    );
    final affectedIds = {
      for (final row in affected) row['sender_id']! as String,
    };
    final reasoningById = {
      for (final row in affected)
        row['sender_id']! as String: AiPreferences.fromJson(
          jsonDecode(row['preferences']! as String) as Map<String, dynamic>,
        ).reasoning,
    };
    if (_activeAi case final active?
        when affectedIds.contains(active.sender.id)) {
      _activeAi = active.copyWith(modelSelection: targetSelection);
    }
    for (final state in {_execution, ..._executions.sessions.values}) {
      for (final id in state.groupReplies.keys.toList()) {
        if (!affectedIds.contains(id)) continue;
        final profile = state.groupReplies[id]!.profile.copyWith(
          modelSelection: targetSelection,
        );
        state.groupReplies[id] = _groupReplyContext(profile);
      }
    }
    for (final store in [memory, ..._aiMemories.values]) {
      final reasoning = reasoningById[store.ownerId];
      if (reasoning == null) continue;
      store.modelConfig = () => ModelConfig(
        service: to.model.service,
        apiKey: targetAccount.apiKey,
        model: to.model.model,
        baseUrl: targetAccount.baseUrl,
        details: targetAccount.details,
        reasoning: reasoning == ModelReasoning.inherit
            ? targetAccount.reasoningFor(to.model.model)
            : reasoning,
      );
    }
    final defaultConfig = nextSettings.activeConfig;
    groupStore.defaultSelection = AiModelSelection(
      provider: defaultConfig.service,
      model: defaultConfig.model,
      baseUrl: defaultConfig.baseUrl,
    );
    _conversationChanged();
    return impact;
  });

  bool _sameModelSelection(
    DefaultModelSelection? first,
    DefaultModelSelection second,
  ) =>
      first != null &&
      first.service == second.service &&
      first.model == second.model;

  Future<void> _saveDefaultModel(
    ModelPurpose purpose,
    DefaultModelSelection selection,
  ) async {
    final account = modelSettings.profile(selection.service);
    final protocol = account.protocol;
    if (!account.supportedModelPurposes.contains(purpose)) {
      throw ArgumentError('该供应商不提供此类模型');
    }
    if (!protocol.supportsChatModels &&
        purpose != ModelPurpose.speechSynthesis &&
        purpose != ModelPurpose.decision &&
        (!account.modelCatalog.any((model) => model.id == selection.model) ||
            (!account.autoSyncModels &&
                !account.savedModels.contains(selection.model)))) {
      throw ArgumentError('请选择该供应商的可用模型');
    }
    if ((purpose == ModelPurpose.realtimeCall ||
            purpose == ModelPurpose.speechSynthesis ||
            purpose == ModelPurpose.decision) &&
        (!(purpose == ModelPurpose.realtimeCall
                ? supportsCall(account, selection.model)
                : modelPurposesFor(
                    account,
                    selection.model,
                  ).contains(purpose)) ||
            (!account.autoSyncModels &&
                !account.savedModels.contains(selection.model)))) {
      throw ArgumentError('请选择该供应商对应用途的可用模型');
    }
    final next = ModelSettings(
      activeService: purpose == ModelPurpose.text
          ? selection.service
          : modelSettings.activeService,
      profiles: modelSettings.profiles,
      systemPrompt: modelSettings.systemPrompt,
      customInstructions: modelSettings.customInstructions,
      responsePreferences: modelSettings.responsePreferences,
      modelDefaults: {...modelSettings.modelDefaults, purpose: selection},
    );
    final encoded = jsonEncode(next.toJson());
    await _store.database.rawInsert(
      'INSERT INTO app_state(key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value',
      ['model_config_json', encoded],
    );
    modelSettings = next;
    final config = next.activeConfig;
    groupStore.defaultSelection = AiModelSelection(
      provider: config.service,
      model: config.model,
      baseUrl: config.baseUrl,
    );
    _conversationChanged();
  }

  Future<void> _saveConfig(
    ModelConfig newConfig, {
    String? senderId,
    List<ModelConfig> profiles = const [],
    required ModelService defaultService,
  }) async {
    newConfig = newConfig.copyWith(
      details:
          newConfig.details ??
          modelSettings.profiles[newConfig.service]?.details,
    );
    if (newConfig.details != null) {
      validateProviderDetails(newConfig.details!, newConfig.baseUrl);
      if (modelSettings.profiles.values.any(
        (other) =>
            other.service != newConfig.service &&
            other.displayName.toLowerCase() ==
                newConfig.displayName.toLowerCase(),
      )) {
        throw ArgumentError('该供应商名称已存在');
      }
    }
    final nextSettings = ModelSettings(
      activeService: defaultService,
      profiles: {
        ...modelSettings.profiles,
        for (final config in profiles) config.service: config,
        newConfig.service: newConfig,
      },
      systemPrompt: modelSettings.systemPrompt,
      customInstructions: modelSettings.customInstructions,
      responsePreferences: modelSettings.responsePreferences,
      modelDefaults: modelSettings.modelDefaults,
    );
    final encoded = jsonEncode(nextSettings.toJson());
    final updatedAi = await _store.database.transaction((txn) async {
      AiProfile? updated;
      if (senderId != null) {
        final profiles = await txn.query(
          'ai_profiles',
          where: 'sender_id = ?',
          whereArgs: [senderId],
        );
        if (profiles.isEmpty) throw StateError('联系人已不存在');
        final senders = await txn.query(
          'message_senders',
          where: 'id = ?',
          whereArgs: [senderId],
        );
        final old = AiProfile.fromRows(
          MessageSender.fromRow(senders.single),
          profiles.single,
        );
        updated = old.copyWith(
          modelSelection: AiModelSelection(
            provider: newConfig.service,
            model: newConfig.model,
            baseUrl: newConfig.baseUrl,
          ),
        );
        await txn.update(
          'ai_profiles',
          {
            'provider': newConfig.service.name,
            'model': newConfig.model,
            'base_url': newConfig.baseUrl,
            'updated_at': updated.updatedAt.microsecondsSinceEpoch,
          },
          where: 'sender_id = ?',
          whereArgs: [senderId],
        );
      }
      await txn.rawInsert(
        'INSERT INTO app_state(key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value',
        ['model_config_json', encoded],
      );
      return updated;
    });
    final previous = modelSettings;
    modelSettings = nextSettings;
    final defaultConfig = nextSettings.activeConfig;
    groupStore.defaultSelection = AiModelSelection(
      provider: defaultConfig.service,
      model: defaultConfig.model,
      baseUrl: defaultConfig.baseUrl,
    );
    if (updatedAi != null) _applySavedAi(updatedAi);
    _refreshGroupModelConfigs();
    _conversationChanged();
    await Future.wait([
      for (final old in previous.profiles.values)
        if (old.usesAccountToken &&
            !BalanceAuthorization(
              old,
            ).matches(nextSettings.profile(old.service)))
          BalanceAuthorization(old).disconnect(),
    ]);
  }
}
