part of 'chat_controller.dart';

extension AccessibilityRequest on ChatController {
  ApprovalCenterStore get approvalCenter =>
      ApprovalCenterStore(_store.database, screenAccess.decide);

  Future<Map<String, Object?>> _requestAccessibility() async {
    if (screenAccess.value &&
        capabilities.any(
          (item) => item.id == 'android.accessibility' && item.isAvailable,
        )) {
      return const {
        'granted': true,
        'next': 'Observe the device before acting',
      };
    }
    if (_accessibilityDeclined) {
      return const {
        'granted': false,
        'reason': 'Screen access declined for this task',
      };
    }
    if (_accessibilityRequest != null) return _accessibilityRequest!.future;
    final request = Completer<Map<String, Object?>>();
    _accessibilityRequest = request;
    accessibilityRequestPending = true;
    _accessibilityChanged();
    try {
      final reason = await Future.any([
        screenAccess.request(active: () => !request.isCompleted),
        request.future.then((_) => 'User stopped the task'),
      ]);
      if (request.isCompleted) return await request.future;
      _accessibilityDeclined = reason != null;
      _finishAccessibility({
        'granted': reason == null,
        if (reason != null) 'reason': reason,
        if (reason == null) 'next': 'Observe the device before acting',
      });
      return await request.future;
    } finally {
      if (identical(request, _accessibilityRequest)) {
        _finishAccessibility({'granted': false});
      }
    }
  }

  void _finishAccessibility(Map<String, Object?> result) {
    final request = _accessibilityRequest;
    if (request == null) return;
    _accessibilityRequest = null;
    accessibilityRequestPending = false;
    request.complete(result);
    _accessibilityChanged();
  }
}

class AppScreenAccess extends ValueNotifier<bool> {
  AppScreenAccess(this.controller) : super(false);
  final ChatController controller;
  bool openingSettings = false;
  Future<String?>? _pending;

  final _clients = <bool Function()>[];

  String? _waitingId;
  Completer<String?>? _decision;

  Future<String?> request({bool Function()? active}) {
    if (active == null && _waitingId != null) {
      ApprovalCenterStore.announce(_waitingId!);
    }
    _clients.add(active ?? () => true);
    return _pending ??= _request().whenComplete(() {
      _clients.clear();
      _pending = null;
    });
  }

  bool get _active => _clients.any((client) => client());

  Future<void> revoke() async {
    await controller._platform.setScreenAccess(false);
    value = false;
  }

  Future<String?> _request() async {
    await controller.refreshCapabilities();
    final access = controller.capabilities.firstWhere(
      (c) => c.id == 'android.accessibility',
    );
    if (!_active) return '操作已取消';
    if (access.availability == CapabilityAvailability.permissionRequired) {
      final returned = Completer<void>();
      final listener = AppLifecycleListener(
        onResume: () {
          if (!returned.isCompleted) returned.complete();
        },
      );
      openingSettings = true;
      try {
        await controller.openAccessibilitySettings();
        await returned.future.timeout(
          const Duration(seconds: 90),
          onTimeout: () {},
        );
        if (!returned.isCompleted) return '等待开启无障碍服务超时';
      } finally {
        listener.dispose();
        openingSettings = false;
      }
      await controller.refreshCapabilities();
    }
    final current = controller.capabilities.firstWhere(
      (c) => c.id == 'android.accessibility',
    );
    if (!_active) return '操作已取消';
    if (!current.isAvailable) return current.reason;
    if (value) return null;
    final id = await controller.approvalCenter.requestScreenAccess();
    if (value) return null;
    final decision = Completer<String?>();
    _waitingId = id;
    _decision = decision;
    ApprovalCenterStore.announce(id);
    try {
      // Only the current tool invocation stops waiting. The approval stays pending.
      final result = await decision.future.timeout(
        const Duration(seconds: 60),
        onTimeout: () => '本次操作已停止，屏幕操作申请仍可在审批中心处理。',
      );
      return _active ? result : '操作已取消';
    } finally {
      _waitingId = null;
      _decision = null;
    }
  }

  Future<void> decide(String id, String choice) async {
    final approved = choice == 'always';
    await controller._store.database.transaction((txn) async {
      final changed = await txn.update(
        'approval_requests',
        {
          'status': approved ? 'approved' : 'denied',
          'scope': approved ? 'always' : null,
          'resolved_at': DateTime.now().microsecondsSinceEpoch,
        },
        where: "id = ? AND kind = 'screenAccess' AND status = 'pending'",
        whereArgs: [id],
      );
      if (changed == 0) throw StateError('此申请已处理');
      if (approved) await controller._platform.setScreenAccess(true);
    });
    if (approved) value = true;
    if (_waitingId == id) {
      _decision!.complete(approved ? null : '用户拒绝了屏幕操作');
    }
  }
}
