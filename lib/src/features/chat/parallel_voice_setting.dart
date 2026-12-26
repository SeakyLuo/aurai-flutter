import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../app/glass_notice.dart';
import '../../app/ui_action.dart';
import '../../domain/model_provider.dart';
import '../../providers/model_purpose_catalog.dart';
import 'chat_controller.dart';
import 'model_settings_sheet.dart';
import 'settings_appearance.dart';

bool supportsParallelVoice(ModelConfig model) =>
    Platform.isAndroid &&
    !requiresParallelVoice(model, model.model) &&
    usesNativeAudio(model, model.model);

String _key(ModelConfig model) =>
    'parallelVoice:${model.service.name}:${model.baseUrl}:${model.model}';

Future<bool> parallelVoiceEnabled(ModelConfig model) async =>
    requiresParallelVoice(model, model.model) ||
    (supportsParallelVoice(model) &&
        (await SharedPreferencesAsync().getBool(_key(model)) ?? false));

Future<ModelConfig?> voiceAccount(
  BuildContext context,
  ChatController controller,
) async {
  final account = controller.modelSettings.profiles[ModelService.qwen];
  if (account != null && account.isConfigured) {
    final host = Uri.parse(account.baseUrl).host;
    if (host == 'dashscope.aliyuncs.com' ||
        host == 'dashscope-intl.aliyuncs.com' ||
        host.endsWith('.cn-beijing.maas.aliyuncs.com') ||
        host.endsWith('.ap-southeast-1.maas.aliyuncs.com'))
      return account;
  }
  AppToasts.show(
    const SnackBar(content: Text('请先配置千问百炼的实时语音服务')),
    kind: ToastKind.warning,
  );
  await ModelSettingsSheet.show(
    context,
    controller: controller,
    initialService: ModelService.qwen,
    accountOnly: true,
    continueAfterSave: false,
  );
  return null;
}

class ParallelVoiceSetting extends StatefulWidget {
  const ParallelVoiceSetting({
    super.key,
    required this.model,
    required this.controller,
  });
  final ModelConfig model;
  final ChatController controller;
  @override
  State<ParallelVoiceSetting> createState() => _ParallelVoiceSettingState();
}

class _ParallelVoiceSettingState extends State<ParallelVoiceSetting> {
  bool? enabled;
  bool saving = false;
  @override
  void initState() {
    super.initState();
    runUiAction(context, () async {
      final value = await parallelVoiceEnabled(widget.model);
      if (mounted) setState(() => enabled = value);
    });
  }

  Future<void> change(bool value) async {
    setState(() => saving = true);
    await runUiAction(context, () async {
      if (value && await voiceAccount(context, widget.controller) == null)
        return;
      if (!mounted) return;
      await SharedPreferencesAsync().setBool(_key(widget.model), value);
      if (mounted) setState(() => enabled = value);
    });
    if (mounted) setState(() => saving = false);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Material(
      color: settingsFieldColor(context),
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
        title: const Text('并行语音'),
        subtitle: const Text('千问实时转录你的语音并朗读回复。通话模型会根据临时转录提前推理，可能产生额外费用。'),
        value: enabled == true,
        onChanged: saving || enabled == null ? null : change,
      ),
    ),
  );
}
