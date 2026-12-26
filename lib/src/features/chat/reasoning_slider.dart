import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/model_reasoning.dart';
import 'settings_icon.dart';

class ReasoningSlider extends StatefulWidget {
  const ReasoningSlider({
    super.key,
    required this.fastMode,
    required this.onFastModeChanged,
    required this.levels,
    required this.value,
    required this.inherited,
    required this.onChanged,
  });

  final bool? fastMode;
  final ValueChanged<bool>? onFastModeChanged;
  final List<ModelReasoning> levels;
  final ModelReasoning value;
  final ModelReasoning inherited;
  final ValueChanged<ModelReasoning>? onChanged;

  @override
  State<ReasoningSlider> createState() => _ReasoningSliderState();
}

class _ReasoningSliderState extends State<ReasoningSlider>
    with SingleTickerProviderStateMixin {
  late final flow = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      flow.stop();
    } else if (!flow.isAnimating) {
      flow.repeat();
    }
  }

  @override
  void dispose() {
    flow.dispose();
    super.dispose();
  }

  int? preview;

  @override
  Widget build(BuildContext context) {
    final levels = widget.levels;
    final follows = preview == null && widget.value == ModelReasoning.inherit;
    final current = preview != null
        ? levels[preview!]
        : follows
        ? widget.inherited
        : widget.value;
    final index = levels.indexOf(current);
    final enabled = widget.onChanged != null;
    final max = current == levels.last && levels.length > 1;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final accent = max
        ? (dark ? const Color(0xffbb8aff) : const Color(0xff7436cc))
        : (dark ? const Color(0xff8dccff) : const Color(0xff0066bd));
    final label = index < 0
        ? '默认'
        : follows
        ? '默认（${current.label}）'
        : current.label;
    void commit(ModelReasoning next) {
      setState(() => preview = null);
      if (next != widget.value) widget.onChanged!(next);
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(7, 3, 7, 7),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Transform.translate(
            offset: const Offset(0, 3.5),
            child: Row(
              children: [
                if (widget.fastMode case final bool fast)
                  IconButton(
                    isSelected: fast,
                    tooltip: fast ? '关闭快速模式' : '开启快速模式，费用可能更高',
                    onPressed: enabled
                        ? () => widget.onFastModeChanged!(!fast)
                        : null,
                    icon: SettingsIcon(
                      type: SettingsIconType.fastReasoning,
                      color: fast ? accent : theme.colorScheme.onSurfaceVariant,
                    ),
                  )
                else
                  const SizedBox(width: 48),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: accent,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (widget.fastMode == true)
                        Text(
                          '快速模式 · 费用可能更高',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 48),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7),
            child: LayoutBuilder(
              builder: (context, box) {
                final width = box.maxWidth;
                final step = (width - 30) / levels.length;
                int at(Offset point) => (((point.dx - 15) / step).round() - 1)
                    .clamp(0, levels.length - 1);
                void drag(Offset point) {
                  final next = at(point);
                  if (preview != next) setState(() => preview = next);
                }

                return Semantics(
                  slider: true,
                  label: '思考强度',
                  value: label,
                  onIncrease: enabled && index < levels.length - 1
                      ? () => commit(levels[index + 1])
                      : null,
                  onDecrease: enabled && index > 0
                      ? () => commit(levels[index - 1])
                      : null,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: enabled
                        ? (e) => commit(levels[at(e.localPosition)])
                        : null,
                    onHorizontalDragStart: enabled
                        ? (e) => drag(e.localPosition)
                        : null,
                    onHorizontalDragUpdate: enabled
                        ? (e) => drag(e.localPosition)
                        : null,
                    onHorizontalDragCancel: enabled
                        ? () => setState(() => preview = null)
                        : null,
                    onHorizontalDragEnd: enabled
                        ? (_) => commit(levels[preview!])
                        : null,
                    child: RepaintBoundary(
                      child: CustomPaint(
                        size: Size(width, 46),
                        painter: _Track(index, levels.length, max, dark, flow),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Track extends CustomPainter {
  _Track(this.index, this.count, this.max, this.dark, this.flow)
    : super(repaint: flow);
  final Animation<double> flow;
  final int index, count;
  final bool max, dark;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.height / 2;
    double x(int i) => 15 + (size.width - 30) * (i + 1) / count;
    final rect = Rect.fromLTWH(0, center - 13, size.width, 26);
    final track = RRect.fromRectAndRadius(rect, const Radius.circular(13));
    canvas.drawRRect(
      track,
      Paint()..color = dark ? Colors.white12 : Colors.black12,
    );
    final paint = Paint();
    if (index >= 0) {
      canvas.save();
      canvas.clipRRect(track);
      final fill = Rect.fromLTRB(
        0,
        rect.top,
        index == count - 1 ? size.width : x(index),
        rect.bottom,
      );
      canvas.clipRect(fill);
      final phase = flow.value;
      final wave = math.sin(phase * 2 * math.pi);
      final gradient = max
          ? LinearGradient(
              colors: const [
                Color(0xff729eff),
                Color(0xffad9bff),
                Color(0xff9146fa),
                Color(0xff6344ee),
              ],
              stops: [0, .32 + .10 * wave, .67 + .08 * wave, 1],
            )
          : LinearGradient(
              colors: const [
                Color(0xff087ff5),
                Color(0xff279fff),
                Color(0xff087ff5),
              ],
              stops: [0, .5 + .36 * wave, 1],
            );
      paint.shader = gradient.createShader(fill);
      canvas.drawRect(fill, paint);
      paint.shader = null;
      final particles = (fill.width / (max ? 9 : 14)).ceil();
      for (var i = 0; i < particles; i++) {
        final t = phase * (1 + i % 2) + i * .618034;
        final light = math.sin(2 * math.pi * t);
        paint.color = Colors.white.withValues(
          alpha: (max ? .65 : .45) + .22 * light,
        );
        canvas.drawCircle(
          Offset(
            (t % 1) * fill.width,
            rect.top + 4 + (i * 11 % 19) + light * 2,
          ),
          .7 + i % 3 * .3,
          paint,
        );
      }
      canvas.restore();
    }
    if (!max) {
      for (var i = 0; i < count; i++) {
        paint.color = i < index || dark ? Colors.white38 : Colors.black26;
        canvas.drawCircle(Offset(x(i), center), 2.2, paint);
      }
    }
    final knob = Offset(x(index), center);
    canvas.drawShadow(
      Path()..addOval(Rect.fromCircle(center: knob, radius: 15)),
      Colors.black38,
      3,
      false,
    );
    canvas.drawCircle(knob, 15, paint..color = Colors.white);
  }

  @override
  bool shouldRepaint(_Track old) =>
      index != old.index ||
      count != old.count ||
      dark != old.dark ||
      max != old.max;
}
