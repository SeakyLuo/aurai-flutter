import 'thinking_indicator.dart';
import '../../app/glass_notice.dart';
import 'image_action_scope.dart';
import '../../app/global_ui.dart';
import 'chat_bubble_style.dart';
import 'chat_message_spacing.dart';
import 'group_message_heading.dart';
import '../../app/ui_action.dart';
import 'chat_controller.dart' show CallMessages;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'app_bottom_sheet.dart';
import 'call_session.dart';
import 'app_sheet_body.dart';
import 'settings_appearance.dart';
import 'camera_call_page.dart' show CallGlyph, CallSymbol, CameraCallPage;

String callDuration(int seconds) {
  String two(int n) => n.toString().padLeft(2, '0');
  return [
    if (seconds >= 3600) (seconds ~/ 3600).toString(),
    two(seconds ~/ 60 % 60),
    two(seconds % 60),
  ].join(':');
}

class CallHistoryCard extends StatelessWidget {
  const CallHistoryCard({
    super.key,
    required this.record,
    required this.messageId,
    required this.style,
    required this.onSummarize,
  });
  final Map<String, Object?> record;
  final String messageId;
  final TextStyle style;
  final Future<void> Function()? onSummarize;
  int get seconds => record['seconds'] as int;

  @override
  Widget build(BuildContext context) {
    final summary = record['summary'] as String;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          children: [
            CallGlyph(CallSymbol.end, color: style.color),
            Text('通话已结束', style: style.copyWith(fontWeight: FontWeight.w600)),
            Text(
              '· ${callDuration(seconds)}',
              style: style.copyWith(color: style.color!.withValues(alpha: .75)),
            ),
          ],
        ),
        if (summary.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(summary, style: style),
          )
        else if (onSummarize != null && record['lineCount'] != 0)
          ValueListenableBuilder(
            valueListenable: CallMessages.summarizing,
            builder: (context, pending, _) => pending.contains(messageId)
                ? Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: ThinkingIndicator(
                      label: '正在生成通话总结…',
                      fontSize: style.fontSize!,
                    ),
                  )
                : TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: style.color,
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () => runUiAction(context, onSummarize!),
                    child: const Text('生成 AI 总结'),
                  ),
          ),
      ],
    );
  }

  Future<void> open(BuildContext context) {
    final start = DateTime.fromMillisecondsSinceEpoch(record['start'] as int);
    final day = DateUtils.isSameDay(start, DateTime.now())
        ? '今天'
        : '${start.year}/${start.month}/${start.day}';
    final time = TimeOfDay.fromDateTime(start).format(context);
    final controller = ImageActionScope.of(context);
    final contact = controller.activeAi;
    return showTranscript(
      context,
      name: record['name'] as String,
      onCall: contact == null
          ? null
          : () {
              final senderId = contact.sender.id;
              if (controller.activeAi?.sender.id != senderId) return;
              if (!CameraCallPage.resumeExisting(senderId)) {
                CameraCallPage.open(context, controller);
              }
            },
      history: _StoredTranscript(
        messageId,
        record['lineCount'] as int,
        controller.readCallLines,
      ),
      subtitle:
          '$day $time · ${seconds < 60 ? '${seconds}秒' : callDuration(seconds)}',
    );
  }
}

Future<void> showTranscript(
  BuildContext context, {
  required String name,
  Widget? history,
  VoidCallback? onCall,
  String? subtitle,
  CallSession? session,
  ValueListenable<String>? duration,
}) {
  return showAppBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    builder: (ctx) {
      final colors = Theme.of(ctx).colorScheme;
      final body = AppSheetBody(
        headerExtent: 78,
        header: SizedBox(
          height: 78,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 60),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '与 $name 的通话',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      DefaultTextStyle(
                        style: Theme.of(ctx).textTheme.bodyMedium!.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                        child: session == null
                            ? Text(subtitle!)
                            : StreamBuilder<void>(
                                stream: session.transcriptChanges.stream,
                                builder: (_, snapshot) => session.closed
                                    ? Text('通话已结束 · ${duration!.value}')
                                    : ValueListenableBuilder(
                                        valueListenable: duration!,
                                        builder: (_, v, __) => Text('通话中 · $v'),
                                      ),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 16,
                child: SettingsGlassAction(
                  label: '关闭',
                  icon: Icons.close_rounded,
                  onPressed: () => Navigator.pop(ctx),
                ),
              ),
              if (onCall != null)
                Positioned(
                  right: 16,
                  child: SettingsGlassAction(
                    label: '再次通话',
                    icon: Icons.call,
                    iconWidget: const CallGlyph(CallSymbol.phone),
                    onPressed: () {
                      Navigator.pop(ctx);
                      onCall();
                    },
                  ),
                ),
            ],
          ),
        ),
        child: session == null ? history! : _LiveTranscript(session),
      );
      if (session == null) return body;
      return FractionallySizedBox(heightFactor: .78, child: body);
    },
  );
}

class _StoredTranscript extends StatefulWidget {
  const _StoredTranscript(this.id, this.count, this.read);
  final String id;
  final int count;
  final Future<List<Map<String, Object?>>> Function(String, int, int) read;

  @override
  State<_StoredTranscript> createState() => _StoredTranscriptState();
}

class _StoredTranscriptState extends State<_StoredTranscript> {
  final lines = <Map<String, Object?>>[];
  bool loading = false;
  bool exhausted = false;

  @override
  void initState() {
    super.initState();
    if (widget.count > 0) load();
  }

  Future<void> load() async {
    if (loading || exhausted || lines.length >= widget.count) return;
    loading = true;
    try {
      final page = await widget.read(widget.id, lines.length, 50);
      if (!mounted) return;
      setState(() {
        lines.addAll(page);
        exhausted = page.length < 50;
      });
    } on Object {
      if (mounted) {
        exhausted = true;
        AppToasts.show(
          const SnackBar(content: Text('无法读取通话记录')),
          kind: ToastKind.error,
        );
        if (lines.isEmpty) Navigator.of(context).pop();
      }
    } finally {
      loading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (lines.isEmpty && loading)
      return const Center(child: CircularProgressIndicator());
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (event) {
        if (event.depth == 0 && event.metrics.extentAfter < 400) load();
        return false;
      },
      child: NotificationListener<ScrollUpdateNotification>(
        onNotification: (event) {
          if (event.depth == 0 && event.metrics.extentAfter < 400) load();
          return false;
        },
        child: _transcriptLines(lines),
      ),
    );
  }
}

class _LiveTranscript extends StatefulWidget {
  const _LiveTranscript(this.session);
  final CallSession session;
  @override
  State<_LiveTranscript> createState() => _LiveTranscriptState();
}

class _LiveTranscriptState extends State<_LiveTranscript> {
  final scroll = ScrollController();
  bool follow = true;

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollUpdateNotification>(
        onNotification: (event) {
          if (event.depth == 0) follow = event.metrics.extentAfter < 24;
          return false;
        },
        child: NotificationListener<ScrollMetricsNotification>(
          onNotification: (event) {
            if (event.depth == 0 && follow && event.metrics.extentAfter > 0) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && follow && scroll.hasClients)
                  scroll.jumpTo(scroll.position.maxScrollExtent);
              });
              WidgetsBinding.instance.ensureVisualUpdate();
            }
            return false;
          },
          child: StreamBuilder<void>(
            stream: widget.session.transcriptChanges.stream,
            builder: (_, snapshot) => _transcriptLines(
              widget.session.lines.values
                  .where((line) => (line['text'] as String).trim().isNotEmpty)
                  .toList(),
              live: !widget.session.closed,
              controller: scroll,
            ),
          ),
        ),
      );
}

Widget _transcriptLines(
  List<Map> lines, {
  bool live = false,
  ScrollController? controller,
}) {
  return lines.isEmpty
      ? Center(child: Text(live ? '等待对话…' : '本次通话没有文字记录'))
      : ListView.builder(
          controller: controller,
          padding: const EdgeInsets.only(top: 84, bottom: 34),
          itemCount: lines.length,
          itemBuilder: (context, i) {
            final mine = lines[i]['mine'] as bool;
            final theme = Theme.of(context);
            return ChatMessageSpacing(
              child: Padding(
                padding: EdgeInsets.only(
                  left: mine
                      ? GroupMessageHeading.ownContentInset -
                            ChatBubbleStyle.ownRight
                      : GroupMessageHeading.leftInset,
                  right: mine
                      ? ChatBubbleStyle.ownRight
                      : GroupMessageHeading.rightInset,
                ),
                child: Align(
                  alignment: mine
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: Container(
                    padding: mine
                        ? ChatBubbleStyle.ownPadding
                        : ChatBubbleStyle.replyPadding,
                    decoration: BoxDecoration(
                      color: mine
                          ? ChatBubbleStyle.ownBackground(theme)
                          : GlobalUI.messageBackground(theme),
                      borderRadius: mine
                          ? ChatBubbleStyle.ownRadius
                          : ChatBubbleStyle.replyRadius,
                    ),
                    child: SelectableText(
                      lines[i]['text'] as String,
                      style: ChatBubbleStyle.text(theme, mine: mine),
                    ),
                  ),
                ),
              ),
            );
          },
        );
}

class ActiveCallBubble extends StatelessWidget {
  const ActiveCallBubble({
    super.key,
    required this.elapsed,
    required this.onTap,
  });
  final ValueListenable<String> elapsed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = ChatBubbleStyle.text(theme, mine: true, compact: false);
    return Align(
      alignment: Alignment.centerRight,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Material(
          color: ChatBubbleStyle.ownBackground(theme),
          borderRadius: ChatBubbleStyle.ownRadius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: ChatBubbleStyle.ownPadding,
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                children: [
                  CallGlyph(CallSymbol.phone, color: style.color),
                  Text(
                    '通话中',
                    style: style.copyWith(fontWeight: FontWeight.w600),
                  ),
                  ValueListenableBuilder(
                    valueListenable: elapsed,
                    builder: (_, value, _) => Text(
                      '· $value',
                      style: style.copyWith(
                        color: style.color!.withValues(alpha: .75),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
