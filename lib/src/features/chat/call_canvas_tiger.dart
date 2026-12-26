part of 'call_canvas.dart';

typedef TigerPlacement = ({double x, double y, double size, double opacity});

class _CanvasTiger extends ChangeNotifier {
  _CanvasTiger(
    this.tiger,
    this.placement,
    this.animate,
    this.previewAspect,
    this.ready,
  ) {
    tiger.addListener(_resolve);
    _resolve();
  }

  final CallTiger tiger;
  final bool animate;
  final double Function() previewAspect;
  final VoidCallback ready;
  TigerPlacement placement;
  TigerPlacement? _from;
  final _motion = Stopwatch();
  ImageStream? _stream;
  ImageInfo? frame;
  late final _listener = ImageStreamListener((image, synchronous) {
    final first = frame == null;
    frame?.dispose();
    frame = image;
    notifyListeners();
    if (first && !synchronous) ready();
  });

  void _resolve() {
    _stream?.removeListener(_listener);
    _stream = AssetImage(
      tiger.asset(animate),
    ).resolve(ImageConfiguration.empty);
    _stream!.addListener(_listener);
  }

  TigerPlacement get current {
    final start = _from;
    if (start == null || _motion.elapsedMilliseconds >= 320) return placement;
    final t = Curves.easeInOut.transform(_motion.elapsedMilliseconds / 320);
    return (
      x: ui.lerpDouble(start.x, placement.x, t)!,
      y: ui.lerpDouble(start.y, placement.y, t)!,
      size: ui.lerpDouble(start.size, placement.size, t)!,
      opacity: ui.lerpDouble(start.opacity, placement.opacity, t)!,
    );
  }

  void move(TigerPlacement next) {
    _from = animate ? current : null;
    placement = next;
    _motion
      ..reset()
      ..start();
    notifyListeners();
  }

  @override
  void dispose() {
    tiger.removeListener(_resolve);
    _stream?.removeListener(_listener);
    frame?.dispose();
    frame = null;
    super.dispose();
  }
}

class _TigerPainter extends CustomPainter {
  _TigerPainter(this.layer) : super(repaint: layer);
  final _CanvasTiger layer;

  @override
  void paint(Canvas canvas, Size size) {
    final image = layer.frame?.image;
    if (image == null) return;
    final pose = layer.current;
    // Place within the visible camera crop even when the sensor is wider.
    final visible = applyBoxFit(
      BoxFit.contain,
      Size(layer.previewAspect(), 1),
      size,
    ).destination;
    final area = Alignment.center.inscribe(visible, Offset.zero & size);
    final side = visible.shortestSide * pose.size;
    final rect = Alignment(
      pose.x * 2 - 1,
      pose.y * 2 - 1,
    ).inscribe(Size.square(side), area);
    paintImage(
      canvas: canvas,
      rect: rect,
      image: image,
      opacity: pose.opacity,
      fit: BoxFit.contain,
    );
  }

  @override
  bool shouldRepaint(_TigerPainter old) => old.layer != layer;
}
