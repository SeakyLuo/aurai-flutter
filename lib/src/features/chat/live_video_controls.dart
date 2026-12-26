part of 'camera_call_page.dart';

extension _LiveVideoControls on _CallState {
  bool get drawLocalCanvas => liveCanvas == null || liveCanvas!.raw;

  String inspectOriginal() {
    final stream = liveCanvas;
    if (stream == null) return '相机未开启';
    if (board.isEmpty) return '当前已是相机原图';
    stream.inspectOriginal(() => change(() {}));
    return '接下来两秒视频是相机原图，随后自动恢复画布。';
  }

  bool get videoActive => camera != null || renderer != null;

  Widget videoPreview() {
    final view = renderer;
    if (view == null) return preview(camera!);
    return rtc.RTCVideoView(
      view,
      mirror: false,
      objectFit: rtc.RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
    );
  }

  Future<void> releaseLive(
    LiveCall? live,
    rtc.MediaStream stream,
    rtc.RTCVideoRenderer? preview,
    bool screen,
    _LiveCanvasStream? overlay,
  ) async {
    try {
      await overlay?.close();
      if (live != null && !live.closed) await live.video.replaceTrack(null);
    } finally {
      try {
        await stream.getVideoTracks().single.stop();
        await stream.dispose();
        await preview?.dispose();
      } finally {
        if (screen) await releaseScreen();
      }
    }
    if (live != null && !live.closed) await live.source('关闭');
  }

  Future<void> changeSource({bool screen = false, bool flip = false}) async {
    final session = call!;
    final live = session is LiveCall ? session : null;
    if (started == null || switching) return;
    final off = screen ? sharing : renderer != null && !flip;
    final front = flip && !frontLens;
    change(() => closeLens(flip: flip));
    if (off) return;
    final token = version;
    change(() => switching = true);
    rtc.MediaStream? next;
    rtc.RTCVideoRenderer? view;
    _LiveCanvasStream? overlay;
    var service = false;
    try {
      await releasing;
      if (token != version) return;
      if (live != null &&
          await live.videoTrack.getCurrentDirection() !=
              rtc.TransceiverDirection.SendOnly) {
        if (token == version) notice('当前通话不支持视频，仍可继续语音通话');
        return;
      }
      if (token != version) return;
      final control = screen && await phonePermission();
      if (token != version) return;
      if (screen) {
        if (!await rtc.Helper.requestCapturePermission(
              fullScreenOnly: control,
            ) ||
            token != version)
          return;
        await projectionChannel.invokeMethod<void>('start', {'video': true});
        service = true;
        if (token != version) return;
        next = await rtc.navigator.mediaDevices.getDisplayMedia({
          'audio': false,
          'video': true,
        });
      } else {
        next = await rtc.navigator.mediaDevices.getUserMedia({
          'audio': false,
          'video': {
            'facingMode': front ? 'user' : 'environment',
            'width': 1280,
            'height': 720,
            'frameRate': 15,
          },
        });
        view = rtc.RTCVideoRenderer();
        await view.initialize();
        view.srcObject = next;
        if (!speaker && token == version) await sound(true);
      }
      if (token != version) return;
      final track = next.getVideoTracks().single;
      track.onEnded = () {
        if (token == version) change(closeLens);
      };
      if (view != null && (Platform.isAndroid || Platform.isIOS)) {
        overlay = _LiveCanvasStream(
          board,
          view,
          !MediaQuery.disableAnimationsOf(context),
          () {
            if (token != version) return;
            change(closeLens);
            notice('画布合成失败，已关闭镜头，语音通话继续');
          },
        );
        await overlay.attach(track.id!);
        if (token != version) return;
      }

      await live?.video.replaceTrack(track);
      if (token != version) return;
      await live?.source(
        screen
            ? (control ? '用户共享屏幕，手机操作已开启' : '用户共享屏幕，仅可观看')
            : front
            ? '前置相机'
            : '后置相机',
      );
      if (token != version) return;
      change(() {
        sharing = screen;
        session.phone?.setEnabled(control);
        frontLens = front;
        liveCanvas = overlay;
        overlay?.start();
        if (!screen && (Platform.isAndroid || Platform.isIOS)) {
          zoom = _CameraZoom((level) => rtc.Helper.setZoom(track, level));
        }
        renderer = view;
        liveStream = next;
      });
      if (!screen) unawaited(prepareCameraWindow());
      showCallControls();
    } on Object {
      if (token == version) notice(screen ? '无法共享屏幕，仍可语音通话' : '无法打开镜头，仍可语音通话');
    } finally {
      if (next != null && next != liveStream) {
        await releaseLive(live, next, view, screen, overlay);
      } else if (service && next == null) {
        await releaseScreen();
      }
      if (token == version) change(() => switching = false);
    }
  }
}
