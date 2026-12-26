import 'package:flutter/material.dart';

import '../../app/glass_notice.dart';
import '../../domain/model_provider.dart';
import '../../providers/model_catalog.dart';
import '../../providers/model_purpose_catalog.dart';
import 'chat_controller.dart';
import 'parallel_voice_setting.dart';
import 'model_choice_sheet.dart';
import 'model_settings_sheet.dart';

const _purpose = ModelPurpose.realtimeCall;

ModelConfig? realtimeConfig(ModelSettings settings) {
  final choice = settings.modelDefaults[_purpose];
  if (choice == null) return null;
  final provider = settings.profiles[choice.service];
  if (provider == null ||
      !provider.isConfigured ||
      !provider.supportedModelPurposes.contains(_purpose) ||
      (!provider.autoSyncModels &&
          !provider.savedModels.contains(choice.model)) ||
      !supportsCall(provider, choice.model))
    return null;
  return settings.configFor(_purpose);
}

ModelConfig callVoice(ModelConfig selected) {
  if (!isAstraCall(selected.apiModel)) return selected;
  final live = selected.savedModels
      .where((id) => isLiveModel(selected.apiModelFor(id)))
      .firstOrNull;
  return live == null ? selected : selected.copyWith(model: live);
}

bool isAstraCall(String model) =>
    model.split('/').last.startsWith('gpt-6.3-astra');

ModelConfig callBackend(ModelConfig selected) {
  if (isAstraCall(selected.apiModel)) return selected;
  final id =
      selected.savedModels
          .where((id) => isAstraCall(selected.apiModelFor(id)))
          .firstOrNull ??
      'gpt-6.3-astra';
  return selected.copyWith(model: id, reasoning: selected.reasoningFor(id));
}

String callModelLabel(ModelConfig provider, String model) {
  final label = provider.displayModel(model);
  return requiresParallelVoice(provider, model) ? '$label · 千问并行语音' : label;
}

Future<void> chooseCallModel(
  BuildContext context,
  ChatController controller, {
  bool fromCall = false,
  bool changeProvider = false,
}) async {
  if (fromCall)
    AppToasts.show(
      const SnackBar(content: Text('请先配置实时通话模型')),
      kind: ToastKind.warning,
    );
  final current = realtimeConfig(controller.modelSettings);
  ModelService? service = current?.service;
  List<ModelConfig> accounts() => controller.modelSettings.profiles.values
      .where(
        (p) =>
            p.isConfigured &&
            p.supportedModelPurposes.contains(_purpose) &&
            (p.autoSyncModels ||
                p.savedModels.any((id) => supportsCall(p, id))),
      )
      .toList();
  if (service == null || changeProvider) {
    if (accounts().isEmpty) {
      await ModelSettingsSheet.show(
        context,
        controller: controller,
        accountOnly: true,
        continueAfterSave: false,
      );
      if (!context.mounted || accounts().isEmpty) return;
    }
    service = await showProviderChoiceSheet(
      context,
      title: '选择供应商',
      selected: service,
      profiles: controller.modelSettings.profiles,
      choices: [
        for (final p in accounts()) (value: p.service, label: p.displayName),
      ],
    );
    if (!context.mounted || service == null) return;
  }
  final provider = controller.modelSettings.profile(service);
  final catalog = ModelCatalog();
  try {
    final ids = {
      ...provider.savedModels,
      if (provider.autoSyncModels) ...[
        provider.model,
        if (current?.service == service) current!.model,
        ...provider.modelCatalog.map((m) => m.id),
        ...DetectedModelPurposes.modelIds(provider.baseUrl),
        ...?provider.details?.modelPurposes.keys,
      ],
    };
    if (provider.autoSyncModels) ids.addAll(await catalog.loadFor(provider));
    if (!context.mounted) return;
    final models = ids.where((id) => supportsCall(provider, id)).toList();
    if (models.isEmpty) {
      AppToasts.show(
        const SnackBar(content: Text('该供应商暂无通话模型，请在模型管理中设置用途')),
        kind: ToastKind.warning,
      );
      await ModelSettingsSheet.show(
        context,
        controller: controller,
        initialService: service,
        accountOnly: true,
        continueAfterSave: false,
      );
      return;
    }
    final model = await showModelOptionsSheet(
      context,
      title: '选择通话模型',
      choices: [
        for (final id in models)
          (value: id, label: callModelLabel(provider, id)),
      ],
      searchText: (id) => '$id ${provider.apiModelFor(id)}',
      selected: current?.service == service ? current!.model : null,
    );
    if (!context.mounted || model == null) return;
    if (requiresParallelVoice(provider, model)) {
      if (await voiceAccount(context, controller) == null || !context.mounted)
        return;
    }
    await controller.saveDefaultModel(
      _purpose,
      DefaultModelSelection(
        service: service,
        model: model,
        name: provider.displayModel(model),
      ),
    );
    if (fromCall && context.mounted)
      AppToasts.show(
        const SnackBar(content: Text('已设置通话模型，点击电话即可呼叫')),
        kind: ToastKind.success,
      );
  } on Object {
    if (context.mounted)
      AppToasts.show(
        const SnackBar(content: Text('无法配置通话模型，请检查供应商配置和网络')),
        kind: ToastKind.error,
      );
  } finally {
    catalog.close();
  }
}
