part of 'camera_call_page.dart';

const _callShade = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [
    Colors.black45,
    Colors.transparent,
    Colors.transparent,
    Color(0xcd000000),
  ],
  stops: [0, .23, .55, 1],
);

enum CallSymbol {
  speakerOff,
  speaker,
  collapse,
  phone,
  end,
  flip,
  muted,
  video,
  off,
}

class CallGlyph extends StatelessWidget {
  const CallGlyph(this.symbol, {super.key, this.size = 22, this.color});
  final CallSymbol symbol;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _Glyph(symbol, color ?? Theme.of(context).colorScheme.onSurface),
  );
}

class _Glyph extends CustomPainter {
  _Glyph(this.symbol, this.color);
  final CallSymbol symbol;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.65
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = color;
    final slash =
        symbol == CallSymbol.speakerOff ||
        symbol == CallSymbol.muted ||
        symbol == CallSymbol.off;
    if (slash) {
      canvas.save();
      canvas.clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(const Rect.fromLTWH(-4, -4, 32, 32))
          ..moveTo(-3, 0)
          ..lineTo(0, -3)
          ..lineTo(27, 24)
          ..lineTo(24, 27)
          ..close(),
        doAntiAlias: true,
      );
    }
    switch (symbol) {
      case CallSymbol.speakerOff:
      case CallSymbol.speaker:
        canvas.drawPath(
          Path()
            ..moveTo(3, 7)
            ..lineTo(6, 7)
            ..lineTo(10, 3.5)
            ..quadraticBezierTo(13, 1.5, 13, 5)
            ..lineTo(13, 19)
            ..quadraticBezierTo(13, 22.5, 10, 20.5)
            ..lineTo(6, 17)
            ..lineTo(3, 17)
            ..quadraticBezierTo(1, 17, 1, 15)
            ..lineTo(1, 9)
            ..quadraticBezierTo(1, 7, 3, 7)
            ..close(),
          fill,
        );
        for (final radius in [5.0, 9.0]) {
          canvas.drawArc(
            Rect.fromCircle(center: const Offset(13, 12), radius: radius),
            -.75,
            1.5,
            false,
            p,
          );
        }
      case CallSymbol.collapse:
        canvas.drawPath(
          Path()
            ..moveTo(3, 21)
            ..lineTo(10, 14)
            ..moveTo(4, 14)
            ..lineTo(10, 14)
            ..lineTo(10, 20)
            ..moveTo(21, 3)
            ..lineTo(14, 10)
            ..moveTo(14, 4)
            ..lineTo(14, 10)
            ..lineTo(20, 10),
          p,
        );
      case CallSymbol.phone:
      case CallSymbol.end:
        if (symbol == CallSymbol.end) {
          canvas.drawPath(
            Path()
              ..moveTo(1, 14)
              ..cubicTo(1, 3, 23, 3, 23, 14)
              ..quadraticBezierTo(23, 17, 20.5, 16.5)
              ..lineTo(17, 15.6)
              ..quadraticBezierTo(15.5, 15.2, 15.5, 14)
              ..lineTo(15.5, 12)
              ..quadraticBezierTo(12, 11.3, 8.5, 12)
              ..lineTo(8.5, 14)
              ..quadraticBezierTo(8.5, 15.2, 7, 15.6)
              ..lineTo(3.5, 16.5)
              ..quadraticBezierTo(1, 17, 1, 14)
              ..close(),
            fill,
          );
          return;
        }
        canvas.drawPath(
          Path()
            ..moveTo(5, 3)
            ..lineTo(8, 3)
            ..quadraticBezierTo(9, 3, 9.3, 4.5)
            ..lineTo(10, 8)
            ..lineTo(8, 10.4)
            ..quadraticBezierTo(10, 14, 13.6, 16)
            ..lineTo(16, 14)
            ..lineTo(20, 15)
            ..quadraticBezierTo(21, 15.2, 21, 16.5)
            ..lineTo(21, 19)
            ..quadraticBezierTo(21, 21, 18.5, 21)
            ..cubicTo(11, 21, 3, 13, 3, 5)
            ..quadraticBezierTo(3, 3, 5, 3)
            ..close(),
          p,
        );
      case CallSymbol.muted:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(7.5, 1.5, 9, 13),
            const Radius.circular(4.5),
          ),
          fill,
        );
        canvas.drawPath(
          Path()
            ..moveTo(5, 10)
            ..cubicTo(5, 20, 19, 20, 19, 10)
            ..moveTo(12, 18)
            ..lineTo(12, 22),
          p,
        );
      case CallSymbol.flip:
        canvas.drawArc(const Rect.fromLTWH(4, 4, 16, 16), 3.45, 2.6, false, p);
        canvas.drawArc(const Rect.fromLTWH(4, 4, 16, 16), .31, 2.6, false, p);
        canvas.drawPath(
          Path()
            ..moveTo(19.8, 6)
            ..lineTo(19.8, 10.3)
            ..lineTo(15.4, 10.3)
            ..moveTo(4.2, 18)
            ..lineTo(4.2, 13.7)
            ..lineTo(8.6, 13.7),
          p,
        );
      case CallSymbol.video:
      case CallSymbol.off:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(2, 5, 13, 14),
            const Radius.circular(3),
          ),
          fill,
        );
        canvas.drawPath(
          Path()
            ..moveTo(17, 9)
            ..lineTo(22, 6)
            ..lineTo(22, 18)
            ..lineTo(17, 15)
            ..close(),
          fill,
        );
    }
    if (slash) {
      canvas.restore();
      canvas.drawLine(const Offset(3, 3), const Offset(21, 21), p);
    }
  }

  @override
  bool shouldRepaint(_Glyph old) => old.symbol != symbol || old.color != color;
}

extension _CallControls on _CallState {
  Widget button(
    CallSymbol icon,
    String title,
    VoidCallback? tap, {
    Color? fill,
    bool selected = false,
    bool showTitle = true,
    double diameter = 64,
  }) {
    final color = selected ? Colors.black : Colors.white;
    return Semantics(
      button: true,
      label: title,
      toggled: icon == CallSymbol.end ? null : selected,
      enabled: tap != null,
      child: ExcludeSemantics(
        child: Opacity(
          opacity: tap == null ? 0.42 : 1,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Material(
                shape: const CircleBorder(),
                color:
                    fill ?? (selected ? Colors.white : const Color(0x26ffffff)),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: tap,
                  child: SizedBox.square(
                    dimension: diameter,
                    child: Center(
                      child: CallGlyph(
                        icon,
                        color: color,
                        size: diameter * .43,
                      ),
                    ),
                  ),
                ),
              ),
              if (showTitle)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    title,
                    style: const TextStyle(fontSize: 13, color: Colors.white),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget preview(CameraController current) => FittedBox(
    fit: BoxFit.cover,
    clipBehavior: Clip.hardEdge,
    child: SizedBox.fromSize(
      size: viewport.height > viewport.width
          ? current.value.previewSize!.flipped
          : current.value.previewSize!,
      child: CameraPreview(current),
    ),
  );

  Widget controlFade(Widget child, {bool persistent = false}) {
    final visible = persistent || windowActions;
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 180),
        child: child,
      ),
    );
  }

  Widget callShade() => const IgnorePointer(
    child: DecoratedBox(decoration: BoxDecoration(gradient: _callShade)),
  );

  Widget voiceBackground(double blur) => Stack(
    fit: StackFit.expand,
    children: [
      ImageFiltered(
        imageFilter: ui.ImageFilter.blur(
          sigmaX: blur,
          sigmaY: blur,
          tileMode: TileMode.clamp,
        ),
        child: FittedBox(
          fit: BoxFit.cover,
          child: MemberAvatar(
            sender: contact.sender,
            size: 180,
            borderRadius: BorderRadius.zero,
          ),
        ),
      ),
      const ColoredBox(color: Color(0x4808111c)),
      callShade(),
    ],
  );

  Widget layout(BuildContext context) {
    final flip =
        Platform.isAndroid ||
        call is LiveCall ||
        devices.any((d) => d.lensDirection == CameraLensDirection.front) &&
            devices.any((d) => d.lensDirection == CameraLensDirection.back);
    return DefaultTextStyle(
      style: const TextStyle(color: Colors.white, fontSize: 15),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (videoActive && drawLocalCanvas) CallCanvasLayer(board),
          Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (_) => windowTimer?.cancel(),
            onPointerUp: (_) => scheduleWindowHide(),
            onPointerCancel: (_) => scheduleWindowHide(),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: windowActions ? hideCallControls : showCallControls,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Semantics(
                    label: windowActions ? '隐藏通话控件' : '显示通话控件',
                    button: true,
                    onTap: windowActions ? hideCallControls : showCallControls,
                  ),
                  if (videoActive) controlFade(callShade()),
                  SafeArea(
                    child: LayoutBuilder(
                      builder: (_, box) => controls(box.maxHeight < 550, flip),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
