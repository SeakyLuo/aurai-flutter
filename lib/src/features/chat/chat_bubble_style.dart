import 'package:flutter/material.dart';
import '../../app/global_ui.dart';

abstract final class ChatBubbleStyle {
  static const ownRadius = BorderRadius.all(Radius.circular(26));
  static const replyRadius = BorderRadius.all(Radius.circular(22));
  static const ownPadding = EdgeInsets.symmetric(horizontal: 20, vertical: 14);
  static const replyPadding = EdgeInsets.symmetric(
    horizontal: 16,
    vertical: 12,
  );
  static const ownRight = 18.0;

  static Color ownBackground(ThemeData theme) =>
      theme.brightness == Brightness.dark
      ? const Color(0xff51406c)
      : GlobalUI.userMessageBackground;

  static TextStyle text(
    ThemeData theme, {
    required bool mine,
    bool compact = true,
  }) => TextStyle(
    color: !mine
        ? theme.colorScheme.onSurface
        : theme.brightness == Brightness.dark
        ? const Color(0xffeee8f7)
        : const Color(0xff352b43),
    fontSize: compact ? 15 : 16,
    height: compact ? 1.4 : (mine ? 1.55 : 1.65),
  );
}
