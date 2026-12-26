import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../app/glass_notice.dart';
import '../../domain/model_provider.dart';
import '../../providers/model_purpose_catalog.dart';
import '../../providers/model_catalog.dart';
import 'chat_controller.dart';
import 'model_choice_sheet.dart';

bool usesStreamingRecognizer(ModelConfig model) =>
    Platform.isAndroid &&
    (requiresParallelVoice(model, model.model) ||
        usesNativeAudio(model, model.model));

bool supportsCallHelper(ModelConfig model) =>
    usesNativeAudio(model, model.model) ||
    usesStreamingRecognizer(model) ||
    (!usesNativeAudio(model, model.model) && supportsCall(model, model.model));

// Selecting the call model itself requests a direct Live session.
bool directLiveSelection(ModelConfig call, DefaultModelSelection? selected) =>
    usesNativeAudio(call, call.model) &&
    selected?.service == call.service &&
    selected?.model == call.model;

bool usesLiveSession(ModelConfig call, ModelConfig? helper) =>
    isLiveModel(call.apiModel) ||
    (usesNativeAudio(call, call.model) &&
        helper?.service == call.service &&
        helper?.model == call.model);

String callHelperLabel(ModelConfig model) =>
    isLiveModel(model.apiModel) ? '后台推理模型' : '实时转录模型';

bool requiresCallHelper(ModelConfig model) =>
    isLiveModel(model.apiModel) || requiresParallelVoice(model, model.model);

String _key(ModelConfig model) =>
    'callTranscription:${model.service.name}:${model.baseUrl}:${model.model}';

Future<DefaultModelSelection?> callHelperSelection(ModelConfig model) async {
  final raw = await SharedPreferencesAsync().getString(_key(model));
  return raw == null
      ? null
      : DefaultModelSelection.fromJson(jsonDecode(raw) as Map<String, dynamic>);
}

Future<void> saveCallHelper(
  ModelConfig model,
  DefaultModelSelection? selection,
) {
  final prefs = SharedPreferencesAsync();
  return selection == null
      ? prefs.remove(_key(model))
      : prefs.setString(_key(model), jsonEncode(selection.toJson()));
}

bool supportsVoiceStream(ModelConfig account) {
  final host = Uri.parse(account.baseUrl).host;
  return host == 'dashscope.aliyuncs.com' ||
      host == 'dashscope-intl.aliyuncs.com' ||
      host.endsWith('.cn-beijing.maas.aliyuncs.com') ||
      host.endsWith('.ap-southeast-1.maas.aliyuncs.com');
}

bool _recognitionProvider(ModelConfig account) =>
    supportsVoiceStream(account) ||
    account.protocol == ProviderProtocol.responses ||
    account.protocol == ProviderProtocol.openaiChatCompletions;

bool _compatible(ModelConfig call, ModelConfig account, String model) {
  if (usesNativeAudio(call, call.model) &&
      isLiveModel(account.apiModelFor(model))) {
    return account.service == call.service;
  }
  if (isLiveModel(call.apiModel)) {
    return account.service == call.service &&
        model != call.model &&
        modelPurposesFor(account, model).contains(ModelPurpose.text);
  }
  if (!usesStreamingRecognizer(call)) {
    final id = account.apiModelFor(model);
    return account.service == call.service &&
        (id.contains('transcribe') || id.contains('whisper'));
  }
  if (!supportsVoiceStream(account)) {
    return _recognitionProvider(account) &&
        account.apiModelFor(model) == 'gpt-transcribe';
  }
  final name = account.apiModelFor(model);
  return name.contains('asr') && name.contains('realtime');
}

Future<DefaultModelSelection?> chooseCallHelper(
  BuildContext context,
  ChatController controller,
  ModelConfig call,
  DefaultModelSelection? current, {
  bool live = false,
}) async {
  final accounts = controller.modelSettings.profiles.values
      .where(
        (p) =>
            p.isConfigured &&
            (usesStreamingRecognizer(call) && !live
                ? _recognitionProvider(p)
                : p.service == call.service),
      )
      .toList();
  final choices = <DefaultModelSelection>[];
  final catalog = ModelCatalog();
  try {
    await Future.wait(
      accounts.map((account) async {
        final models = {
          ...account.savedModels,
          if (account.autoSyncModels) ...await catalog.loadFor(account),
        };
        for (final model in models.where(
          (id) =>
              _compatible(call, account, id) &&
              (!usesNativeAudio(call, call.model) ||
                  isLiveModel(account.apiModelFor(id)) == live),
        )) {
          choices.add(
            DefaultModelSelection(
              service: account.service,
              model: model,
              name: '${account.displayName} · ${account.displayModel(model)}',
            ),
          );
        }
      }),
    );
  } finally {
    catalog.close();
  }
  if (!context.mounted) return null;
  if (choices.isEmpty) {
    AppToasts.show(
      SnackBar(
        content: Text(
          live
              ? '请先为当前供应商添加支持双向通话的 Live 模型'
              : usesStreamingRecognizer(call)
              ? '请先在模型管理中添加支持实时转录的模型'
              : '请在当前供应商中添加${callHelperLabel(call)}',
        ),
      ),
      kind: ToastKind.warning,
    );
    return null;
  }
  final index = choices.indexWhere(
    (e) => e.service == current?.service && e.model == current?.model,
  );
  final value = await showModelOptionsSheet(
    context,
    title: live ? '选择双向通话模型' : '选择${callHelperLabel(call)}',
    selected: index < 0 ? null : '$index',
    choices: [
      for (final (i, item) in choices.indexed) (value: '$i', label: item.name),
    ],
  );
  return value == null ? null : choices[int.parse(value)];
}

Future<ModelConfig?> resolveCallHelper(
  BuildContext context,
  ChatController controller,
  ModelConfig call,
  DefaultModelSelection? selected,
) async {
  if (directLiveSelection(call, selected)) return call;
  final account = controller.modelSettings.profiles[selected?.service];
  if (selected != null &&
      account != null &&
      account.isConfigured &&
      _compatible(call, account, selected.model) &&
      (account.autoSyncModels ||
          account.savedModels.contains(selected.model))) {
    return account.copyWith(
      model: selected.model,
      reasoning: account.reasoningFor(selected.model),
    );
  }
  final choice = await chooseCallHelper(
    context,
    controller,
    call,
    selected,
    live:
        selected != null &&
        usesNativeAudio(call, call.model) &&
        selected.service == call.service &&
        isLiveModel(call.apiModelFor(selected.model)),
  );
  if (choice == null) return null;
  await saveCallHelper(call, choice);
  final provider = controller.modelSettings.profile(choice.service);
  return provider.copyWith(
    model: choice.model,
    reasoning: provider.reasoningFor(choice.model),
  );
}
