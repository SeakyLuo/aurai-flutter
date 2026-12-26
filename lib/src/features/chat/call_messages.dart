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
  }) => _generateCallSummary(
    origin.id,
    message,
    account,
    origin: origin,
    captured: captured,
  );

  Future<void> _generateCallSummary(
    String conversationId,
    AgentMessage message,
    ModelConfig account, {
    Conversation? origin,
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
            'voiceCall': {...record, 'summary': summary}
              ..remove('pendingSummaryFor'),
          },
        }),
      );
      final row = messageRow(conversationId, updated);
      await _store.writer.mutate(() async {
        final changed = await _store.database.update(
          'messages',
          {'text': updated.text, 'interactive_json': row['interactive_json']},
          where: 'conversation_id = ? AND id = ? AND text = ? AND kind != ?',
          whereArgs: [conversationId, message.id, message.text, 'system'],
        );
        if (changed == 0) return;
        _store.writer.remember([updated]);
        for (final target in {
          if (origin != null) origin,
          _viewConversation,
          ..._conversations,
        }) {
          if (target.id != conversationId) continue;
          final index = target.messages.indexWhere((m) => m.id == message.id);
          if (index >= 0) target.messages[index] = updated;
        }
      });
      _conversationChanged();
    } finally {
      summarizing.value = {...summarizing.value}..remove(message.id);
    }
  }

  Future<void> _recoverCallSummaries() async {
    final db = _store.database;
    final rows = await db.query(
      'messages',
      columns: [
        'id',
        'conversation_id',
        'created_at',
        'text',
        'interactive_json',
      ],
      where: r"""
        id IN (SELECT message_id FROM call_transcripts WHERE position = 0)
        AND json_extract(interactive_json, '$.participation.voiceCall.pendingSummaryFor') IS NOT NULL
      """,
      orderBy: 'created_at DESC',
      limit: 4,
    );
    if (rows.isEmpty || _callbacksDisposed) return;
    final jobs = rows.map((row) {
      final card = InteractiveMessage.fromJson(
        jsonDecode(row['interactive_json'] as String) as Map<String, dynamic>,
      );
      final record = card.participation['voiceCall'] as Map;
      return (
        contact: record['pendingSummaryFor'] as String,
        conversation: row['conversation_id'] as String,
        message: AgentMessage(
          id: row['id'] as String,
          role: AgentMessageRole.user,
          senderId: MessageSender.localUser.id,
          sender: MessageSender.localUser,
          text: row['text'] as String,
          markdown: false,
          createdAt: DateTime.fromMicrosecondsSinceEpoch(
            row['created_at'] as int,
          ),
          interactive: card,
        ),
      );
    }).toList();
    final (contacts, transcript) = await (
      groupStore.selectedContacts(
        jobs.map((job) => job.contact).toSet().toList(),
      ),
      db.query(
        'call_transcripts',
        columns: ['message_id', 'mine', 'text'],
        where: 'message_id IN (SELECT value FROM json_each(?))',
        whereArgs: [jsonEncode(jobs.map((job) => job.message.id).toList())],
        orderBy: 'message_id, position',
      ),
    ).wait;
    if (_callbacksDisposed) return;
    final profiles = {for (final ai in contacts) ai.sender.id: ai};
    await Future.wait(
      jobs.map((job) async {
        final ai = profiles[job.contact];
        if (ai == null) return;
        await _generateCallSummary(
          job.conversation,
          job.message,
          aiConfig(ai),
          captured: [
            for (final line in transcript)
              if (line['message_id'] == job.message.id)
                {'mine': line['mine'] == 1, 'text': line['text']},
          ],
        );
      }),
    );
  }
}
