import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:moonbase_skeleton/features/chat/presentation/widgets/games/dice_physics.dart';

/// The dice finishes a phone can draw with.
enum DiceColour {
  moonstone(
    label: 'Moonstone',
    base: Color(0xFFE2E8F0),
    hi: Color(0xFFFFFFFF),
    lo: Color(0xFF707E9C),
    ink: Color(0xFF1D2B4A),
    glint: Color(0x99FFFFFF),
    spec: .55,
  ),
  lagoon(
    label: 'Lagoon resin',
    base: Color(0xFF06AAC8),
    hi: Color(0xFFB0F8FF),
    lo: Color(0xFF003E56),
    ink: Color(0xFFFFFFFF),
    glint: Color(0x8800354A),
    spec: .9,
    glass: .84,
  ),
  night(
    label: 'Night sky',
    base: Color(0xFF343A70),
    hi: Color(0xFF96A0E2),
    lo: Color(0xFF0E0F28),
    ink: Color(0xFFFFE9B8),
    glint: Color(0x88000000),
    spec: .6,
    stars: true,
  ),
  casino(
    label: 'Casino red',
    base: Color(0xFFCC1E2C),
    hi: Color(0xFFFF8C82),
    lo: Color(0xFF580412),
    ink: Color(0xFFFFFFFF),
    glint: Color(0x88550000),
    spec: .95,
    glass: .88,
  );

  const DiceColour({
    required this.label,
    required this.base,
    required this.hi,
    required this.lo,
    required this.ink,
    required this.glint,
    required this.spec,
    this.glass,
    this.stars = false,
  });

  final String label;
  final Color base, hi, lo, ink, glint;
  final double spec;

  /// Face opacity for translucent finishes.
  final double? glass;
  final bool stars;
}

/// Width over height of the dice stage.
const double kDiceStageAspect = 340 / 260;

final Vec _light = vUnit(const [-.5, .62, 1.15]);
const double _camAngle = 27 * pi / 180;
final Vec _camUp = [0, cos(_camAngle), sin(_camAngle)];
final Vec _camBack = [0, -sin(_camAngle), cos(_camAngle)];
const double _camDistance = 9;
final Vec _eye = vMul(_camBack, _camDistance);

const Map<int, List<(double, double)>> _pips = {
  1: [(0, 0)],
  2: [(-1, -1), (1, 1)],
  3: [(-1, -1), (0, 0), (1, 1)],
  4: [(-1, -1), (1, 1), (-1, 1), (1, -1)],
  5: [(-1, -1), (1, 1), (-1, 1), (1, -1), (0, 0)],
  6: [(-1, -1), (-1, 0), (-1, 1), (1, -1), (1, 0), (1, 1)],
};

const Map<int, double> _textSize = {4: .4, 8: .62, 10: .5, 12: .54, 20: .36};

class _Poly {
  _Poly(this.normal, this.points, this.face) : centre = vMean(points);

  final Vec normal;
  final List<Vec> points;
  final Vec centre;

  /// Index into [DieShape.faces], or -1 for a bevel.
  final int face;
}

final Map<int, List<_Poly>> _meshes = {};

List<_Poly> _mesh(DieShape s) => _meshes[s.sides] ??= () {
      const ch = .13;
      final inset = [
        for (final f in s.faces)
          {
            for (final i in f.vertices)
              i: vAdd(vMul(s.vertices[i], 1 - ch), vMul(f.centre, ch)),
          },
      ];
      final mesh = [
        for (var i = 0; i < s.faces.length; i++)
          _Poly(
            s.faces[i].normal,
            [for (final v in s.faces[i].vertices) inset[i][v]!],
            i,
          ),
      ];
      for (final e in s.edges) {
        final a = e.faces[0], b = e.faces[1];
        mesh.add(_Poly(
          vUnit(vAdd(s.faces[a].normal, s.faces[b].normal)),
          [inset[a][e.a]!, inset[a][e.b]!, inset[b][e.b]!, inset[b][e.a]!],
          -1,
        ));
      }
      for (var i = 0; i < s.vertices.length; i++) {
        final n = vUnit(s.vertices[i]);
        final fs = [
          for (var k = 0; k < s.faces.length; k++)
            if (s.faces[k].vertices.contains(i)) k,
        ];
        final first = inset[fs[0]][i]!;
        final r = vUnit(vSub(first, vMul(n, vDot(n, first))));
        final w = vCross(n, r);
        double angle(int k) =>
            atan2(vDot(inset[k][i]!, w), vDot(inset[k][i]!, r));
        fs.sort((a, b) => angle(a).compareTo(angle(b)));
        mesh.add(_Poly(n, [for (final k in fs) inset[k][i]!], -1));
      }
      return mesh;
    }();

/// Everything a throw needs before painting: numbering, mesh and glyphs.
class DiceScene {
  DiceScene(this.motion, List<int> values, this.colour)
      : shape = DieShape.of(motion.sides),
        numbering = [
          for (var i = 0; i < values.length; i++)
            dieNumbering(
              DieShape.of(motion.sides),
              motion.up[i],
              motion.frames.last[i],
              values[i],
            ),
        ] {
    _polys = _mesh(shape);
    final capacity = _polys.fold(0, (sum, q) => sum + q.points.length * 3);
    _positions = Float32List(capacity * 2);
    _colours = Int32List(capacity);
    if (shape.sides != 6) {
      for (var v = 1; v <= shape.sides; v++) {
        _ink[v] = _glyph(v, colour.ink);
        _glint[v] = _glyph(v, colour.glint);
      }
    }
    if (colour.stars && values.length <= 5) {
      final z = switch (shape.sides) { 20 => .26, 4 => .36, _ => .42 };
      for (var i = 0; i < shape.faces.length; i++) {
        final r = Random(i * 97 + shape.sides);
        _stars.add([
          for (var k = 0; k < 9; k++)
            (
              .25 + r.nextDouble() * .6,
              Offset(
                (r.nextDouble() - .5) * 2 * z,
                (r.nextDouble() - .5) * 2 * z,
              ),
              .008 + r.nextDouble() * .014,
            ),
        ]);
      }
    }
  }

  final DiceThrow motion;
  final DiceColour colour;
  final DieShape shape;
  final List<DieNumbering> numbering;
  late final List<_Poly> _polys;
  late final Float32List _positions;
  late final Int32List _colours;
  final Map<int, TextPainter> _ink = {};
  final Map<int, TextPainter> _glint = {};
  final List<List<(double, Offset, double)>> _stars = [];

  static const double _glyphSize = 48;

  static TextPainter _glyph(int value, Color color) => TextPainter(
        text: TextSpan(
          text: '$value',
          style: TextStyle(
            fontFamily: 'Roboto',
            fontWeight: FontWeight.w700,
            fontSize: _glyphSize,
            color: color,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

  void dispose() {
    for (final g in [..._ink.values, ..._glint.values]) {
      g.dispose();
    }
  }
}

class _Camera {
  _Camera(Size size)
      : this.at(size.width / 3.4, size.width / 2, size.height * .525);

  _Camera.at(this.scale, this.cx, this.cy);

  final double scale, cx, cy;

  Offset project(Vec v) {
    final k = scale * _camDistance / (_camDistance - vDot(v, _camBack));
    return Offset(cx + v[0] * k, cy - vDot(v, _camUp) * k);
  }
}

Color _mix(Color a, Color b, double t) {
  double ch(double x, double y) => (x + (y - x) * t).clamp(0.0, 1.0);
  return Color.from(
    alpha: 1,
    red: ch(a.r, b.r),
    green: ch(a.g, b.g),
    blue: ch(a.b, b.b),
  );
}

Path _path(List<Offset> points) => Path()..addPolygon(points, true);

List<Offset> _hull2(List<Offset> points) {
  final p = [...points]..sort((a, b) {
      final c = a.dx.compareTo(b.dx);
      return c != 0 ? c : a.dy.compareTo(b.dy);
    });
  List<Offset> half(Iterable<Offset> l) {
    final o = <Offset>[];
    for (final q in l) {
      while (o.length > 1) {
        final a = o[o.length - 2], b = o.last;
        final turn =
            (b.dx - a.dx) * (q.dy - a.dy) - (b.dy - a.dy) * (q.dx - a.dx);
        if (turn > 0) break;
        o.removeLast();
      }
      o.add(q);
    }
    o.removeLast();
    return o;
  }

  return [...half(p), ...half(p.reversed)];
}

/// Paints the felt tray and, once [scene] is ready, the frame at [progress].
class DicePainter extends CustomPainter {
  DicePainter({
    required this.scene,
    required this.progress,
    required this.dark,
  }) : super(repaint: progress);

  final DiceScene? scene;
  final Animation<double> progress;
  final bool dark;

  final Paint _shadow = Paint();

  static (Size, bool, ui.Picture)? _tray;

  static RRect _trayRect(Size size) {
    final u = size.width / 340;
    return RRect.fromRectAndRadius(
      Rect.fromLTWH(
        size.width * .03,
        4 * u,
        size.width * .94,
        size.height - 8 * u,
      ),
      Radius.circular(20 * u),
    );
  }

  ui.Picture _trayPicture(Size size) {
    final cached = _tray;
    if (cached != null && cached.$1 == size && cached.$2 == dark) {
      return cached.$3;
    }
    cached?.$3.dispose();
    final u = size.width / 340;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final rect = _trayRect(size);
    canvas.drawRRect(
      rect,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(size.width / 2, size.height / 2),
          size.width * .62,
          dark
              ? const [Color(0xFF235866), Color(0xFF0F3038)]
              : const [Color(0xFF4B93A3), Color(0xFF2B6A79)],
          null,
          TileMode.clamp,
          null,
          Offset(size.width * .36, size.height * .25),
          10 * u,
        ),
    );
    final rim = RRect.fromRectAndRadius(
      Rect.fromLTWH(rect.left - 4 * u, 0, rect.width + 8 * u, size.height),
      Radius.circular(24 * u),
    );
    final stroke = Paint()..style = PaintingStyle.stroke;
    canvas
      ..save()
      ..clipRRect(rect);
    for (final (width, alpha) in const [
      (40.0, .05),
      (32.0, .07),
      (25.0, .09),
      (19.0, .12),
      (14.0, .16),
      (9.0, .47),
    ]) {
      canvas.drawRRect(
        rim,
        stroke
          ..strokeWidth = width * u
          ..color = Color.fromRGBO(0, 0, 0, alpha),
      );
    }
    canvas.restore();
    final picture = recorder.endRecording();
    _tray = (size, dark, picture);
    return picture;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPicture(_trayPicture(size));
    final s = scene;
    if (s == null) return;
    final frames = s.motion.frames;
    final frame = frames[(progress.value * (frames.length - 1)).round()];
    final cam = _Camera(size);
    final order = [for (var i = 0; i < frame.length; i++) i]..sort(
        (a, b) => vDot(frame[a], _camBack).compareTo(vDot(frame[b], _camBack)),
      );
    canvas
      ..save()
      ..clipRRect(_trayRect(size));
    final mats = [for (final d in frame) poseMatrix(d)];
    for (final i in order) {
      _paintShadow(canvas, cam, s, frame[i], mats[i]);
    }
    for (final i in order) {
      _paintDie(canvas, cam, s, frame[i], mats[i], s.numbering[i]);
    }
    canvas.restore();
  }

  void _paintShadow(Canvas canvas, _Camera cam, DiceScene s, Vec d, Mat m) {
    final r = s.motion.radius;
    final u = cam.scale / 100;
    final points = [
      for (final v in s.shape.vertices) vAdd(d, vMul(mApply(m, v), r * .97)),
    ];
    final h = max(0.0, d[2] - s.shape.inradius * r);
    void cast(List<Offset> pts, double soft, double alpha) {
      final outline = _hull2(pts);
      var centre = Offset.zero;
      for (final p in outline) {
        centre += p;
      }
      centre /= outline.length.toDouble();
      var reach = 0.0;
      for (final p in outline) {
        reach = max(reach, (p - centre).distance);
      }
      final path = _path([for (final p in outline) p - centre]);
      _shadow.color =
          Color.fromRGBO(0, 0, 0, 1 - pow(1 - alpha, 1 / 5).toDouble());
      canvas
        ..save()
        ..translate(centre.dx, centre.dy);
      for (var k = 0; k < 5; k++) {
        final s = 1 + (k / 4 * 2 - 1) * soft * u / reach;
        canvas
          ..save()
          ..scale(s)
          ..drawPath(path, _shadow)
          ..restore();
      }
      canvas.restore();
    }

    cast(
      [
        for (final p in points)
          cam.project([
            p[0] - _light[0] / _light[2] * p[2] * .8,
            p[1] - _light[1] / _light[2] * p[2] * .8,
            0,
          ]),
      ],
      3 + h * 11,
      .55 / (1 + h * 1.1),
    );
    if (h < .5) {
      cast(
        [
          for (final p in points)
            cam.project([p[0] * .96 + d[0] * .04, p[1] * .96 + d[1] * .04, 0]),
        ],
        2.2,
        .6 * (1 - h * 2),
      );
    }
  }

  @override
  bool shouldRepaint(DicePainter old) =>
      old.scene != scene || old.dark != dark || old.progress != progress;
}

final Paint _fill = Paint();

void _paintDie(
  Canvas canvas,
  _Camera cam,
  DiceScene s,
  Vec d,
  Mat m,
  DieNumbering num,
) {
  final shape = s.shape;
  final fin = s.colour;
  final r = s.motion.radius;
  final px = r * cam.scale;
  final glass = fin.glass;

  Vec place(Vec v) => vAdd(d, vMul(mApply(m, v), r));

  final bevels = <(_Poly, Vec, Vec)>[];
  final flats = <(_Poly, Vec, Vec)>[];
  final positions = s._positions;
  final colours = s._colours;
  var count = 0;

  void vertex(Offset p, int argb) {
    positions[count * 2] = p.dx;
    positions[count * 2 + 1] = p.dy;
    colours[count++] = argb;
  }

  void face(_Poly q, Vec n, Vec o, {bool back = false}) {
    final view = vUnit(vSub(_eye, o));
    final half = vUnit(vAdd(_light, view));
    final diffuse = max(0.0, vDot(n, _light));
    final bounce = .16 * max(0.0, -n[2] * .5 + .5);
    final l = .2 + .72 * diffuse + bounce;
    final soft = q.face < 0;
    var col = l < .62
        ? _mix(fin.lo, fin.base, l / .62)
        : _mix(fin.base, fin.hi, (l - .62) * 1.15);
    final sp = pow(max(0.0, vDot(n, half)), soft ? 22 : 60) * fin.spec;
    col = _mix(col, Colors.white, min(.85, sp * (soft ? .75 : .5)));
    final pts = [for (final p in q.points) cam.project(place(p))];
    if (back || soft) {
      final argb = (back ? _mix(col, fin.hi, .25) : col).toARGB32();
      for (var i = 1; i < pts.length - 1; i++) {
        vertex(pts[0], argb);
        vertex(pts[i], argb);
        vertex(pts[i + 1], argb);
      }
      return;
    }
    final along = vSub(_light, vMul(n, vDot(_light, n)));
    final from = cam.project(vAdd(o, vMul(along, r * .8)));
    final c = cam.project(o);
    final axis = c - from;
    final len2 = axis.distanceSquared;
    final a = glass ?? 1;
    final end = glass != null ? fin.hi : fin.lo;
    final mid = col.withValues(alpha: a).toARGB32();
    int shade(Offset p) {
      final t = len2 == 0
          ? 0.0
          : (((p.dx - c.dx) * axis.dx + (p.dy - c.dy) * axis.dy) / len2)
              .clamp(-1.0, 1.0);
      final shaded =
          t < 0 ? _mix(col, fin.hi, -.24 * t) : _mix(col, end, .2 * t);
      return shaded.withValues(alpha: a).toARGB32();
    }

    final shades = [for (final p in pts) shade(p)];
    for (var i = 0; i < pts.length; i++) {
      final j = (i + 1) % pts.length;
      vertex(c, mid);
      vertex(pts[i], shades[i]);
      vertex(pts[j], shades[j]);
    }
  }

  for (final q in s._polys) {
    final n = mApply(m, q.normal);
    final o = place(q.centre);
    final vis = vDot(n, vSub(_eye, o));
    if (vis > 0) {
      (q.face < 0 ? bevels : flats).add((q, n, o));
    } else if (vis < 0 && glass != null) {
      face(q, n, o, back: true);
    }
  }
  for (final (q, n, o) in bevels) {
    face(q, n, o);
  }
  for (final (q, n, o) in flats) {
    face(q, n, o);
  }
  final vertices = ui.Vertices.raw(
    ui.VertexMode.triangles,
    Float32List.sublistView(positions, 0, count * 2),
    colors: Int32List.sublistView(colours, 0, count),
  );
  canvas.drawVertices(vertices, BlendMode.dst, _fill..color = Colors.white);
  vertices.dispose();

  void text(int value, double z) {
    final size = z * px;
    final k = size / DiceScene._glyphSize;
    void put(TextPainter g, Color color, double dy) {
      final baseline =
          g.computeDistanceToActualBaseline(TextBaseline.alphabetic);
      canvas
        ..save()
        ..translate(-g.width * k / 2, size * .36 + dy - baseline * k)
        ..scale(k);
      g.paint(canvas, Offset.zero);
      canvas.restore();
      if (value == 6 || value == 9) {
        canvas.drawRect(
          Rect.fromLTWH(-size * .24, size * .45 + dy, size * .48, size * .07),
          _fill..color = color,
        );
      }
    }

    put(s._glint[value]!, fin.glint, px * .018);
    put(s._ink[value]!, fin.ink, 0);
  }

  for (final (q, _, _) in flats) {
    final i = q.face;
    final sf = shape.faces[i];
    void on(Vec at, Vec up, VoidCallback draw) {
      const e = .02;
      final right = vCross(up, sf.normal);
      final o = cam.project(place(at));
      final x = cam.project(place(vAdd(at, vMul(right, e))));
      final y = cam.project(place(vSub(at, vMul(up, e))));
      final k = 1 / (e * px);
      canvas
        ..save()
        ..transform(Matrix4(
          (x.dx - o.dx) * k,
          (x.dy - o.dy) * k,
          0,
          0,
          (y.dx - o.dx) * k,
          (y.dy - o.dy) * k,
          0,
          0,
          0,
          0,
          1,
          0,
          o.dx,
          o.dy,
          0,
          1,
        ).storage);
      draw();
      canvas.restore();
    }

    if (s._stars.isNotEmpty) {
      on(sf.centre, shape.tops[i], () {
        for (final (alpha, at, rad) in s._stars[i]) {
          canvas.drawCircle(
            at * px,
            rad * px,
            _fill..color = Colors.white.withValues(alpha: alpha),
          );
        }
      });
    }
    if (shape.sides == 6) {
      on(sf.centre, num.tops[i], () {
        for (final (x, y) in _pips[num.labels[i]]!) {
          final at = Offset(x * .29 * px, y * .29 * px);
          canvas
            ..drawCircle(
              at.translate(0, px * .016),
              .098 * px,
              _fill..color = fin.glint,
            )
            ..drawCircle(at, .098 * px, _fill..color = fin.ink);
        }
      });
    } else if (shape.sides == 4) {
      for (final v in sf.vertices) {
        final up = vUnit(vSub(shape.vertices[v], sf.centre));
        on(
          vAdd(sf.centre, vMul(up, .44)),
          up,
          () => text(num.labels[v], _textSize[4]!),
        );
      }
    } else {
      final value = num.labels[i];
      final z =
          _textSize[shape.sides]! * (value > 9 && shape.sides == 10 ? .85 : 1);
      on(sf.centre, num.tops[i], () => text(value, z));
    }
  }
}

/// Paints one d6 in [colour] with no tray, filling the given size.
class DieSwatchPainter extends CustomPainter {
  DieSwatchPainter(this.colour);

  final DiceColour colour;

  static final DiceThrow _pose = () {
    final shape = DieShape.of(6);
    final up = shape.up.indexWhere((u) => u[2] > .9);
    const turn = .5;
    return DiceThrow(
      sides: 6,
      radius: 1,
      frames: [
        [
          [0, 0, 0, cos(turn / 2), 0, 0, sin(turn / 2)],
        ],
      ],
      up: [up],
      physics: false,
      tries: 0,
    );
  }();

  static final Map<DiceColour, DiceScene> _scenes = {};

  @override
  void paint(Canvas canvas, Size size) {
    final scene = _scenes[colour] ??= DiceScene(_pose, const [5], colour);
    final cam = _Camera.at(
      size.shortestSide / 2.1,
      size.width / 2,
      size.height / 2,
    );
    final pose = _pose.frames.first.first;
    _paintDie(canvas, cam, scene, pose, poseMatrix(pose), scene.numbering[0]);
  }

  @override
  bool shouldRepaint(DieSwatchPainter old) => old.colour != colour;
}
