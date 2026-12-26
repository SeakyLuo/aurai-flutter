part of 'call_canvas.dart';

class _VectorPath implements PathProxy {
  final path = Path()..fillType = PathFillType.evenOdd;
  @override
  void moveTo(double x, double y) => path.moveTo(x, y);
  @override
  void lineTo(double x, double y) => path.lineTo(x, y);
  @override
  void close() => path.close();
  @override
  void cubicTo(
    double x1,
    double y1,
    double x2,
    double y2,
    double x3,
    double y3,
  ) => path.cubicTo(x1, y1, x2, y2, x3, y3);

  static Path? parse(Object? d) {
    if (d is! String || d.isEmpty || d.length > 4096) return null;
    final output = _VectorPath();
    try {
      writeSvgPathDataToPath(d, output);
    } on StateError {
      return null;
    } on FormatException {
      return null;
    } on RangeError {
      return null;
    }
    final bounds = output.path.getBounds();
    if (!bounds.isFinite || bounds.longestSide == 0) return null;
    return output.path;
  }
}

class _Drawing extends CustomPainter {
  _Drawing(this.items);
  final List<_Element> items;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (final item in items) {
      final origin = item.project(Offset.zero, size);
      final extent = item.project(const Offset(1, 1), size) - origin;
      final unit = math.min(extent.dx, extent.dy) / 360;
      if (item.path case final path?) {
        final transform = Matrix4.diagonal3Values(
          extent.dx / 1000,
          extent.dy / 1000,
          1,
        )..setTranslationRaw(origin.dx, origin.dy, 0);
        final projected = path.transform(transform.storage);
        if (item.fill case final fill?)
          canvas.drawPath(projected, Paint()..color = fill);
        if (item.stroke > 0)
          canvas.drawPath(
            projected,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeJoin = StrokeJoin.round
              ..strokeCap = StrokeCap.round
              ..strokeWidth = item.stroke * unit
              ..color = item.color,
          );
      } else {
        final painter = TextPainter(
          text: TextSpan(
            text: item.text,
            style: TextStyle(
              color: item.color,
              fontSize: item.fontSize * unit,
              height: 1.15,
            ),
          ),
          textDirection: TextDirection.ltr,
          textAlign: item.align,
        )..layout();
        final dx = switch (item.align) {
          TextAlign.center => painter.width / 2,
          TextAlign.right => painter.width,
          _ => 0.0,
        };
        painter.paint(canvas, item.project(item.a, size) - Offset(dx, 0));
        painter.dispose();
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Drawing old) => !listEquals(items, old.items);
}
