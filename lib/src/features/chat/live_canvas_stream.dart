part of 'camera_call_page.dart';

class _LiveCanvasStream {
  _LiveCanvasStream(this.board, this.view, this.animate, this.onError);
  static const _channel = MethodChannel('aurai/camera_overlay');
  final CallCanvas board;
  final rtc.RTCVideoRenderer view;
  final bool animate;
  final VoidCallback onError;
  bool stopped = false, busy = false, dirty = false, painted = false;
  Timer? tick, restore;
  bool raw = false;

  void inspectOriginal(VoidCallback changed) {
    raw = true;
    changed();
    update();
    restore?.cancel();
    restore = Timer(const Duration(seconds: 2), () {
      raw = false;
      changed();
      update();
    });
  }

  double aspect = 0;

  late final String track;
  Future<void> attach(String id) {
    track = id;
    return _channel.invokeMethod<void>('attach', {'track': id});
  }

  Future<CameraSample?> snapshot() async {
    final data = await _channel.invokeMapMethod<String, dynamic>('snapshot', {
      'track': track,
    });
    if (data == null || stopped) return null;
    final raw = CameraImage.fromPlatformData(data);
    final rotation = data['rotation'] as int;
    final ratio = rotation % 180 == 0
        ? raw.width / raw.height
        : raw.height / raw.width;
    return CameraSample(raw, rotation, false, ratio);
  }

  void start() {
    board.addListener(update);
    view.addListener(resize);
    resize();
  }

  void resize() {
    if (view.videoHeight == 0 || aspect == view.value.aspectRatio) return;
    aspect = view.value.aspectRatio;
    update();
  }

  Future<void> update() async {
    if (stopped || aspect == 0) return;
    if (busy) {
      dirty = true;
      return;
    }
    busy = true;
    tick?.cancel();
    try {
      if (raw || board.isEmpty) {
        if (painted)
          await _channel.invokeMethod<void>('paint', {'track': track});
        painted = false;
        return;
      }
      final width = aspect < 1 ? (720 * aspect).round() : 720;
      final height = aspect < 1 ? 720 : (720 / aspect).round();
      final bytes = await board.raster(width, height, animate: animate);
      if (stopped || dirty) return;
      await _channel.invokeMethod<void>('paint', {
        'track': track,
        'width': width,
        'height': height,
        'rgba': bytes,
      });
      painted = true;
      if (!stopped && animate && board.hasAnimation) {
        tick = Timer(const Duration(milliseconds: 83), update);
      }
    } on Object {
      if (!stopped) onError();
    } finally {
      busy = false;
      if (dirty && !stopped) {
        dirty = false;
        unawaited(update());
      }
    }
  }

  Future<void> close() async {
    stopped = true;
    restore?.cancel();
    tick?.cancel();
    board.removeListener(update);
    view.removeListener(resize);
    await _channel.invokeMethod<void>('detach', {'track': track});
  }
}
