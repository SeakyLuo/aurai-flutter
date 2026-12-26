import 'package:flutter/material.dart';

import '../../app/glass_notice.dart';
import '../../domain/error_message.dart';
import '../../domain/image_generation_config.dart';
import '../../domain/model_provider.dart';
import '../../domain/music_model_selection.dart';
import '../../providers/image_generation_client.dart';
import '../../providers/model_catalog.dart';
import '../../providers/model_purpose_catalog.dart';
import '../../providers/openrouter_models.dart';
import 'chat_controller.dart';
import 'model_choice_sheet.dart';
import '../../providers/model_reasoning_options.dart';
import 'model_reasoning_field.dart';
import 'model_replacement_page.dart';
import 'model_provider_icon.dart';
import 'model_settings_sheet.dart';
import 'call_model_choice.dart';
import 'parallel_voice_setting.dart';
import 'settings_appearance.dart';
import 'settings_icon.dart';

class DefaultModelsPage extends StatefulWidget {
  const DefaultModelsPage({super.key, required this.controller});

  final ChatController controller;

  @override
  State<DefaultModelsPage> createState() => _DefaultModelsPageState();
}

class _DefaultModelsPageState extends State<DefaultModelsPage> {
  ModelPurpose? _loading;
  ModelCatalog? _catalog;
  ImageGenerationClient? _imageClient;

  @override
  void dispose() {
    _catalog?.close();
    _imageClient?.close();
    super.dispose();
  }

  void _notice(String message, {ToastKind kind = ToastKind.info}) =>
      ScaffoldMessenger.of(
        context,
      ).showToast(SnackBar(content: Text(message)), kind: kind);

  Future<void> _providers() => ModelSettingsSheet.show(
    context,
    controller: widget.controller,
    continueAfterSave: false,
    accountOnly: true,
  );

  Future<void> _replaceModels(ModelPurpose purpose) async {
    final result = await Navigator.push<ModelReplacementImpact>(
      context,
      MaterialPageRoute(
        builder: (_) => ModelReplacementPage(
          controller: widget.controller,
          purpose: purpose,
        ),
      ),
    );
    if (!mounted || result == null) return;
    setState(() {});
    final summary = [
      if (result.aiCount > 0) '${result.aiCount} 位联系人',
      for (final affected in ModelPurpose.values)
        if (result.purposes.contains(affected)) affected.label,
    ].join('、');
    _notice('已更换$summary', kind: ToastKind.success);
  }

  Future<void> _select(ModelPurpose purpose) async {
    if (purpose == ModelPurpose.realtimeCall) {
      await chooseCallModel(context, widget.controller);
      if (mounted) setState(() {});
      return;
    }
    final service = _currentService(purpose);
    final account = service == null
        ? null
        : widget.controller.modelSettings.profile(service);
    if (service == null ||
        !_accounts(purpose).any((account) => account.service == service) ||
        (purpose == ModelPurpose.speechSynthesis
            ? !account!.isSpeechConfigured
            : !account!.isConfigured)) {
      await _selectProvider(purpose);
      return;
    }
    if (purpose == ModelPurpose.imageGeneration) {
      await _selectImageModel(service);
    } else {
      await _selectGeneralModel(purpose, service);
    }
  }

  ModelService? _currentService(ModelPurpose purpose) => switch (purpose) {
    ModelPurpose.imageGeneration => widget.controller.imageGeneration?.service,
    ModelPurpose.text =>
      widget.controller.modelSettings.modelDefaults[purpose]?.service ??
          widget.controller.modelSettings.activeService,
    ModelPurpose.audioInput ||
    ModelPurpose.realtimeCall ||
    ModelPurpose.decision ||
    ModelPurpose.speechSynthesis ||
    ModelPurpose.videoGeneration =>
      widget.controller.modelSettings.modelDefaults[purpose]?.service,
    ModelPurpose.musicGeneration =>
      widget.controller.modelSettings.modelDefaults[purpose]?.service ??
          widget
              .controller
              .modelSettings
              .firstAvailableMusicModel
              ?.config
              .service,
  };

  List<ModelConfig> _accounts(ModelPurpose purpose) => widget
      .controller
      .modelSettings
      .profiles
      .values
      .where(
        (profile) =>
            (purpose == ModelPurpose.speechSynthesis
                ? profile.isSpeechConfigured
                : profile.isConfigured) &&
            switch (purpose) {
              ModelPurpose.imageGeneration =>
                profile.service.supportsImageGeneration,
              ModelPurpose.videoGeneration =>
                profile.protocol.supportsChatModels,
              ModelPurpose.text => profile.protocol.supportsChatModels,
              ModelPurpose.audioInput ||
              ModelPurpose.realtimeCall ||
              ModelPurpose.decision ||
              ModelPurpose.musicGeneration ||
              ModelPurpose.speechSynthesis =>
                profile.supportedModelPurposes.contains(purpose),
            } &&
            _hasModels(profile, purpose),
      )
      .toList();

  bool _hasModels(ModelConfig account, ModelPurpose purpose) {
    final models = {
      ...account.savedModels,
      if (account.autoSyncModels) ...[
        ...account.modelCatalog.map((model) => model.id),
        ...DetectedModelPurposes.modelIds(account.baseUrl),
        ...account.service.staticImageModelIds,
      ],
    };
    return models.any(
      (model) => modelPurposesFor(account, model).contains(purpose),
    );
  }

  Future<void> _selectProvider(ModelPurpose purpose) async {
    if (purpose == ModelPurpose.realtimeCall) {
      await chooseCallModel(context, widget.controller, changeProvider: true);
      if (mounted) setState(() {});
      return;
    }
    var accounts = _accounts(purpose);
    if (accounts.isEmpty) {
      await _providers();
      if (!mounted) return;
      accounts = _accounts(purpose);
      if (accounts.isEmpty) return;
    }
    final service = await showProviderChoiceSheet(
      context,
      profiles: widget.controller.modelSettings.profiles,
      title: '选择供应商',
      selected: _currentService(purpose),
      choices: [
        for (final account in accounts)
          (value: account.service, label: account.displayName),
      ],
    );
    if (!mounted || service == null) return;
    if (purpose == ModelPurpose.imageGeneration) {
      await _selectImageModel(service);
    } else {
      await _selectGeneralModel(purpose, service);
    }
  }

  Future<void> _selectGeneralModel(
    ModelPurpose purpose,
    ModelService service,
  ) async {
    final account = widget.controller.modelSettings.profile(service);
    setState(() => _loading = purpose);
    try {
      final catalog = ModelCatalog();
      _catalog = catalog;
      final models =
          purpose == ModelPurpose.speechSynthesis ||
              purpose == ModelPurpose.decision
          ? {
                  ...account.modelCatalog.map((model) => model.id),
                  ...account.savedModels,
                  if (purpose == ModelPurpose.decision &&
                      account.autoSyncModels &&
                      account.protocol.supportsChatModels)
                    ...await catalog.loadFor(account),
                  ...?account.details?.modelPurposes.keys,
                }
                .where(
                  (id) =>
                      modelPurposesFor(account, id).contains(purpose) &&
                      (account.autoSyncModels ||
                          account.savedModels.contains(id)),
                )
                .toList()
          : !account.autoSyncModels
          ? account.savedModels
          : await catalog.loadFor(
              account,
              textOnly: purpose == ModelPurpose.text,
            );
      final choices = <DefaultModelSelection>[];
      for (final model in models) {
        final purposes = modelPurposesFor(account, model);
        if (purposes.isNotEmpty && !purposes.contains(purpose)) continue;
        final info = service.usesOpenRouterCatalog
            ? OpenRouterModels.lookup(account.baseUrl, model)
            : null;
        final eligible = switch (purpose) {
          ModelPurpose.text => info?.supportsText ?? true,
          ModelPurpose.videoGeneration =>
            info?.outputModalities.contains('video') ?? true,
          ModelPurpose.imageGeneration => false,
          ModelPurpose.audioInput ||
          ModelPurpose.realtimeCall ||
          ModelPurpose.decision ||
          ModelPurpose.musicGeneration ||
          ModelPurpose.speechSynthesis =>
            account.supportedModelPurposes.contains(purpose),
        };
        if (eligible) {
          choices.add(
            DefaultModelSelection(
              service: service,
              model: model,
              name: account.displayModel(model, catalogName: info?.name),
            ),
          );
        }
      }
      if (!mounted) return;
      if (choices.isEmpty) {
        throw StateError(
          '没有可用于${purpose.label.replaceFirst('模型', '')}的模型，请到供应商的模型管理中设置用途',
        );
      }
      final currentModel =
          widget.controller.modelSettings.modelDefaults[purpose]?.model ??
          (purpose == ModelPurpose.text
              ? widget.controller.modelSettings.activeConfig.model
              : purpose == ModelPurpose.musicGeneration
              ? widget.controller.modelSettings.firstAvailableMusicModel?.model
              : null);
      final choice = await showModelOptionsSheet(
        context,
        title: purpose.label,
        selected: currentModel,
        choices: [
          for (final choice in choices)
            (value: choice.model, label: choice.name),
        ],
      );
      if (!mounted || choice == null) return;
      await widget.controller.saveDefaultModel(
        purpose,
        choices.firstWhere((item) => item.model == choice),
      );
      if (mounted) setState(() {});
    } on Object catch (error) {
      if (mounted) _notice(errorMessage(error), kind: ToastKind.error);
    } finally {
      _catalog?.close();
      _catalog = null;
      if (mounted) setState(() => _loading = null);
    }
  }

  Future<void> _selectImageModel(ModelService service) async {
    setState(() => _loading = ModelPurpose.imageGeneration);
    final client = ImageGenerationClient();
    _imageClient = client;
    try {
      final account = widget.controller.modelSettings.profile(service);
      final models = [
        for (final model in await client.models(account))
          if (modelPurposesFor(account, model.id).isEmpty ||
              modelPurposesFor(
                account,
                model.id,
              ).contains(ModelPurpose.imageGeneration))
            model,
      ];
      if (!mounted) return;
      if (models.isEmpty) {
        throw StateError('没有可用的图片生成模型，请到供应商的模型管理中设置用途');
      }
      final selected = await showModelOptionsSheet(
        context,
        title: ModelPurpose.imageGeneration.label,
        selected: widget.controller.imageGeneration?.service == service
            ? widget.controller.imageGeneration?.model.id
            : null,
        choices: [
          for (final model in models) (value: model.id, label: model.name),
        ],
      );
      if (!mounted || selected == null) return;
      await widget.controller.saveImageGeneration(
        ImageGenerationConfig(
          service: service,
          model: models.firstWhere((model) => model.id == selected),
        ),
      );
      if (mounted) setState(() {});
    } on Object catch (error) {
      if (mounted) _notice(errorMessage(error), kind: ToastKind.error);
    } finally {
      client.close();
      _imageClient = null;
      if (mounted) setState(() => _loading = null);
    }
  }

  String _subtitle(ModelPurpose purpose) {
    if (purpose == ModelPurpose.realtimeCall) {
      final model = realtimeConfig(widget.controller.modelSettings);
      return model == null ? '未设置' : callModelLabel(model, model.model);
    }
    final settings = widget.controller.modelSettings;
    if (purpose == ModelPurpose.imageGeneration) {
      final selected = widget.controller.imageGeneration;
      return selected == null
          ? '未设置'
          : settings
                .profile(selected.service)
                .displayModel(
                  selected.model.id,
                  catalogName: selected.model.name,
                );
    }
    final selected = settings.modelDefaults[purpose];
    if (selected != null) {
      return (purpose == ModelPurpose.speechSynthesis
              ? settings.profile(selected.service).isSpeechConfigured
              : settings.profile(selected.service).isConfigured)
          ? settings
                .profile(selected.service)
                .displayModel(selected.model, catalogName: selected.name)
          : '未设置';
    }
    if (purpose == ModelPurpose.text) {
      final config = settings.activeConfig;
      return config.isConfigured ? config.displayModel(config.model) : '未设置';
    }
    if (purpose == ModelPurpose.musicGeneration) {
      final selection = settings.firstAvailableMusicModel;
      return selection == null
          ? '未设置'
          : selection.config.displayModel(selection.model);
    }
    return '未设置';
  }

  bool _hasSelection(ModelPurpose purpose) {
    if (purpose == ModelPurpose.realtimeCall)
      return realtimeConfig(widget.controller.modelSettings) != null;
    if (purpose == ModelPurpose.imageGeneration) {
      return widget.controller.imageGeneration != null;
    }
    final settings = widget.controller.modelSettings;
    final selected = settings.modelDefaults[purpose];
    if (selected != null) {
      return (purpose == ModelPurpose.speechSynthesis
          ? settings.profile(selected.service).isSpeechConfigured
          : settings.profile(selected.service).isConfigured);
    }
    if (purpose == ModelPurpose.musicGeneration) {
      return settings.firstAvailableMusicModel != null;
    }
    return purpose == ModelPurpose.text && settings.activeConfig.isConfigured;
  }

  Widget _textReasoning() {
    final settings = widget.controller.modelSettings;
    final active = settings.activeConfig;
    final account = settings.profile(active.service);
    return ModelReasoningField(
      choices: ReasoningOptions.forConfig(active),
      value:
          account.details?.modelReasoning[active.model] ??
          ModelReasoning.inherit,
      inheritedValue: account.reasoning,
      description: '使用此模型的联系人会沿用该设置，已单独设置的联系人除外。',
      onChanged: _loading != null
          ? null
          : (value) async {
              setState(() => _loading = ModelPurpose.text);
              try {
                await widget.controller.saveModelReasoning(
                  active.service,
                  active.model,
                  value,
                );
              } on Object catch (error) {
                if (mounted)
                  _notice(errorMessage(error), kind: ToastKind.error);
              } finally {
                if (mounted) setState(() => _loading = null);
              }
            },
    );
  }

  String _sectionTitle(ModelPurpose purpose) => switch (purpose) {
    ModelPurpose.text => '默认文本模型',
    ModelPurpose.decision => '默认决策模型',
    ModelPurpose.imageGeneration => '默认图片生成模型',
    ModelPurpose.videoGeneration => '默认视频生成模型',
    ModelPurpose.musicGeneration => '默认音乐生成模型',
    ModelPurpose.speechSynthesis => '默认语音合成模型',
    ModelPurpose.audioInput => '原生音频输入',
    ModelPurpose.realtimeCall => '默认实时通话模型',
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    extendBodyBehindAppBar: true,
    appBar: SettingsAppBar(title: '默认模型', onBack: () => Navigator.pop(context)),
    body: SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              settingsHeaderHeight(context) + 8,
              16,
              32,
            ),
            children: [
              for (final purpose in ModelPurpose.values.where(
                (p) => p != ModelPurpose.audioInput,
              )) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 4, 8, 2),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _sectionTitle(purpose),
                          style: TextStyle(
                            fontSize: 15,
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      if (purpose == ModelPurpose.text)
                        TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(0, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: _loading == null
                              ? () => _replaceModels(purpose)
                              : null,
                          child: const Text('批量修改'),
                        ),
                    ],
                  ),
                ),
                Material(
                  color: settingsFieldColor(context),
                  borderRadius: BorderRadius.circular(24),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    contentPadding: const EdgeInsetsDirectional.fromSTEB(
                      18,
                      10,
                      12,
                      10,
                    ),
                    leading: _hasSelection(purpose)
                        ? _providerButton(purpose)
                        : null,
                    title: Text(
                      _subtitle(purpose),
                      style: _hasSelection(purpose)
                          ? null
                          : TextStyle(
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                    ),
                    trailing: const SettingsIcon(
                      type: SettingsIconType.chevron,
                    ),
                    onTap: _loading == null ? () => _select(purpose) : null,
                  ),
                ),
                if (purpose == ModelPurpose.text && _hasSelection(purpose))
                  _textReasoning(),
                if (purpose == ModelPurpose.realtimeCall)
                  if (realtimeConfig(widget.controller.modelSettings)
                      case final model?)
                    if (supportsParallelVoice(model))
                      ParallelVoiceSetting(
                        key: ValueKey((
                          model.service,
                          model.baseUrl,
                          model.model,
                        )),
                        model: model,
                        controller: widget.controller,
                      ),
                const SizedBox(height: 14),
              ],
            ],
          ),
        ),
      ),
    ),
  );

  Widget _providerButton(ModelPurpose purpose) {
    final service = _currentService(purpose);
    return Semantics(
      button: true,
      label: '切换供应商',
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _loading == null ? () => _selectProvider(purpose) : null,
        child: service == null
            ? const SizedBox.square(
                dimension: 44,
                child: Center(
                  child: SettingsIcon(type: SettingsIconType.modelProvider),
                ),
              )
            : ModelProviderIcon(
                config: widget.controller.modelSettings.profile(service),
              ),
      ),
    );
  }
}
