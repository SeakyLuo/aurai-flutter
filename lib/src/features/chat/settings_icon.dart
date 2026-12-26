import 'package:flutter/material.dart';
import 'wrench_painter.dart';

Color settingsIconColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? Theme.of(context).colorScheme.onSurfaceVariant
    : const Color(0xff222222);

enum SettingsIconType {
  discover,
  home,
  star,
  starFilled,
  tools,
  permission,
  data,
  contacts,
  add,
  remove,
  memory,
  skills,
  personalization,
  personalInfo,
  note,
  info,
  balance,
  coins,
  appearance,
  language,
  notifications,
  model,
  modelProvider,
  modelSettings,
  git,
  device,
  chevron,
  chevronDown,
  back,
  check,
  link,
  reset,
  fastReasoning,
  tasks,
  execution,
  taskList,
  job,
  goal,
  filter,
  sort,
  drag,
  more,
  field,
  play,
  sound,
  eye,
  eyeOff,
  restrictedVisibility,
  grid,
  list,
  selectCircle,
  fullscreen,
  split,
}

class SettingsIcon extends StatelessWidget {
  const SettingsIcon({super.key, required this.type, this.color});

  final SettingsIconType type;
  final Color? color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size.square(24),
    painter: _SettingsIconPainter(type, color ?? settingsIconColor(context)),
  );
}

class _SettingsIconPainter extends CustomPainter {
  const _SettingsIconPainter(this.type, this.color);
  final Color color;

  final SettingsIconType type;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.65
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    switch (type) {
      case SettingsIconType.execution:
        canvas.drawLine(const Offset(6, 7), const Offset(6, 10), pen);
        canvas.drawLine(const Offset(6, 14), const Offset(6, 17), pen);
        for (final y in [5.0, 12.0, 19.0]) {
          canvas.drawCircle(Offset(6, y), 2, pen);
          canvas.drawLine(Offset(11, y), Offset(y == 12 ? 18 : 20, y), pen);
        }
      case SettingsIconType.note:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(5, 3, 15, 18),
            const Radius.circular(2.5),
          ),
          pen,
        );
        canvas.drawLine(const Offset(8.5, 3), const Offset(8.5, 21), pen);
        for (final y in [7.0, 12.0, 17.0]) {
          canvas.drawLine(Offset(3.5, y), Offset(6.5, y), pen);
        }
        canvas.drawLine(const Offset(11.5, 8), const Offset(17, 8), pen);
        canvas.drawLine(const Offset(11.5, 12), const Offset(17, 12), pen);
        canvas.drawLine(const Offset(11.5, 16), const Offset(15, 16), pen);
      case SettingsIconType.sound:
        canvas.drawPath(
          Path()
            ..moveTo(10, 8)
            ..lineTo(6, 8)
            ..quadraticBezierTo(4.5, 8, 4.5, 9.5)
            ..lineTo(4.5, 14.5)
            ..quadraticBezierTo(4.5, 16, 6, 16)
            ..lineTo(10, 16)
            ..lineTo(14, 19.5)
            ..lineTo(14, 4.5)
            ..close()
            ..moveTo(17, 8.5)
            ..cubicTo(19, 10.3, 19, 13.7, 17, 15.5)
            ..moveTo(20, 5.5)
            ..cubicTo(23.5, 9, 23.5, 15, 20, 18.5),
          pen,
        );
      case SettingsIconType.grid:
        for (final x in [3.5, 14.0]) {
          for (final y in [3.5, 14.0]) {
            canvas.drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromLTWH(x, y, 6.5, 6.5),
                const Radius.circular(1.6),
              ),
              pen,
            );
          }
        }
      case SettingsIconType.list:
        for (final y in [5.5, 12.0, 18.5]) {
          canvas.drawCircle(Offset(4.5, y), 1.1, Paint()..color = color);
          canvas.drawLine(Offset(9, y), Offset(20, y), pen);
        }
      case SettingsIconType.fullscreen:
        canvas.drawPath(
          Path()
            ..moveTo(9, 4)
            ..lineTo(4, 4)
            ..lineTo(4, 9)
            ..moveTo(15, 4)
            ..lineTo(20, 4)
            ..lineTo(20, 9)
            ..moveTo(20, 15)
            ..lineTo(20, 20)
            ..lineTo(15, 20)
            ..moveTo(9, 20)
            ..lineTo(4, 20)
            ..lineTo(4, 15),
          pen,
        );
      case SettingsIconType.split:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(3, 4, 18, 16),
            const Radius.circular(3),
          ),
          pen,
        );
        canvas.drawLine(const Offset(12, 4), const Offset(12, 20), pen);
      case SettingsIconType.selectCircle:
        canvas.drawCircle(const Offset(12, 12), 9, pen);
        canvas.drawPath(
          Path()
            ..moveTo(7.8, 12)
            ..lineTo(10.7, 15)
            ..lineTo(16.5, 9),
          pen,
        );
      case SettingsIconType.home:
        canvas.drawPath(
          Path()
            ..moveTo(3, 11)
            ..lineTo(12, 3)
            ..lineTo(21, 11)
            ..moveTo(5, 9.3)
            ..lineTo(5, 21)
            ..lineTo(10, 21)
            ..lineTo(10, 15)
            ..lineTo(14, 15)
            ..lineTo(14, 21)
            ..lineTo(19, 21)
            ..lineTo(19, 9.3),
          pen,
        );
      case SettingsIconType.play:
        canvas.drawPath(
          Path()
            ..moveTo(8, 5)
            ..lineTo(19, 12)
            ..lineTo(8, 19)
            ..close(),
          pen,
        );
      case SettingsIconType.field:
        canvas.drawPath(
          Path()
            ..moveTo(8, 5)
            ..lineTo(4, 5)
            ..lineTo(4, 19)
            ..lineTo(8, 19)
            ..moveTo(16, 5)
            ..lineTo(20, 5)
            ..lineTo(20, 19)
            ..lineTo(16, 19)
            ..moveTo(9, 10)
            ..lineTo(15, 10)
            ..moveTo(9, 14)
            ..lineTo(13, 14),
          pen,
        );
      case SettingsIconType.more:
        pen.style = PaintingStyle.fill;
        for (final y in [5.0, 12.0, 19.0]) {
          canvas.drawCircle(Offset(12, y), 1.5, pen);
        }
      case SettingsIconType.discover:
        canvas.drawCircle(const Offset(12, 12), 9, pen);
        canvas.drawPath(
          Path()
            ..moveTo(15.8, 8.2)
            ..lineTo(13.5, 13.5)
            ..lineTo(8.2, 15.8)
            ..lineTo(10.5, 10.5)
            ..close(),
          pen,
        );
        break;
      case SettingsIconType.drag:
        canvas.drawLine(const Offset(5, 9), const Offset(19, 9), pen);
        canvas.drawLine(const Offset(5, 15), const Offset(19, 15), pen);

      case SettingsIconType.language:
        canvas.drawCircle(const Offset(12, 12), 9, pen);
        canvas.drawOval(const Rect.fromLTWH(8, 3, 8, 18), pen);
        canvas.drawLine(const Offset(3, 12), const Offset(21, 12), pen);
        break;
      case SettingsIconType.star:
      case SettingsIconType.starFilled:
        if (type == SettingsIconType.starFilled) pen.style = PaintingStyle.fill;
        canvas.drawPath(
          Path()
            ..moveTo(12, 3)
            ..lineTo(14.8, 8.7)
            ..lineTo(21, 9.6)
            ..lineTo(16.5, 14)
            ..lineTo(17.6, 20.2)
            ..lineTo(12, 17.3)
            ..lineTo(6.4, 20.2)
            ..lineTo(7.5, 14)
            ..lineTo(3, 9.6)
            ..lineTo(9.2, 8.7)
            ..close(),
          pen,
        );
      case SettingsIconType.data:
        canvas.drawOval(const Rect.fromLTWH(4, 3, 16, 6), pen);
        canvas.drawPath(
          Path()
            ..moveTo(4, 6)
            ..lineTo(4, 18)
            ..cubicTo(4, 22, 20, 22, 20, 18)
            ..lineTo(20, 6)
            ..moveTo(4, 12)
            ..cubicTo(4, 16, 20, 16, 20, 12),
          pen,
        );
      case SettingsIconType.restrictedVisibility:
        canvas.drawPath(
          Path()
            ..moveTo(2.5, 13)
            ..cubicTo(5, 4, 19, 4, 21.5, 13),
          pen,
        );
        canvas.drawCircle(const Offset(12, 14), 3.8, Paint()..color = color);
      case SettingsIconType.eye:
      case SettingsIconType.eyeOff:
        canvas.drawPath(
          Path()
            ..moveTo(2.5, 12)
            ..cubicTo(7, 4.5, 17, 4.5, 21.5, 12)
            ..cubicTo(17, 19.5, 7, 19.5, 2.5, 12),
          pen,
        );
        canvas.drawCircle(const Offset(12, 12), 2.7, pen);
        if (type == SettingsIconType.eyeOff) {
          canvas.drawLine(const Offset(4, 4), const Offset(20, 20), pen);
        }

      case SettingsIconType.permission:
        canvas.drawPath(
          Path()
            ..moveTo(12, 2.5)
            ..lineTo(20, 6)
            ..lineTo(20, 12)
            ..quadraticBezierTo(19, 18, 12, 21.5)
            ..quadraticBezierTo(5, 18, 4, 12)
            ..lineTo(4, 6)
            ..close(),
          pen,
        );
        canvas.drawPath(
          Path()
            ..moveTo(8, 11.5)
            ..lineTo(11, 14.5)
            ..lineTo(16, 9.5),
          pen,
        );
      case SettingsIconType.tools:
        WrenchPainter(color).paint(canvas, const Size.square(24));
      case SettingsIconType.contacts:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(5, 3, 15, 18),
            const Radius.circular(3),
          ),
          pen,
        );
        canvas.drawLine(const Offset(3, 7), const Offset(6, 7), pen);
        canvas.drawLine(const Offset(3, 12), const Offset(6, 12), pen);
        canvas.drawLine(const Offset(3, 17), const Offset(6, 17), pen);
        canvas.drawCircle(const Offset(12.5, 9), 2.2, pen);
        canvas.drawPath(
          Path()
            ..moveTo(9, 16)
            ..cubicTo(9, 12, 16, 12, 16, 16),
          pen,
        );
      case SettingsIconType.remove:
        canvas.drawLine(const Offset(4, 12), const Offset(20, 12), pen);
      case SettingsIconType.add:
        canvas.drawLine(const Offset(12, 4), const Offset(12, 20), pen);
        canvas.drawLine(const Offset(4, 12), const Offset(20, 12), pen);
      case SettingsIconType.skills:
        canvas.drawPath(
          Path()
            ..moveTo(5, 5)
            ..lineTo(9, 5)
            ..cubicTo(8, 1, 15, 1, 14, 5)
            ..lineTo(18, 5)
            ..quadraticBezierTo(20, 5, 20, 7)
            ..lineTo(20, 10)
            ..cubicTo(16, 9, 16, 16, 20, 15)
            ..lineTo(20, 18)
            ..quadraticBezierTo(20, 20, 18, 20)
            ..lineTo(14, 20)
            ..cubicTo(15, 16, 8, 16, 9, 20)
            ..lineTo(5, 20)
            ..quadraticBezierTo(3, 20, 3, 18)
            ..lineTo(3, 7)
            ..quadraticBezierTo(3, 5, 5, 5)
            ..close(),
          pen,
        );
      case SettingsIconType.personalInfo:
        canvas.drawCircle(const Offset(12, 7), 3.5, pen);
        canvas.drawPath(
          Path()
            ..moveTo(4, 20)
            ..cubicTo(4, 11, 20, 11, 20, 20),
          pen,
        );
      case SettingsIconType.info:
        canvas.drawCircle(const Offset(12, 12), 9, pen);
        canvas.drawLine(const Offset(12, 10.5), const Offset(12, 17), pen);
        canvas.drawCircle(const Offset(12, 7), .9, Paint()..color = color);
      case SettingsIconType.personalization:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(4, 3, 16, 18),
            const Radius.circular(3),
          ),
          pen,
        );
        canvas.drawPath(
          Path()
            ..moveTo(8, 8)
            ..lineTo(16, 8)
            ..moveTo(8, 12)
            ..lineTo(16, 12)
            ..moveTo(8, 16)
            ..lineTo(13, 16),
          pen,
        );
      case SettingsIconType.job:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(3, 7, 18, 14),
            const Radius.circular(2.5),
          ),
          pen,
        );
        canvas.drawPath(
          Path()
            ..moveTo(8, 7)
            ..lineTo(8, 5)
            ..quadraticBezierTo(8, 3, 10, 3)
            ..lineTo(14, 3)
            ..quadraticBezierTo(16, 3, 16, 5)
            ..lineTo(16, 7)
            ..moveTo(3, 13)
            ..lineTo(10.5, 13)
            ..moveTo(13.5, 13)
            ..lineTo(21, 13),
          pen,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(10.5, 11.5, 3, 4),
            const Radius.circular(.7),
          ),
          pen,
        );
      case SettingsIconType.tasks:
        canvas.drawCircle(const Offset(12, 12), 9, pen);
        canvas.drawPath(
          Path()
            ..moveTo(12, 6)
            ..lineTo(12, 12)
            ..lineTo(8.5, 15.5),
          pen,
        );
      case SettingsIconType.taskList:
        canvas.drawPath(
          Path()
            ..moveTo(8, 4.5)
            ..lineTo(6, 4.5)
            ..quadraticBezierTo(4, 4.5, 4, 6.5)
            ..lineTo(4, 19.5)
            ..quadraticBezierTo(4, 21.5, 6, 21.5)
            ..lineTo(18, 21.5)
            ..quadraticBezierTo(20, 21.5, 20, 19.5)
            ..lineTo(20, 6.5)
            ..quadraticBezierTo(20, 4.5, 18, 4.5)
            ..lineTo(16, 4.5),
          pen,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(8, 2, 8, 4.5),
            const Radius.circular(1.5),
          ),
          pen,
        );
        canvas.drawPath(
          Path()
            ..moveTo(7, 11)
            ..lineTo(8.2, 12.2)
            ..lineTo(10.3, 10)
            ..moveTo(13, 11)
            ..lineTo(17, 11)
            ..moveTo(7, 16.5)
            ..lineTo(8.2, 17.7)
            ..lineTo(10.3, 15.5)
            ..moveTo(13, 16.5)
            ..lineTo(17, 16.5),
          pen,
        );
      case SettingsIconType.goal:
        canvas.drawCircle(const Offset(12, 12), 8.5, pen);
        canvas.drawCircle(const Offset(12, 12), 4.5, pen);
        canvas.drawCircle(const Offset(12, 12), 1.2, Paint()..color = color);
      case SettingsIconType.sort:
        canvas.drawLine(const Offset(7, 4), const Offset(7, 20), pen);
        canvas.drawPath(
          Path()
            ..moveTo(4, 7)
            ..lineTo(7, 4)
            ..lineTo(10, 7),
          pen,
        );
        canvas.drawLine(const Offset(17, 4), const Offset(17, 20), pen);
        canvas.drawPath(
          Path()
            ..moveTo(14, 17)
            ..lineTo(17, 20)
            ..lineTo(20, 17),
          pen,
        );
        break;
      case SettingsIconType.filter:
        canvas.drawPath(
          Path()
            ..moveTo(3, 6)
            ..lineTo(21, 6)
            ..moveTo(6, 12)
            ..lineTo(18, 12)
            ..moveTo(10, 18)
            ..lineTo(14, 18),
          pen,
        );
      case SettingsIconType.link:
        canvas.drawPath(
          Path()
            ..moveTo(10, 8)
            ..lineTo(13, 5)
            ..cubicTo(17, 1, 23, 7, 19, 11)
            ..lineTo(16, 14)
            ..moveTo(8, 10)
            ..lineTo(5, 13)
            ..cubicTo(1, 17, 7, 23, 11, 19)
            ..lineTo(14, 16)
            ..moveTo(8, 16)
            ..lineTo(16, 8),
          pen,
        );
      case SettingsIconType.check:
        canvas.drawPath(
          Path()
            ..moveTo(5, 12)
            ..lineTo(10, 17)
            ..lineTo(19, 7),
          pen,
        );
      case SettingsIconType.fastReasoning:
        canvas.drawPath(
          Path()
            ..moveTo(13.5, 2.8)
            ..lineTo(4, 14)
            ..lineTo(10.5, 14)
            ..lineTo(9, 21.2)
            ..lineTo(20, 9)
            ..lineTo(13, 9)
            ..close(),
          pen,
        );
      case SettingsIconType.reset:
        canvas.drawPath(
          Path()
            ..moveTo(5, 9)
            ..cubicTo(6.2, 6, 8.8, 4.5, 12, 4.5)
            ..cubicTo(16.3, 4.5, 19.5, 7.8, 19.5, 12)
            ..cubicTo(19.5, 16.3, 16.3, 19.5, 12, 19.5)
            ..cubicTo(8.5, 19.5, 5.7, 17.3, 4.8, 14)
            ..moveTo(5, 4.5)
            ..lineTo(5, 9)
            ..lineTo(9.5, 9),
          pen,
        );
      case SettingsIconType.coins:
        canvas.drawOval(const Rect.fromLTWH(8, 2, 13, 6), pen);
        canvas.drawPath(
          Path()
            ..moveTo(8, 5)
            ..lineTo(8, 10)
            ..moveTo(21, 5)
            ..lineTo(21, 14)
            ..cubicTo(21, 15.7, 18, 17, 14, 17)
            ..moveTo(21, 9.5)
            ..cubicTo(21, 11.2, 18, 12.5, 14, 12.5),
          pen,
        );
        canvas.drawOval(const Rect.fromLTWH(2.5, 10, 11.5, 5.5), pen);
        canvas.drawPath(
          Path()
            ..moveTo(2.5, 12.75)
            ..lineTo(2.5, 19)
            ..cubicTo(2.5, 22.7, 14, 22.7, 14, 19)
            ..lineTo(14, 12.75)
            ..moveTo(2.5, 16)
            ..cubicTo(2.5, 19.7, 14, 19.7, 14, 16),
          pen,
        );
      case SettingsIconType.balance:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(3, 5, 18, 15),
            const Radius.circular(3),
          ),
          pen,
        );
        canvas.drawPath(
          Path()
            ..moveTo(21, 10)
            ..lineTo(16, 10)
            ..quadraticBezierTo(13, 10, 13, 13)
            ..quadraticBezierTo(13, 16, 16, 16)
            ..lineTo(21, 16),
          pen,
        );
        canvas.drawCircle(const Offset(16.5, 13), .8, Paint()..color = color);

      case SettingsIconType.memory:
        canvas.drawPath(
          Path()
            ..moveTo(12, 5)
            ..cubicTo(12, 1.5, 6.5, 1.5, 6.5, 5)
            ..cubicTo(3, 5, 2.2, 9, 4.3, 11)
            ..cubicTo(1.8, 14, 3.5, 17.5, 6.5, 17.5)
            ..cubicTo(6.5, 21.5, 12, 21.5, 12, 18)
            ..lineTo(12, 5)
            ..cubicTo(12, 1.5, 17.5, 1.5, 17.5, 5)
            ..cubicTo(21, 5, 21.8, 9, 19.7, 11)
            ..cubicTo(22.2, 14, 20.5, 17.5, 17.5, 17.5)
            ..cubicTo(17.5, 21.5, 12, 21.5, 12, 18)
            ..moveTo(6.5, 8)
            ..quadraticBezierTo(6.5, 11, 9, 11)
            ..moveTo(17.5, 8)
            ..quadraticBezierTo(17.5, 11, 15, 11)
            ..moveTo(6.5, 17.5)
            ..quadraticBezierTo(6.5, 14.5, 9, 14.5)
            ..moveTo(17.5, 17.5)
            ..quadraticBezierTo(17.5, 14.5, 15, 14.5),
          pen,
        );
      case SettingsIconType.appearance:
        canvas.drawPath(
          Path()
            ..moveTo(10, 3)
            ..cubicTo(5.8, 3.7, 3, 7.2, 3, 11.5)
            ..cubicTo(3, 16.5, 6.8, 20.5, 11.8, 20.5)
            ..cubicTo(16, 20.5, 19.5, 17.8, 20.5, 14)
            ..cubicTo(17.3, 15.3, 13.7, 14.6, 11.4, 12)
            ..cubicTo(9.1, 9.5, 8.6, 6, 10, 3)
            ..close()
            ..moveTo(17.5, 2.5)
            ..quadraticBezierTo(17.5, 6, 21, 6)
            ..quadraticBezierTo(17.5, 6, 17.5, 9.5)
            ..quadraticBezierTo(17.5, 6, 14, 6)
            ..quadraticBezierTo(17.5, 6, 17.5, 2.5)
            ..close(),
          pen,
        );
      case SettingsIconType.notifications:
        canvas.drawPath(
          Path()
            ..moveTo(6, 9)
            ..cubicTo(6, 5.7, 8.2, 3.5, 12, 3.5)
            ..cubicTo(15.8, 3.5, 18, 5.7, 18, 9)
            ..lineTo(18, 12)
            ..cubicTo(18, 14.2, 19.5, 15, 19.5, 16)
            ..quadraticBezierTo(19.5, 17, 18, 17)
            ..lineTo(6, 17)
            ..quadraticBezierTo(4.5, 17, 4.5, 16)
            ..cubicTo(4.5, 15, 6, 14.2, 6, 12)
            ..close()
            ..moveTo(9.5, 20)
            ..quadraticBezierTo(12, 22, 14.5, 20),
          pen,
        );
      case SettingsIconType.modelProvider:
        canvas.drawPath(
          Path()
            ..moveTo(12, 8)
            ..lineTo(12, 12)
            ..lineTo(5, 12)
            ..lineTo(5, 16)
            ..moveTo(12, 12)
            ..lineTo(19, 12)
            ..lineTo(19, 16),
          pen,
        );
        for (final center in [
          const Offset(12, 5.5),
          const Offset(5, 18.5),
          const Offset(19, 18.5),
        ]) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: center, width: 5, height: 5),
              const Radius.circular(1.5),
            ),
            pen,
          );
        }
      case SettingsIconType.modelSettings:
        for (final (y, x) in [(5.0, 8.0), (12.0, 16.0), (19.0, 10.0)]) {
          canvas.drawLine(Offset(3, y), Offset(x - 2, y), pen);
          canvas.drawLine(Offset(x + 2, y), Offset(21, y), pen);
          canvas.drawCircle(Offset(x, y), 2, pen);
        }
      case SettingsIconType.model:
        canvas.drawPath(
          Path()
            ..moveTo(4, 7)
            ..lineTo(7, 7)
            ..moveTo(12, 7)
            ..lineTo(20, 7)
            ..moveTo(4, 17)
            ..lineTo(12, 17)
            ..moveTo(17, 17)
            ..lineTo(20, 17),
          pen,
        );
        canvas.drawCircle(const Offset(9.5, 7), 2.5, pen);
        canvas.drawCircle(const Offset(14.5, 17), 2.5, pen);
      case SettingsIconType.git:
        canvas.drawCircle(const Offset(6, 5), 2.5, pen);
        canvas.drawCircle(const Offset(18, 6), 2.5, pen);
        canvas.drawCircle(const Offset(6, 19), 2.5, pen);
        canvas.drawLine(const Offset(6, 7.5), const Offset(6, 16.5), pen);
        canvas.drawPath(
          Path()
            ..moveTo(15.5, 6)
            ..lineTo(13, 6)
            ..cubicTo(8.5, 6, 6, 9, 6, 13),
          pen,
        );
      case SettingsIconType.device:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(5.5, 2.5, 13, 19),
            const Radius.circular(3),
          ),
          pen,
        );
        canvas.drawLine(const Offset(10, 5.5), const Offset(14, 5.5), pen);
        canvas.drawLine(
          const Offset(10.5, 18.5),
          const Offset(13.5, 18.5),
          pen,
        );
      case SettingsIconType.chevron:
        canvas.drawPath(
          Path()
            ..moveTo(9.5, 7)
            ..lineTo(14.5, 12)
            ..lineTo(9.5, 17),
          pen,
        );
      case SettingsIconType.chevronDown:
        canvas.drawPath(
          Path()
            ..moveTo(7, 9.5)
            ..lineTo(12, 14.5)
            ..lineTo(17, 9.5),
          pen,
        );
      case SettingsIconType.back:
        canvas.drawPath(
          Path()
            ..moveTo(11, 5)
            ..lineTo(4, 12)
            ..lineTo(11, 19)
            ..moveTo(4, 12)
            ..lineTo(20, 12),
          pen,
        );
    }
  }

  @override
  bool shouldRepaint(_SettingsIconPainter oldDelegate) =>
      oldDelegate.type != type || oldDelegate.color != color;
}
