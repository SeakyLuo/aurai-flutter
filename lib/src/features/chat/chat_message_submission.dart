part of 'chat_page.dart';

extension ChatMessageSubmission on _ChatPageState {
  Future<void> _send() async {
    final conversationId = widget.controller.activeConversation.id;
    final goal = _textController.text.trim();
    final visibility = _draftVisibility[conversationId];
    final quoting = _quoteFocused;
    if ((goal.isEmpty &&
            widget.controller.draftImages.isEmpty &&
            widget.controller.draftFiles.isEmpty) ||
        widget.controller.addingImages ||
        _preparingGoal) {
      return;
    }
    _draftTimer?.cancel();
    if (goal.isNotEmpty &&
        !quoting &&
        visibility == null &&
        widget.controller.draftImages.isEmpty &&
        widget.controller.draftFiles.isEmpty) {
      try {
        if (await CameraCallPage.sendText(
          widget.controller.activeConversation,
          goal,
        )) {
          if (mounted &&
              conversationId == widget.controller.activeConversation.id) {
            if (_textController.text.trim() == goal) _textController.clear();
            _scrollToBottom();
          }
          return;
        }
      } on Object catch (e) {
        if (mounted) _showRunNotice(e);
        return;
      }
    }
    if (widget.controller.shouldQueueTaskMessage) {
      try {
        await widget.controller.submitGoal(goal);
      } on Object catch (error) {
        if (mounted) _showRunNotice(error);
      }
      return;
    }
    if (widget.controller.activeConversation.isTask) _focusNode.unfocus();
    if (!quoting && widget.controller.hasSearchWindow) _scrollToBottom();
    _beforeSentMessageId = widget.controller.messages.lastOrNull?.id;
    _positionSentMessage =
        !quoting && widget.controller.activeConversation.isTask;
    if (!quoting && !_positionSentMessage) {
      _sentMessageId = null;
      _scrollToBottom();
    }
    try {
      final needsSettings = await widget.controller.submitGoal(
        goal,
        mentionedRecipients: _mentionedRecipients,
        audience: visibility?.audience,
        excludedAudience: visibility?.excludedAudience,
        onSubmitted: () {
          if (mounted &&
              identical(_draftVisibility[conversationId], visibility)) {
            _updateDraftVisibility(
              () => _draftVisibility.remove(conversationId),
            );
          }
        },
      );
      if (needsSettings && mounted) {
        _preparingGoal = true;
        await _openSettings(continueAfterSave: true);
      }
    } on Object catch (error) {
      if (widget.controller.activeConversation.id == conversationId)
        _showRunNotice(error);
    } finally {
      _preparingGoal = false;
      _positionSentMessage = false;
    }
  }

  Future<void> _sendQuickReply(AgentMessage message, String key) async {
    final conversationId = widget.controller.activeConversation.id;
    try {
      final needsSettings = await widget.controller.submitQuickReply(
        message,
        key,
      );
      if (needsSettings && mounted) {
        _preparingGoal = true;
        await _openSettings(continueAfterSave: true);
      }
    } on Object catch (error) {
      if (widget.controller.activeConversation.id == conversationId) {
        _showRunNotice(error);
      }
    } finally {
      _preparingGoal = false;
    }
  }

  Future<void> _editQueuedMessage(String messageId) async {
    final controller = widget.controller;
    final conversationId = controller.activeConversation.id;
    _draftTimer?.cancel();
    try {
      final restored = await controller.editPendingMessage(messageId);
      if (!restored ||
          !mounted ||
          controller.activeConversation.id != conversationId)
        return;
      _mentions.clear();
      _mentionText = controller.activeConversation.draft;
      _textController.value = TextEditingValue(
        text: _mentionText,
        selection: TextSelection.collapsed(offset: _mentionText.length),
      );
      _focusNode.requestFocus();
    } on Object catch (error) {
      if (mounted && controller.activeConversation.id == conversationId) {
        _showRunNotice(error);
      }
    }
  }

  Future<void> _sendQueuedMessages(String messageId) async {
    final controller = widget.controller;
    final conversationId = controller.activeConversation.id;
    if (controller.activeConversation.isPersonalChat && !_quoteFocused) {
      _scrollToBottom();
    }
    try {
      final needsSettings = await controller.sendPendingMessages(
        messageId: messageId,
      );
      if (needsSettings && mounted) {
        final saved = await ModelSettingsSheet.show(
          context,
          controller: controller,
          continueAfterSave: false,
        );
        if (saved &&
            mounted &&
            controller.activeConversation.id == conversationId) {
          await controller.sendPendingMessages(messageId: messageId);
        }
      }
    } on Object catch (error) {
      if (mounted && controller.activeConversation.id == conversationId) {
        _showRunNotice(error);
      }
    }
  }
}
