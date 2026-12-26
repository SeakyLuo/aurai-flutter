part of 'camera_call_page.dart';

/// Keep one camera request in flight and coalesce moves to the latest scale.
class _CameraZoom {
  _CameraZoom(this.apply, {this.maximum = double.infinity});
  final Future<void> Function(double) apply;
  final double maximum;
  final points = <int, Offset>{};
  double requested = 1, applied = 1;
  bool busy = false, closed = false;

  Completer<void>? nextFrame;

  void frameArrived() {
    nextFrame?.complete();
    nextFrame = null;
  }

  void close() {
    closed = true;
    frameArrived();
  }

  double get span => (points.values.first - points.values.last).distance;

  void down(PointerDownEvent event) {
    points[event.pointer] = event.position;
  }

  void up(PointerEvent event) {
    points.remove(event.pointer);
  }

  Future<void> move(PointerMoveEvent event) async {
    if (!points.containsKey(event.pointer)) return;
    final before = span;
    points[event.pointer] = event.position;
    if (points.length != 2 || before == 0) return;
    requested = (requested * span / before).clamp(1.0, maximum);
    await flush();
  }

  Future<void> flush() async {
    if (busy) return;
    busy = true;
    try {
      while (!closed && requested != applied) {
        final target = requested;
        await apply(target);
        applied = target;
      }
    } catch (_) {
      requested = applied;
      rethrow;
    } finally {
      busy = false;
    }
  }
}

extension _ZoomControls on _CallState {
  Future<({bool changed, String message})> adjustCamera(
    double value,
    bool relative,
  ) async {
    ({bool changed, String message}) unchanged(String message) =>
        (changed: false, message: message);
    final lens = zoom;
    if (lens == null || sharing) return unchanged('摄像头未开启或未就绪，无法变焦。');
    if (lens.busy || lens.nextFrame != null || lens.points.length >= 2)
      return unchanged('用户正在调整镜头，请保持当前倍率。');
    final target = (relative ? value * lens.applied : value).clamp(
      1.0,
      lens.maximum,
    );
    if (target == lens.applied) return unchanged('已在当前倍率或镜头极限，无需重复调整。');
    lens.requested = target;
    await lens.flush();
    if (lens.closed || lens.applied != target) return unchanged('镜头已切换或用户已接管。');
    if (camera != null) {
      sample = null;
      final ready = Completer<void>();
      lens.nextFrame = ready;
      await ready.future.timeout(
        const Duration(seconds: 2),
        onTimeout: () {
          lens.nextFrame = null;
        },
      );
    }
    return (
      changed: true,
      message: lens.maximum.isFinite
          ? '已调整至 $target 倍。'
          : '已请求 $target 倍，实际倍率受硬件限制，以最新视频为准。',
    );
  }

  void touchCamera(PointerDownEvent event) {
    final lens = zoom;
    if (lens == null || small || aiMain) return;
    lens.down(event);
    if (lens.points.length == 2) {
      edgeStart = null;
      lens.requested = lens.applied;
      call?.invalidate();
    }
  }

  Future<void> pinchCamera(PointerMoveEvent event) async {
    final lens = zoom;
    if (lens == null || small || aiMain) return;
    try {
      await lens.move(event);
    } on Object {
      if (zoom != lens) return;
      lens.points.clear();
      lens.requested = lens.applied;
      notice('当前镜头无法缩放');
    }
  }
}
