part of 'call_canvas.dart';

class _Pose {
  _Pose(Map op, this.mesh)
    : size = (op['size'] as num? ?? .35).toDouble(),
      depth = (op['z'] as num? ?? 0).toDouble(),
      pitch = (op['pitch'] as num? ?? 0).toDouble(),
      yaw = (op['yaw'] as num? ?? 0).toDouble(),
      roll = (op['roll'] as num? ?? 0).toDouble(),
      spin = (op['spin'] as num? ?? 0).toDouble(),
      wire = op['material'] == 'wire' {
    if (spin != 0) age.start();
  }
  final _Mesh mesh;
  static const angle = {'type': 'number', 'minimum': -360, 'maximum': 360};
  static const properties = {
    'size': {'type': 'number', 'minimum': .04, 'maximum': 1},
    'z': {'type': 'number', 'minimum': -1, 'maximum': 1},
    'pitch': angle,
    'yaw': angle,
    'roll': angle,
    'spin': angle,
    'material': {
      'type': 'string',
      'enum': ['solid', 'wire'],
    },
  };
  static bool valid(Map op) {
    for (final entry in properties.entries) {
      if (!op.containsKey(entry.key)) continue;
      final v = op[entry.key];
      if (entry.key == 'material') {
        if (v != 'solid' && v != 'wire') return false;
      } else if (v is! num ||
          v < (entry.value['minimum'] as num) ||
          v > (entry.value['maximum'] as num))
        return false;
    }
    return true;
  }

  final double size, depth, pitch, yaw, roll, spin;
  final bool wire;
  final age = Stopwatch();
  vm.Matrix3 rotation(bool animate) {
    const rad = math.pi / 180;
    final turn = animate ? spin * age.elapsedMilliseconds / 1000 : 0.0;
    return vm.Matrix3.rotationZ(roll * rad)
      ..multiply(vm.Matrix3.rotationX(pitch * rad))
      ..multiply(vm.Matrix3.rotationY((yaw + turn) * rad));
  }
}

class _Mesh {
  final vertices = <vm.Vector3>[];
  final faces = <List<int>>[];

  static const schema = {
    'vertices': {
      'type': 'array',
      'minItems': 2,
      'maxItems': 256,
      'items': {
        'type': 'array',
        'minItems': 3,
        'maxItems': 3,
        'items': {'type': 'number', 'minimum': -1, 'maximum': 1},
      },
    },
    'faces': {
      'type': 'array',
      'minItems': 1,
      'maxItems': 256,
      'items': {
        'type': 'array',
        'minItems': 2,
        'maxItems': 32,
        'items': {'type': 'integer', 'minimum': 0},
      },
    },
  };
  static _Mesh? read(Map op) {
    final vertices = op['vertices'], faces = op['faces'];
    if (vertices is! List ||
        vertices.length < 2 ||
        vertices.length > 256 ||
        faces is! List ||
        faces.isEmpty ||
        faces.length > 256)
      return null;
    final mesh = _Mesh();
    for (final v in vertices) {
      if (v is! List || v.length != 3 || v.any((n) => n is! num || n.abs() > 1))
        return null;
      mesh.vertices.add(
        vm.Vector3(
          (v[0] as num).toDouble(),
          (v[1] as num).toDouble(),
          (v[2] as num).toDouble(),
        ),
      );
    }
    for (final f in faces) {
      if (f is! List ||
          f.length < 2 ||
          f.length > 32 ||
          f.any((n) => n is! int || n < 0 || n >= vertices.length))
        return null;
      mesh.faces.add(f.cast<int>());
    }
    return mesh;
  }
}

class _Scene extends StatefulWidget {
  const _Scene(this.models);
  final List<_Element> models;
  @override
  State<_Scene> createState() => _SceneState();
}

class _SceneState extends State<_Scene> with SingleTickerProviderStateMixin {
  late final ticker = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );
  void sync() {
    final animate =
        !MediaQuery.disableAnimationsOf(context) &&
        widget.models.any((e) => e.pose!.spin != 0);
    if (animate && !ticker.isAnimating) ticker.repeat();
    if (!animate && ticker.isAnimating) ticker.stop();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    sync();
  }

  @override
  void didUpdateWidget(_Scene old) {
    super.didUpdateWidget(old);
    sync();
  }

  @override
  void dispose() {
    ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(painter: _ScenePainter(widget.models, ticker)),
    ),
  );
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.models, this.ticker, {this.animate = false})
    : super(repaint: ticker);
  final bool animate;
  final List<_Element> models;
  final AnimationController? ticker;
  static final light = vm.Vector3(-.45, -.7, .65)..normalize();
  @override
  void paint(Canvas canvas, Size size) {
    final surfaces =
        <({double z, Path path, Color fill, Color stroke, bool wire})>[];
    for (final model in models) {
      final mesh = model.pose!.mesh;
      final pose = model.pose!;
      final center = model.project(model.a, size);
      final rotation = pose.rotation(ticker?.isAnimating ?? animate);
      final points = [for (final v in mesh.vertices) rotation.transformed(v)];
      final scale = size.shortestSide * pose.size;
      const focal = 3.2;
      final distance = focal - pose.depth;
      final screen = [
        for (final p in points)
          center + Offset(p.x, p.y) * (scale * focal / (distance - p.z)),
      ];
      for (final face in mesh.faces) {
        final a = points[face.first];
        final line = face.length == 2;
        final normal = line
            ? vm.Vector3(0, 0, 1)
            : ((points[face[1]] - a).cross(points[face[2]] - a)..normalize());
        final front = normal.z * distance > normal.dot(a);
        if (!front) normal.negate();
        final z = face.fold<double>(0, (v, i) => v + points[i].z) / face.length;
        final path = Path()
          ..addPolygon([for (final i in face) screen[i]], !line);
        final intensity = .26 + .74 * math.max(0.0, normal.dot(light));
        final tint = Color.lerp(
          const Color(0xff061125),
          model.color,
          intensity,
        )!;
        surfaces.add((
          z: pose.depth + z * pose.size,
          path: path,
          wire: line || pose.wire,
          fill: tint,
          stroke: line
              ? model.color
              : pose.wire
              ? model.color.withValues(alpha: front ? .92 : .16)
              : Color.lerp(tint, Colors.white, .12)!,
        ));
      }
    }
    surfaces.sort((a, b) => a.z.compareTo(b.z));
    final brush = Paint()..strokeJoin = StrokeJoin.round;
    for (final face in surfaces) {
      if (!face.wire)
        canvas.drawPath(
          face.path,
          brush
            ..style = PaintingStyle.fill
            ..color = face.fill,
        );
      canvas.drawPath(
        face.path,
        brush
          ..style = PaintingStyle.stroke
          ..strokeWidth = face.wire ? 1.25 : .8
          ..color = face.stroke,
      );
    }
  }

  @override
  bool shouldRepaint(_ScenePainter old) =>
      !listEquals(models, old.models) || !(ticker?.isAnimating ?? animate);
}
