import 'agent_models.dart';
import 'message_sender.dart';

/// Shared content labels for saved list previews and live message previews.
abstract final class MessageSummary {
  static const previewLimit = 80;

  /// Bound preview parsing and layout without modifying the original message.
  static String preview(String text, {int limit = previewLimit}) {
    if (text.length <= limit) return text;
    var end = limit;
    final last = text.codeUnitAt(end - 1);
    if (last >= 0xd800 && last <= 0xdbff) end--;
    return '${text.substring(0, end)}…';
  }

  static String attachment({
    required String kind,
    required String mimeType,
    String? name,
  }) {
    if (kind == 'image' || mimeType.startsWith('image/')) return '[图片]';
    if (mimeType.startsWith('video/')) return '[视频]';
    if (mimeType.startsWith('audio/')) return '[音频]';
    if (mimeType == 'text/html' || mimeType == 'application/xhtml+xml') {
      return '[小程序] ${htmlFileTitle(name!)}';
    }
    return '[文件] $name';
  }

  static String htmlFileTitle(String name) =>
      name.replaceFirst(RegExp(r'\.x?html?$', caseSensitive: false), '');

  static String content({
    required String text,
    Iterable<String> attachments = const [],
    String? htmlTitle,
    String? interactiveTitle,
    bool interactiveVote = false,
    Map? voiceCall,
  }) {
    if (voiceCall != null) {
      final summary = (voiceCall['summary'] as String).trim().replaceAll(
        RegExp(r'\s+'),
        ' ',
      );
      return summary.isEmpty ? '[通话] 已结束' : '[通话] $summary';
    }
    final labels = attachments.toSet();
    final htmlFiles = labels
        .where((label) => label.startsWith('[小程序] '))
        .toList();
    var body = text;
    if (htmlTitle == null && htmlFiles.length == 1) {
      final title = htmlFiles.single.substring('[小程序] '.length);
      if (body == title) {
        body = '';
      } else if (body.startsWith('$title\n\n')) {
        body = body.substring(title.length).trimLeft();
      }
    }
    return [
      if (htmlTitle != null)
        '[小程序] $htmlTitle'
      else ...[
        ...htmlFiles,
        if (interactiveTitle != null)
          interactiveVote
              ? '[投票] $interactiveTitle'
              : body.isEmpty
              ? interactiveTitle
              : body
        else if (body.isNotEmpty)
          body,
      ],
      ...labels.where((label) => !htmlFiles.contains(label)),
    ].join(' ');
  }

  static String sender(
    String text, {
    required String senderId,
    required String senderName,
    bool isSystem = false,
  }) => isSystem || senderId == MessageSender.localUser.id
      ? text
      : '$senderName：$text';

  static String fromMessage(
    AgentMessage message, {
    bool withSender = false,
    bool includeAttachments = true,
  }) {
    if (!message.canView(MessageSender.localUser.id)) {
      return '';
    }
    final body = content(
      text: message.interactive == null
          ? message.text
          : '${message.interactive!.title}\n${message.interactive!.body}',
      htmlTitle: message.htmlGame?.title ?? message.miniappShare?.title,
      voiceCall: message.messageMetadata?.participation['voiceCall'] as Map?,
      interactiveTitle: message.interactive?.title,
      interactiveVote: message.interactive?.isVote == true,
      attachments: includeAttachments
          ? [
              if (message.images.isNotEmpty) '[图片]',
              for (final file in message.files)
                attachment(
                  kind: 'file',
                  mimeType: file.mimeType,
                  name: file.name,
                ),
            ]
          : const [],
    );
    return withSender && message.sender != null
        ? sender(
            body,
            senderId: message.senderId,
            senderName: message.sender!.name,
            isSystem: message.isSystem,
          )
        : body;
  }
}
