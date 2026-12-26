part of 'camera_call_page.dart';

extension _PhoneControls on _CallState {
  Future<void> enableBackgroundVoice() async {
    try {
      final allowed = await widget.controller.requestNotificationPermission();
      if (finished || !mounted) return;
      if (!allowed) {
        notice('开启通知权限后可在后台继续语音通话', settings: true);
        return;
      }
      final avatar = await AuraiPlatform.instance.notificationAvatar(origin.id);
      if (finished || !mounted) return;
      final background = await _floatingBackground(avatar);
      if (finished || !mounted) return;
      await projectionChannel.invokeMethod<void>('identity', {
        'background': background,
        'name': contact.sender.displayName,
        'avatar': avatar,
        'started': started!.millisecondsSinceEpoch,
        'muted': muted,
      });
      if (finished) return;
      if (!sharing) await projectionChannel.invokeMethod<void>('voice');
      if (finished || !mounted) {
        await projectionChannel.invokeMethod<void>('stop');
        return;
      }
      backgroundVoice = true;
      if (videoActive) await prepareCameraWindow();
      if (small && !videoActive) await offerFloatingCall();
    } on PlatformException {
      if (mounted && !finished) notice('无法开启后台通话');
    }
  }

  Future<void> offerFloatingCall() async {
    if (offeredFloatingCall) return;
    offeredFloatingCall = true;
    if (await Permission.systemAlertWindow.isGranted ||
        finished ||
        (!small && !videoActive))
      return;
    AppToasts.show(
      SnackBar(
        content: const Text('允许悬浮窗后，切到其他应用也能看到通话小窗'),
        action: SnackBarAction(
          label: '去开启',
          onPressed: () async {
            if (!finished) await AuraiPlatform.instance.openOverlaySettings();
          },
        ),
      ),
    );
  }

  Future<void> releaseScreen() async {
    if (finished) return;
    await projectionChannel.invokeMethod<void>(
      backgroundVoice ? 'voice' : 'stop',
    );
  }

  void toggleMute() {
    change(() => muted = !muted);
    call!.mute(muted);
    if (Platform.isAndroid) {
      unawaited(projectionChannel.invokeMethod<void>('muted', muted));
    }
  }

  Future<void> prepareCameraWindow() async {
    if (!Platform.isAndroid || !backgroundVoice) return;
    final token = version;
    final enabled = await projectionChannel.invokeMethod<bool>(
      'cameraCall',
      liveStream!.getVideoTracks().single.id,
    );
    if (!mounted || finished || token != version) return;
    backgroundCamera = enabled == true;
    if (!backgroundCamera && !offeredFloatingCall) {
      await offerFloatingCall();
    }
  }

  void watchPhone() {
    widget.controller.screenAccess.addListener(permissionChanged);
    projectionChannel.setMethodCallHandler((event) async {
      if (event.method == 'cameraUnavailable' && !finished && videoActive) {
        if (WidgetsBinding.instance.lifecycleState ==
            AppLifecycleState.resumed) {
          backgroundCamera = false;
        } else {
          change(closeLens);
        }
      }
      if (event.method == 'expandCall' && !finished) expand();
      if (event.method == 'toggleMute' && !finished) toggleMute();
      if (event.method == 'hangUp' && !finished) leaveCall();
    });
  }

  void permissionChanged() {
    if (widget.controller.screenAccess.value) return;
    phoneVersion++;
    call?.phone?.setEnabled(false);
    if ((sharing || switching) && !finished) change(closeLens);
  }

  Future<bool> phonePermission() async {
    if (!widget.controller.screenAccess.value) return false;
    final caps = await AuraiPlatform.instance.loadCapabilities();
    final ready = caps.any(
      (c) => c.id == 'android.accessibility' && c.isAvailable,
    );
    return ready;
  }

  Future<String?> startPhone(int ticket) async {
    if (finished || switching || started == null) return '通话状态已变化，操作已取消';
    if (videoActive) return '请先关闭摄像头再操作手机';
    final token = phoneVersion;
    bool cancelled() =>
        token != phoneVersion || ticket != call?.phone?.generation;
    final reason = await widget.controller.screenAccess.request(
      active: () => mounted && !finished && !cancelled(),
    );
    if (reason != null) return reason;
    await releasing;
    if (cancelled() || finished || switching || videoActive) return '操作已取消';
    await projectionChannel.invokeMethod<void>('start', {'video': false});
    if (cancelled()) {
      await releaseScreen();
      return '操作已取消';
    }
    sharing = true;
    return null;
  }
}

// Render once per call so the system overlay uses the same shading on all Android versions.
Future<Uint8List> _floatingBackground(Uint8List avatar) async {
  final image = await decodeImageFromList(avatar);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  const bounds = Rect.fromLTWH(0, 0, 108, 153);
  canvas.drawColor(Colors.black, BlendMode.src);
  canvas.drawImageRect(
    image,
    Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
    Rect.fromCenter(center: bounds.center, width: 153, height: 153),
    Paint()
      ..imageFilter = ui.ImageFilter.blur(
        sigmaX: 14,
        sigmaY: 14,
        tileMode: TileMode.clamp,
      ),
  );
  canvas.drawColor(const Color(0x4808111c), BlendMode.srcOver);
  canvas.drawRect(bounds, Paint()..shader = _callShade.createShader(bounds));
  final picture = recorder.endRecording();
  image.dispose();
  try {
    final background = await picture.toImage(108, 153);
    try {
      final data = (await background.toByteData(
        format: ui.ImageByteFormat.png,
      ))!;
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      background.dispose();
    }
  } finally {
    picture.dispose();
  }
}
