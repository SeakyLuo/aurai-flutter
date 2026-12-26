part of 'chat_controller.dart';

extension CallMessages on ChatController {
  void showActiveCall(
    Conversation origin,
    ValueListenable<String> elapsed,
    ValueChanged<BuildContext> openTranscript,
  ) {
    activeCall = (
      conversationId: origin.id,
      messageId: newMessageId(),
      elapsed: elapsed,
      openTranscript: openTranscript,
    );
    _conversationChanged();
  }

  Future<AgentMessage> appendCallMessage(
    Conversation origin,
    MessageSender sender,
    String text, {
    Map<String, Object?>? record,
    List<Map<String, Object?>> transcript = const [],
    bool typed = false,
  }) async {
    final target = _viewConversation.id == origin.id
        ? _viewConversation
        : origin;
    final first = !target.isStored;
    final user = typed || record != null;
    final message = AgentMessage(
      id: record == null ? newMessageId() : activeCall!.messageId,
      role: user ? AgentMessageRole.user : AgentMessageRole.assistant,
      senderId: sender.id,
      sender: sender,
      text: text,
      markdown: !user,
      createdAt: DateTime.now(),
      interactive: record == null
          ? null
          : InteractiveMessage.card(
              revision: 1,
              title: '',
              body: '',
              buttons: const [],
              participation: {'presentation': 'message', 'voiceCall': record},
            ),
    );
    if (record != null) activeCall = null;
    final draft = target.draft;
    if (typed) target.draft = '';
    target.messages.add(message);
    target.messageCount++;
    _notifyRun(target);
    try {
      await _store.writer.save(
        target,
        makeActive: identical(target, _viewConversation),
        saveDraft: typed,
        transcript: record == null
            ? null
            : (messageId: message.id, lines: transcript),
      );
    } on Object {
      target.messages.remove(message);
      target.messageCount--;
      if (typed && target.draft.isEmpty) target.draft = draft;
      _notifyRun(target);
      rethrow;
    }
    if (first && !target.isTemporary) {
      if (identical(target, _newConversation))
        _newConversation = Conversation.empty();
      await _newDraftStore.clear(
        senderId: target.defaultSenderId,
        personalChat: target.isPersonalChat,
      );
    }
    _notifyRun(target);
    return message;
  }

  Future<List<Map<String, Object?>>> readCallLines(
    String messageId,
    int start,
    int count,
  ) => callLines(_store.database, messageId, start: start, count: count);

  static final summarizing = ValueNotifier<Set<String>>({});

  Future<void> summarizeCallMessage(
    Conversation origin,
    AgentMessage message,
    ModelConfig account, {
    List<Map<String, Object?>>? captured,
  }) async {
    final card = message.messageMetadata!;
    final record = card.participation['voiceCall'] as Map;
    final count = record['lineCount'] as int;
    if (count == 0 || summarizing.value.contains(message.id)) return;
    summarizing.value = {...summarizing.value, message.id};
    try {
      final lines = captured ?? await readCallLines(message.id, 0, count);
      if (lines.isEmpty) return;
      final summary = await ResponsesTransport(
        account,
        automaticRetries: false,
      ).summarizeCall(lines);
      final updated = message.withText(
        '${message.text.split("\n").first}\n$summary',
        metadata: InteractiveMessage.fromJson({
          ...card.toJson(includeParticipants: true),
          'participation': {
            ...card.participation,
            'voiceCall': {...record, 'summary': summary},
          },
        }),
      );
      final row = messageRow(origin.id, updated);
      await _store.writer.mutate(() async {
        final changed = await _store.database.update(
          'messages',
          {'text': updated.text, 'interactive_json': row['interactive_json']},
          where: 'conversation_id = ? AND id = ? AND text = ? AND kind != ?',
          whereArgs: [origin.id, message.id, message.text, 'system'],
        );
        if (changed == 0) return;
        _store.writer.remember([updated]);
        for (final target in {origin, _viewConversation, ..._conversations}) {
          if (target.id != origin.id) continue;
          final index = target.messages.indexWhere((m) => m.id == message.id);
          if (index >= 0) target.messages[index] = updated;
        }
      });
      _conversationChanged();
    } finally {
      summarizing.value = {...summarizing.value}..remove(message.id);
    }
  }
}
