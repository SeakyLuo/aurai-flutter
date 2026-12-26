part of 'camera_call_page.dart';

class _TigerScene {
  const _TigerScene({
    this.mode = 'window',
    this.x = .85,
    this.y = .72,
    this.size = .36,
    this.opacity = 1,
  });
  final String mode;
  final double x, y, size, opacity;
}

extension _CallVideoWindow on _CallState {
  String setTigerScene(Map args) {
    if (!videoActive || sharing || switching) return '请在摄像头预览开启后使用同框，不能操作屏幕共享。';
    final mode = args['mode'];
    if (mode != 'window' && mode != 'hidden' && mode != 'together')
      return '请选择同框、隐藏或独立窗口';
    for (final key in ['x', 'y', 'size', 'opacity']) {
      if (!args.containsKey(key)) continue;
      final value = args[key];
      final min = key == 'size'
          ? .12
          : key == 'opacity'
          ? .1
          : 0;
      if (value is! num || value < min || value > 1)
        return '$key 必须在 $min 到 1 之间';
    }
    final old = tigerScene;
    double read(String key, double current) =>
        (args[key] as num?)?.toDouble() ?? current;
    change(() {
      aiMain = false;
      tigerScene = _TigerScene(
        mode: mode as String,
        x: read('x', old.x),
        y: read('y', old.y),
        size: read('size', old.size),
        opacity: read('opacity', old.opacity),
      );
    });
    if (mode == 'together') {
      board.placeTiger(
        call!.tiger!,
        (
          x: tigerScene.x,
          y: tigerScene.y,
          size: tigerScene.size,
          opacity: tigerScene.opacity,
        ),
        animate: !MediaQuery.disableAnimationsOf(context),
        previewAspect: () =>
            small ? paperSize.aspectRatio : viewport.aspectRatio,
      );
    } else {
      board.hideTiger();
    }
    return '摄像头合成画布已更新：$mode，x=${tigerScene.x}，y=${tigerScene.y}，size=${tigerScene.size}，opacity=${tigerScene.opacity}';
  }

  Rect windowBounds(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context);
    return Rect.fromLTRB(
      safe.left + 12,
      safe.top + 12,
      viewport.width - safe.right - 12,
      viewport.height - safe.bottom - keyboard.bottom - 12,
    );
  }

  Size get paperSize => viewport.height >= viewport.width
      ? const Size(210, 297)
      : const Size(297, 210);

  Size maxWindowSize(Rect bounds) => applyBoxFit(
    BoxFit.contain,
    paperSize,
    Size(
      bounds.width.clamp(0.0, viewport.width / 2),
      bounds.height.clamp(0.0, viewport.height / 2),
    ),
  ).destination;

  double maxWindowScale(Rect bounds) =>
      (maxWindowSize(bounds).shortestSide / 108).clamp(1.0, double.infinity);

  Rect videoRect(Rect bounds) {
    final limit = maxWindowSize(bounds);
    final shortSide = (108 * windowScale).clamp(0.0, limit.shortestSide);
    return windowAnchor.inscribe(paperSize * (shortSide / 210), bounds);
  }

  void moveWindow(Rect bounds, Rect rect, Offset delta) {
    double anchor(double position, double range, double previous) =>
        range <= 0 ? previous : (2 * position / range - 1).clamp(-1.0, 1.0);
    final offset = rect.topLeft + delta - bounds.topLeft;
    windowAnchor = Alignment(
      anchor(offset.dx, bounds.width - rect.width, windowAnchor.x),
      anchor(offset.dy, bounds.height - rect.height, windowAnchor.y),
    );
  }

  Widget videoWindow(Rect rect, Rect bounds, double t, Widget controls) {
    final tiger = call?.tiger;
    final showAi = aiMain && tiger != null;
    final side = (rect.shortestSide * .31).clamp(0.0, 116.0);
    final padding = MediaQuery.paddingOf(context);
    Widget cameraFeed() => Stack(
      fit: StackFit.expand,
      children: [videoPreview(), if (drawLocalCanvas) CallCanvasLayer(board)],
    );
    final fade = const Interval(.55, 1).transform(t);
    return Positioned.fromRect(
      rect: rect,
      child: Material(
        animationDuration: Duration.zero,
        color: Colors.black,
        borderRadius: BorderRadius.circular(15 * t),
        elevation: 10 * t,
        shadowColor: Colors.black54,
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (!videoActive) ...[
              voiceBackground(ui.lerpDouble(44, 14, t)!),
              if (fade > 0) Opacity(opacity: fade, child: voicePreview()),
            ] else if (showAi)
              TigerPortrait(
                tiger: tiger,
                color: contact.sender.avatarColor,
                size: rect.shortestSide,
                fullscreen: true,
              )
            else
              cameraFeed(),
            if (t < 1)
              IgnorePointer(
                ignoring: small,
                child: Opacity(
                  opacity: 1 - const Interval(0, .55).transform(t),
                  child: OverflowBox(
                    minWidth: viewport.width,
                    maxWidth: viewport.width,
                    minHeight: viewport.height,
                    maxHeight: viewport.height,
                    child: controls,
                  ),
                ),
              ),
            if (videoActive && tiger != null && tigerScene.mode == 'window')
              Positioned(
                top: ui.lerpDouble(padding.top + 76, 6, t),
                left: ui.lerpDouble(padding.left + 16, 6, t),
                width: side,
                height: side,
                child: Semantics(
                  button: true,
                  label: showAi ? '放大摄像头画面' : '放大 AI 画面',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: small
                        ? null
                        : () {
                            change(() => aiMain = !aiMain);
                            if (windowActions) scheduleWindowHide();
                          },
                    child: showAi
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(side * .18),
                            child: cameraFeed(),
                          )
                        : TigerPortrait(
                            tiger: tiger,
                            color: contact.sender.avatarColor,
                            size: side,
                            window: true,
                          ),
                  ),
                ),
              ),
            if (small && fade > 0)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: expand,
                onScaleStart: (_) {
                  gestureScale = windowScale.clamp(1.0, maxWindowScale(bounds));
                },
                onScaleUpdate: (event) => change(() {
                  moveWindow(bounds, videoRect(bounds), event.focalPointDelta);
                  windowScale = (gestureScale * event.scale).clamp(
                    1.0,
                    maxWindowScale(bounds),
                  );
                }),
                child: Semantics(label: '展开通话详情', button: true),
              ),
          ],
        ),
      ),
    );
  }

  void showCallControls() {
    if (!windowActions) change(() => windowActions = true);
    scheduleWindowHide();
  }

  void hideCallControls() {
    windowTimer?.cancel();
    change(() => windowActions = false);
  }

  void scheduleWindowHide() {
    windowTimer?.cancel();
    if (finished || small || !windowActions || started == null) return;
    windowTimer = Timer(const Duration(seconds: 5), hideCallControls);
  }
}
