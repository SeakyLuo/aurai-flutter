part of 'camera_call_page.dart';

extension _CallVideoWindow on _CallState {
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
            if (videoActive)
              videoPreview()
            else ...[
              voiceBackground(ui.lerpDouble(44, 14, t)!),
              if (fade > 0) Opacity(opacity: fade, child: voicePreview()),
            ],
            if (videoActive && t == 1 && drawLocalCanvas)
              CallCanvasLayer(board),
            if (videoActive)
              if (call?.tiger case final tiger?)
                Positioned(
                  top: ui.lerpDouble(
                    MediaQuery.paddingOf(context).top + 76,
                    6,
                    t,
                  ),
                  left: ui.lerpDouble(
                    MediaQuery.paddingOf(context).left + 16,
                    6,
                    t,
                  ),
                  child: IgnorePointer(
                    child: TigerPortrait(
                      tiger: tiger,
                      color: contact.sender.avatarColor,
                      size: (rect.shortestSide * .31).clamp(0.0, 116.0),
                      window: true,
                    ),
                  ),
                ),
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
