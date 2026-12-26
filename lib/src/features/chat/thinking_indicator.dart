import 'package:flutter/material.dart';

class ThinkingIndicator extends StatelessWidget {
  const ThinkingIndicator({
    super.key,
    required this.label,
    this.animate = true,
    this.detail,
    this.leading,
    this.suffix,
    this.singleLine = false,
    this.fontSize = 15,
  });

  final String label;
  final bool animate;
  final String? detail;
  final Widget? leading;
  final Widget? suffix;
  final bool singleLine;
  final double fontSize;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextShimmer(
      animate: animate,
      base: Theme.of(context).colorScheme.onSurfaceVariant,
      highlight: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xfff0eafc)
          : const Color(0xffc9c6d1),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 8)],
          Flexible(
            child: Text.rich(
              TextSpan(
                text: label,
                children: [
                  if (detail != null)
                    TextSpan(
                      text: '  ${detail}',
                      style: TextStyle(
                        fontWeight: FontWeight.w400,
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurfaceVariant.withValues(alpha: .72),
                      ),
                    ),
                ],
              ),
              textWidthBasis: TextWidthBasis.longestLine,
              maxLines: singleLine ? 1 : null,
              overflow: singleLine ? TextOverflow.ellipsis : null,
              style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                inherit: false,
                fontSize: fontSize,
                height: 1.5,
                fontWeight: FontWeight.w500,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          if (suffix != null) suffix!,
        ],
      ),
    ),
  );
}

class TextShimmer extends StatefulWidget {
  const TextShimmer({
    super.key,
    required this.child,
    required this.base,
    required this.highlight,
    this.animate = true,
  });
  final Widget child;
  final Color base, highlight;
  final bool animate;

  @override
  State<TextShimmer> createState() => _TextShimmerState();
}

class _TextShimmerState extends State<TextShimmer>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateAnimation();
  }

  @override
  void didUpdateWidget(TextShimmer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animate != widget.animate) _updateAnimation();
  }

  void _updateAnimation() {
    if (!widget.animate || MediaQuery.disableAnimationsOf(context)) {
      _animation.stop();
      _animation.value = 0;
    } else {
      _animation.repeat();
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AnimatedBuilder(
      animation: _animation,
      child: widget.child,
      builder: (context, child) =>
          !widget.animate || MediaQuery.disableAnimationsOf(context)
          ? child!
          : ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (bounds) {
                final bandWidth = bounds.width * .35;
                final left =
                    (bounds.width + bandWidth) * _animation.value - bandWidth;
                return LinearGradient(
                  colors: [widget.base, widget.highlight, widget.base],
                  stops: const [0, .5, 1],
                ).createShader(
                  Rect.fromLTWH(left, bounds.top, bandWidth, bounds.height),
                );
              },
              child: child,
            ),
    ),
  );
}
