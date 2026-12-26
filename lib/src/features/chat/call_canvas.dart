import 'dart:ui' as ui;
import 'dart:typed_data';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:vector_math/vector_math_64.dart' as vm;
import 'package:flutter/material.dart';
import 'package:path_parsing/path_parsing.dart';
import 'call_tiger.dart';
part 'call_canvas_tiger.dart';
part 'call_canvas_2d.dart';
part 'call_canvas_3d.dart';

class CallCanvas extends ChangeNotifier {
  static const coordinate = {'type': 'number', 'minimum': 0, 'maximum': 1};
  static const tool = {
    'type': 'function',
    'name': 'canvas',
    'description':
        '编辑相机上的透明画布，按顺序批量绘制。key 由你命名，复用同一 key 替换元素。原点左上。path 用 SVG 路径 d 绘制任意形状和曲线，整个画面映射到 1000×1000。color 为描边或文字颜色，fill 为填充色，支持 #RRGGBB 和 #RRGGBBAA。strokeWidth 为零可只填充。text 用 x,y 指定文字顶端锚点，align 决定对齐。字号和线宽以短边 360 为单位。文字和 mesh 的 x,y 为 0 到 1 的画面比例。自定义 mesh 由你设计，中心 (x,y)，vertices 是局部坐标 [右,下,朝向用户] 的数组，分量 -1 到 1，平面绘制用第三维 0。faces 中每项为从 0 开始的顶点索引数组，两个点画线，三个以上画多边形。size 是局部单位占屏幕短边的比例，z 越大越近，pitch/yaw/roll 为绕 X/Y/Z 轴角度，spin 为绕 Y 轴度/秒。material 可选 solid 或 wire。color 可用 #RRGGBB。remove 按 key 删除，clear 清空。',
    'parameters': {
      'type': 'object',
      'properties': {
        'items': {
          'type': 'array',
          'minItems': 1,
          'maxItems': 32,
          'items': {
            'type': 'object',
            'properties': {
              'kind': {
                'type': 'string',
                'enum': ['path', 'text', 'mesh', 'remove', 'clear'],
              },
              ..._Pose.properties,
              ..._Mesh.schema,
              'key': {'type': 'string'},
              'text': {'type': 'string'},
              'x': coordinate,
              'y': coordinate,
              'd': {'type': 'string', 'maxLength': 4096},
              'strokeWidth': {'type': 'number', 'minimum': 0, 'maximum': 64},
              'fontSize': {'type': 'number', 'minimum': 4, 'maximum': 180},
              'align': {
                'type': 'string',
                'enum': ['left', 'center', 'right'],
              },
              'color': {'type': 'string'},
              'fill': {'type': 'string'},
            },
            'required': ['kind'],
          },
        },
      },
      'required': ['items'],
    },
  };

  static Color? readColor(Object? value) {
    if (value is! String ||
        !RegExp(r'^#[a-fA-F0-9]{6}([a-fA-F0-9]{2})?$').hasMatch(value))
      return null;
    final rgb = int.parse(value.substring(1, 7), radix: 16);
    final alpha = value.length == 9
        ? int.parse(value.substring(7), radix: 16)
        : 255;
    return Color((alpha << 24) | rgb);
  }

  final _items = <String, _Element>{};
  _CanvasTiger? _tiger;
  void placeTiger(
    CallTiger tiger,
    TigerPlacement pose, {
    required bool animate,
    required double Function() previewAspect,
  }) {
    final current = _tiger;
    if (current == null) {
      _tiger = _CanvasTiger(
        tiger,
        pose,
        animate,
        previewAspect,
        notifyListeners,
      );
    } else {
      current.move(pose);
    }
    notifyListeners();
  }

  void hideTiger() {
    if (_tiger == null) return;
    _tiger!.dispose();
    _tiger = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _tiger?.dispose();
    super.dispose();
  }

  String get keys => _items.keys.join('、');
  bool get hasAnimation =>
      _tiger != null || _items.values.any((e) => (e.pose?.spin ?? 0) != 0);
  bool get isEmpty => _items.isEmpty && _tiger == null;

  Future<Uint8List> raster(
    int width,
    int height, {
    required bool animate,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final size = Size(width.toDouble(), height.toDouble());
    final meshes = _items.values.where((e) => e.pose != null).toList();
    final drawings = _items.values.where((e) => e.pose == null).toList();
    if (meshes.isNotEmpty)
      _ScenePainter(meshes, null, animate: animate).paint(canvas, size);
    if (_tiger case final tiger?) _TigerPainter(tiger).paint(canvas, size);
    if (drawings.isNotEmpty) _Drawing(drawings).paint(canvas, size);
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(width, height);
      try {
        final bytes = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        return Uint8List.sublistView(bytes);
      } finally {
        image.dispose();
      }
    } finally {
      picture.dispose();
    }
  }

  void clear() {
    _items.clear();
    notifyListeners();
  }

  void remove(String key) {
    _items.remove(key);
    notifyListeners();
  }

  String edit(Map args, double aspect, double sourceAspect) {
    final ops = args['items'];
    if (ops is! List || ops.isEmpty || ops.length > 32)
      return '请提供 1 至 32 项画布操作';
    final next = {..._items};
    for (final op in ops) {
      if (op is! Map) return '画布操作需要对象';
      final kind = op['kind'];
      if (kind == 'clear') {
        next.clear();
        continue;
      }
      final key = op['key'];
      if (key is! String || key.isEmpty) return '请为元素指定 key';
      if (kind == 'remove') {
        next.remove(key);
        continue;
      }
      if (!const ['mesh', 'path', 'text'].contains(kind))
        return '只接受 path、text 或 mesh';
      final text = op['text'] ?? '';
      if (text is! String ||
          text.length > 1024 ||
          (kind == 'text' && text.isEmpty))
        return '文字长度应为 1 到 1024';
      final spatial = kind == 'mesh';
      final mesh = spatial ? _Mesh.read(op) : null;
      if (spatial && (mesh == null || !_Pose.valid(op)))
        return '请检查顶点、面索引及变换参数';
      final path = kind == 'path' ? _VectorPath.parse(op['d']) : null;
      if (kind == 'path' && path == null) return '请提供有效的 SVG 路径 d';
      final x = kind == 'path' ? 0 : op['x'], y = kind == 'path' ? 0 : op['y'];
      if (x is! num || y is! num || x < 0 || x > 1 || y < 0 || y > 1)
        return '文字和网格位置 x,y 应在 0 到 1 之间';
      final color = readColor(op['color'] ?? '#FFFFFF');
      final fill = readColor(op['fill']);
      if (color == null || (op.containsKey('fill') && fill == null))
        return '颜色应为 #RRGGBB 或 #RRGGBBAA';
      final stroke = op['strokeWidth'] ?? 2, font = op['fontSize'] ?? 16;
      if (stroke is! num ||
          stroke < 0 ||
          stroke > 64 ||
          font is! num ||
          font < 4 ||
          font > 180)
        return '请检查线宽和字号';
      if (path != null && stroke == 0 && fill == null) return '请提供填充色或非零线宽';
      next[key] = _Element(
        text,
        color,
        Offset(x.toDouble(), y.toDouble()),
        aspect,
        sourceAspect,
        mesh == null ? null : _Pose(op, mesh),
        path,
        fill,
        stroke.toDouble(),
        font.toDouble(),
        switch (op['align']) {
          'center' => TextAlign.center,
          'right' => TextAlign.right,
          _ => TextAlign.left,
        },
      );
    }
    if (next.length > 32) return '画布最多保留 32 个元素，请清理旧元素';
    final faces = next.values.fold<int>(
      0,
      (count, e) => count + (e.pose?.mesh.faces.length ?? 0),
    );
    if (faces > 512) return '画布总面数上限为 512，请简化绘图';
    _items
      ..clear()
      ..addAll(next);
    notifyListeners();
    return 'ok';
  }
}

class _Element {
  const _Element(
    this.text,
    this.color,
    this.a,
    this.aspect,
    this.sourceAspect,
    this.pose,
    this.path,
    this.fill,
    this.stroke,
    this.fontSize,
    this.align,
  );
  final _Pose? pose;
  final Path? path;
  final String text;
  final Color color;
  final Color? fill;
  final Offset a;
  final double aspect, sourceAspect, stroke, fontSize;
  final TextAlign align;

  Offset project(Offset p, Size size) {
    final src = Size(sourceAspect, 1);
    final before = applyBoxFit(BoxFit.cover, src, Size(aspect, 1)).source;
    final after = applyBoxFit(BoxFit.cover, src, size).source;
    return size.center(Offset.zero) +
        Offset(
          (p.dx - .5) * before.width / after.width * size.width,
          (p.dy - .5) * before.height / after.height * size.height,
        );
  }
}

class CallCanvasLayer extends StatelessWidget {
  const CallCanvasLayer(this.board, {super.key});
  final CallCanvas board;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ListenableBuilder(
      listenable: board,
      builder: (_, __) {
        final models = board._items.values
            .where((e) => e.pose != null)
            .toList();
        final drawing = board._items.values
            .where((e) => e.pose == null)
            .toList();
        return Stack(
          fit: StackFit.expand,
          children: [
            if (models.isNotEmpty) _Scene(models),
            if (board._tiger case final tiger?)
              RepaintBoundary(
                child: CustomPaint(painter: _TigerPainter(tiger)),
              ),
            if (drawing.isNotEmpty)
              RepaintBoundary(child: CustomPaint(painter: _Drawing(drawing))),
          ],
        );
      },
    ),
  );
}
