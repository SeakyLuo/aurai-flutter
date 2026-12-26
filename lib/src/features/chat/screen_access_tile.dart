import 'package:flutter/material.dart';
import '../../app/glass_notice.dart';
import '../../app/ui_action.dart';
import 'capability_icon.dart';
import 'chat_controller.dart';

class ScreenAccessTile extends StatelessWidget {
  const ScreenAccessTile({super.key, required this.controller});
  final ChatController controller;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: controller.screenAccess,
    builder: (context, allowed, _) => SwitchListTile(
      secondary: const CapabilityIcon(id: 'screenAccess'),
      title: const Text('屏幕操作'),
      subtitle: const Text('允许 AI 读取和操作屏幕。关闭后立即撤销。'),
      value: allowed,
      onChanged: (enable) => runUiAction(context, () async {
        if (!enable) return controller.screenAccess.revoke();
        final reason = await controller.screenAccess.request();
        if (reason != null && context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showToast(SnackBar(content: Text(reason)));
        }
      }),
    ),
  );
}
