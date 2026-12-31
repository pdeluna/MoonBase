/// Dice motion for the game stage. Pure Dart, so it can run in an isolate.
///
/// World units: the tray is [kTrayWidth] x [kTrayHeight], z is up. A pose is
/// `[x, y, z, qw, qx, qy, qz]`. Motion never depends on the rolled values;
/// [dieNumbering] fits those afterwards.
library;

import 'dart:math';

import 'package:moonbase_skeleton/features/chat/presentation/widgets/games/game_motion.dart';

/// Whether a throw of [count] d[sides] tries physics before [lightThrow].
bool usesPhysics(int count, int sides) => count <= (sides <= 8 ? 5 : 3);

/// Physics attempts before falling back to [lightThrow].
const int kPhysicsTries = 6;

const double kTrayWidth = 3;
const double kTrayHeight = 2.3;

/// Frames per second of [DiceThrow.frames].
const int kDiceFps = 60;

const double _dt = 1 / 240;
const double _gravity = 30;
const double _shove = 110;
const double _throwSpeed = 6.6;
const double _throwSpin = 13;
const double _bounce = 0.4;

typedef Vec = List<double>;
typedef Mat = List<Vec>;

Vec vAdd(Vec a, Vec b) => [a[0] + b[0], a[1] + b[1], a[2] + b[2]];
Vec vSub(Vec a, Vec b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
Vec vMul(Vec a, double s) => [a[0] * s, a[1] * s, a[2] * s];
double vDot(Vec a, Vec b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
Vec vCross(Vec a, Vec b) => [
      a[1] * b[2] - a[2] * b[1],
      a[2] * b[0] - a[0] * b[2],
      a[0] * b[1] - a[1] * b[0],
    ];
double vLen(Vec a) => sqrt(vDot(a, a));
Vec vUnit(Vec a) {
  final l = vLen(a);
  return vMul(a, 1 / (l == 0 ? 1 : l));
}

Vec vMean(Iterable<Vec> l) {
  var x = 0.0, y = 0.0, z = 0.0, n = 0;
  for (final v in l) {
    x += v[0];
    y += v[1];
    z += v[2];
    n++;
  }
  return [x / n, y / n, z / n];
}

Vec _qMul(Vec a, Vec b) => [
      a[0] * b[0] - a[1] * b[1] - a[2] * b[2] - a[3] * b[3],
      a[0] * b[1] + a[1] * b[0] + a[2] * b[3] - a[3] * b[2],
      a[0] * b[2] - a[1] * b[3] + a[2] * b[0] + a[3] * b[1],
      a[0] * b[3] + a[1] * b[2] - a[2] * b[1] + a[3] * b[0],
    ];

Vec _qNorm(Vec q) {
  final l = sqrt(q[0] * q[0] + q[1] * q[1] + q[2] * q[2] + q[3] * q[3]);
  return [q[0] / l, q[1] / l, q[2] / l, q[3] / l];
}

/// Rotation matrix of a quaternion `[w, x, y, z]`.
Mat qMatrix(Vec q) {
  final w = q[0], x = q[1], y = q[2], z = q[3];
  return [
    [1 - 2 * (y * y + z * z), 2 * (x * y - w * z), 2 * (x * z + w * y)],
    [2 * (x * y + w * z), 1 - 2 * (x * x + z * z), 2 * (y * z - w * x)],
    [2 * (x * z - w * y), 2 * (y * z + w * x), 1 - 2 * (x * x + y * y)],
  ];
}

Vec mApply(Mat m, Vec v) => [vDot(m[0], v), vDot(m[1], v), vDot(m[2], v)];

Vec _axisQ(Vec a, double t) {
  final s = sin(t / 2);
  final u = vUnit(a);
  return [cos(t / 2), u[0] * s, u[1] * s, u[2] * s];
}

/// Rotation matrix of a pose.
Mat poseMatrix(Vec pose) => qMatrix(pose.sublist(3));

// ---------------------------------------------------------------- shapes

class DieFace {
  const DieFace(this.vertices, this.normal, this.offset, this.centre);

  final List<int> vertices;
  final Vec normal;
  final double offset;
  final Vec centre;
}

class DieEdge {
  DieEdge(this.a, this.b);

  final int a;
  final int b;
  final List<int> faces = [];
}

/// A die solid with circumradius 1 and its real numbering.
class DieShape {
  DieShape._({
    required this.sides,
    required this.vertices,
    required this.faces,
    required this.edges,
    required this.up,
    required this.labels,
    required this.tops,
    required this.inertia,
    required this.layouts,
  });

  /// Cached per isolate. [sides] is one of 4, 6, 8, 10, 12, 20.
  static DieShape of(int sides) => _cache[sides] ??= _buildShape(sides);

  static final Map<int, DieShape> _cache = {};

  final int sides;
  final List<Vec> vertices;
  final List<DieFace> faces;
  final List<DieEdge> edges;

  /// Direction that points up when each value is read: face normals, or
  /// corners on a d4.
  final List<Vec> up;

  /// Value of each [up] entry in the unrotated layout.
  final List<int> labels;

  /// Direction each face's numeral points.
  final List<Vec> tops;
  final double inertia;

  /// Every rotation of the real layout onto the solid.
  final List<DieNumbering> layouts;

  double get inradius => faces[0].offset;
}

/// Values and numeral directions for one die.
class DieNumbering {
  const DieNumbering(this.labels, this.tops);

  final List<int> labels;
  final List<Vec> tops;
}

List<DieFace> _hull(List<Vec> verts) {
  final faces = <DieFace>[];
  final seen = <String>{};
  final n = verts.length;
  for (var i = 0; i < n; i++) {
    for (var j = i + 1; j < n; j++) {
      for (var k = j + 1; k < n; k++) {
        var normal = vCross(vSub(verts[j], verts[i]), vSub(verts[k], verts[i]));
        if (vLen(normal) < 1e-6) continue;
        normal = vUnit(normal);
        var d = vDot(normal, verts[i]);
        if (d < 0) {
          normal = vMul(normal, -1);
          d = -d;
        }
        if (verts.any((v) => vDot(normal, v) > d + 1e-6)) continue;
        final on = [
          for (var q = 0; q < n; q++)
            if ((vDot(normal, verts[q]) - d).abs() < 1e-6) q,
        ];
        if (!seen.add(on.join(','))) continue;
        final c = vMean(on.map((q) => verts[q]));
        final u = vUnit(vSub(verts[on[0]], c));
        final w = vCross(normal, u);
        double angle(int q) {
          final r = vSub(verts[q], c);
          return atan2(vDot(r, w), vDot(r, u));
        }

        on.sort((a, b) => angle(a).compareTo(angle(b)));
        faces.add(DieFace(on, normal, d, c));
      }
    }
  }
  return faces;
}

List<DieEdge> _edges(List<DieFace> faces) {
  final map = <int, DieEdge>{};
  for (var i = 0; i < faces.length; i++) {
    final v = faces[i].vertices;
    for (var k = 0; k < v.length; k++) {
      final a = min(v[k], v[(k + 1) % v.length]);
      final b = max(v[k], v[(k + 1) % v.length]);
      (map[a * 100 + b] ??= DieEdge(a, b)).faces.add(i);
    }
  }
  return map.values.toList();
}

DieShape _buildShape(int sides) {
  final phi = (1 + sqrt(5)) / 2;
  const s = [-1.0, 1.0];
  var verts = <Vec>[];
  switch (sides) {
    case 4:
      verts = [
        [1, 1, 1],
        [1, -1, -1],
        [-1, 1, -1],
        [-1, -1, 1],
      ];
    case 6:
      for (final x in s) {
        for (final y in s) {
          for (final z in s) {
            verts.add([x, y, z]);
          }
        }
      }
    case 8:
      for (final x in s) {
        verts.addAll([
          [x, 0, 0],
          [0, x, 0],
          [0, 0, x],
        ]);
      }
    case 10:
      const h = 1.02;
      final c = h * (1 - cos(pi / 5)) / (1 + cos(pi / 5));
      verts = [
        [0, 0, h],
        [0, 0, -h],
      ];
      for (var i = 0; i < 10; i++) {
        final z = i.isOdd ? c : -c;
        verts.add([cos(i * pi / 5), sin(i * pi / 5), z]);
      }
    case 12:
      for (final x in s) {
        for (final y in s) {
          for (final z in s) {
            verts.add([x, y, z]);
          }
          verts.addAll([
            [0, x / phi, y * phi],
            [x / phi, y * phi, 0],
            [x * phi, 0, y / phi],
          ]);
        }
      }
    case 20:
      for (final x in s) {
        for (final y in s) {
          verts.addAll([
            [0, x, y * phi],
            [x, y * phi, 0],
            [x * phi, 0, y],
          ]);
        }
      }
  }
  final r = verts.map(vLen).reduce(max);
  verts = [for (final v in verts) vMul(v, 1 / r)];
  final faces = _hull(verts);
  final up = sides == 4
      ? [for (final v in verts) vUnit(v)]
      : [for (final f in faces) f.normal];

  final labels = List<int>.filled(up.length, 0);
  if (sides == 4) {
    for (var i = 0; i < up.length; i++) {
      labels[i] = i + 1;
    }
  } else {
    final order = sides == 6
        ? const [1, 2, 3]
        : [for (var i = 0; i < sides ~/ 2; i++) i.isOdd ? sides - i : i + 1];
    var k = 0;
    for (var i = 0; i < up.length; i++) {
      if (labels[i] != 0) continue;
      final o = up.indexWhere((m) => vDot(m, up[i]) < -.999);
      labels[i] = order[k++];
      labels[o] = sides + 1 - labels[i];
    }
  }

  final tops = [
    for (final f in faces)
      () {
        final t = sides == 10
            ? f.vertices.reduce(
                (a, b) => verts[b][2].abs() > verts[a][2].abs() ? b : a,
              )
            : f.vertices[0];
        final p = sides == 6
            ? vMean([verts[f.vertices[0]], verts[f.vertices[1]]])
            : verts[t];
        return vUnit(vSub(p, f.centre));
      }(),
  ];

  Mat frame(Vec n, Vec t) => [t, vCross(n, t), n];
  bool same(Mat m) => verts.every((v) {
        final rv = mApply(m, v);
        return verts.any((w) => vLen(vSub(w, rv)) < 1e-4);
      });
  final a = frame(
    faces[0].normal,
    vUnit(vSub(verts[faces[0].vertices[0]], faces[0].centre)),
  );
  final layouts = <DieNumbering>[];
  for (final f in faces) {
    for (final q in f.vertices) {
      final b = frame(f.normal, vUnit(vSub(verts[q], f.centre)));
      final m = [
        for (var i = 0; i < 3; i++)
          [
            for (var j = 0; j < 3; j++)
              b[0][i] * a[0][j] + b[1][i] * a[1][j] + b[2][i] * a[2][j],
          ],
      ];
      if (!same(m)) continue;
      final lab = List<int>.filled(up.length, 0);
      for (var i = 0; i < up.length; i++) {
        final ru = mApply(m, up[i]);
        lab[up.indexWhere((w) => vDot(w, ru) > .999)] = labels[i];
      }
      final top = List<Vec>.filled(faces.length, const []);
      for (var i = 0; i < faces.length; i++) {
        final rn = mApply(m, faces[i].normal);
        top[faces.indexWhere((g) => vDot(g.normal, rn) > .999)] =
            mApply(m, tops[i]);
      }
      layouts.add(DieNumbering(lab, top));
    }
  }

  return DieShape._(
    sides: sides,
    vertices: verts,
    faces: faces,
    edges: _edges(faces),
    up: up,
    labels: labels,
    tops: tops,
    inertia: const {
      4: .133,
      6: .222,
      8: .2,
      10: .25,
      12: .309,
      20: .289,
    }[sides]!,
    layouts: layouts,
  );
}

/// The rotation of the real layout that puts [value] on [up], choosing the
/// one that reads most upright at rest pose [pose].
DieNumbering dieNumbering(DieShape shape, int up, Vec pose, int value) {
  final m = poseMatrix(pose);
  DieNumbering? best;
  var score = -9.0;
  for (final layout in shape.layouts) {
    if (layout.labels[up] != value) continue;
    final s = shape.sides == 4 ? 0.0 : mApply(m, layout.tops[up])[1];
    if (s > score) {
      score = s;
      best = layout;
    }
  }
  return best!;
}

// ---------------------------------------------------------------- throws

/// A precomputed throw: one pose per die per frame at [kDiceFps].
class DiceThrow {
  const DiceThrow({
    required this.sides,
    required this.radius,
    required this.frames,
    required this.up,
    required this.physics,
    required this.tries,
  });

  final int sides;

  /// Circumradius of each die in tray units.
  final double radius;
  final List<List<Vec>> frames;

  /// Index into [DieShape.up] that ends on top, per die.
  final List<int> up;

  /// True when simulated; false for [lightThrow].
  final bool physics;

  /// Physics attempts made.
  final int tries;

  Duration get duration =>
      Duration(microseconds: frames.length * 1000000 ~/ kDiceFps);
}

double _radius(int sides, int n) {
  const scale = {4: 1.08, 6: 1.0, 8: 1.0, 10: 1.0, 12: .94, 20: 1.0};
  final crowd = n > 5 && sides >= 12 ? (sides == 12 ? .86 : .92) : 1.0;
  return min(.6, .36 * sqrt(kTrayWidth * kTrayHeight / n)) *
      scale[sides]! *
      crowd;
}

/// Physics when [usesPhysics], [lightThrow] otherwise or when none of
/// [maxTries] attempts settles. Seeded by [seed], the message id.
DiceThrow diceThrow(
  String seed,
  int count,
  int sides, {
  int maxTries = kPhysicsTries,
}) {
  final s = stableHash(seed);
  final r = _radius(sides, count);
  var tries = 0;
  if (usesPhysics(count, sides)) {
    final shape = DieShape.of(sides);
    while (tries < maxTries) {
      final attempt =
          _attempt(shape, count, r, (s + tries * 7919) & 0xffffffff);
      tries++;
      if (attempt != null) {
        return DiceThrow(
          sides: sides,
          radius: r,
          frames: attempt.$1,
          up: attempt.$2,
          physics: true,
          tries: tries,
        );
      }
    }
  }
  return lightThrow(seed, count, sides, tries: tries);
}

/// Scripted roll along separate lanes. Always ends flat and apart.
DiceThrow lightThrow(String seed, int count, int sides, {int tries = 0}) {
  final shape = DieShape.of(sides);
  final rng = Random(stableHash(seed));
  double r() => rng.nextDouble();

  var rows = 1;
  var cols = count;
  var cell = min(kTrayWidth / cols, kTrayHeight / rows);
  for (var i = 2; i <= count; i++) {
    final c = (count / i).ceil();
    final size = min(kTrayWidth / c, kTrayHeight / i);
    if (size > cell + 1e-9) {
      rows = i;
      cols = c;
      cell = size;
    }
  }
  final cw = kTrayWidth / cols;
  final ch = kTrayHeight / rows;
  final radius = min(_radius(sides, count), cell / 2.06);

  final dice = <_Lane>[];
  for (var i = 0; i < count; i++) {
    final row = i % rows;
    final k = i ~/ rows;
    final inRow = (count - 1 - row) ~/ rows + 1;
    final jx = (cw - 2.04 * radius) * .5;
    final jy = (ch - 2.04 * radius) * .5;
    final x1 = ((inRow - 1) / 2 - k) * cw + (r() * 2 - 1) * jx;
    final y1 = (row - (rows - 1) / 2) * ch + (r() * 2 - 1) * jy;
    final f = (r() * shape.up.length).floor();
    final u = shape.up[f];
    final ax = vCross(u, const [0, 0, 1]);
    final q0 = vLen(ax) > 1e-6
        ? _axisQ(ax, acos(u[2].clamp(-1.0, 1.0)))
        : (u[2] > 0 ? <double>[1, 0, 0, 0] : <double>[0, 1, 0, 0]);
    dice.add(_Lane(
      x1: x1,
      y1: y1,
      x0: -kTrayWidth / 2 - radius * 1.4 - k * 2.2 * radius,
      face: f,
      q1: _qNorm(_qMul(_axisQ(const [0, 0, 1], r() * 6.283), q0)),
      t0: .16 * r(),
      span: 1.15 + .2 * r(),
      drop: radius * (1.6 + r()),
      tilt: (r() - .5) * .5,
    ));
  }
  for (var i = rows; i < count; i++) {
    dice[i]
      ..t0 = dice[i - rows].t0
      ..span = dice[i - rows].span;
  }

  Vec pose(_Lane d, double t) {
    final s = ((t - d.t0) / d.span).clamp(0.0, 1.0);
    final e = 1 - pow(1 - s, 1.75);
    final x = d.x0 + (d.x1 - d.x0) * e;
    final a = -(d.x1 - x) / (radius * .92);
    final q = _qNorm(_qMul(_axisQ([d.tilt, 1, 0], a), d.q1));
    final m = qMatrix(q);
    var low = 0.0;
    for (final v in shape.vertices) {
      low = max(low, -vDot(m[2], v) * radius);
    }
    double hop(double from, double length, double height) {
      final p = (s - from) / length;
      return height * radius * 4 * p * (1 - p);
    }

    final b = s < .22
        ? d.drop * (1 - pow(s / .22, 2))
        : s < .46
            ? hop(.22, .24, .55)
            : s < .62
                ? hop(.46, .16, .18)
                : 0.0;
    return [x, d.y1, low + b, ...q];
  }

  final end = dice.map((d) => d.t0 + d.span).reduce(max);
  return DiceThrow(
    sides: sides,
    radius: radius,
    frames: [
      for (var k = 0; k <= (end * kDiceFps).ceil() + 2; k++)
        [for (final d in dice) pose(d, k / kDiceFps)],
    ],
    up: [for (final d in dice) d.face],
    physics: false,
    tries: tries,
  );
}

class _Lane {
  _Lane({
    required this.x1,
    required this.y1,
    required this.x0,
    required this.face,
    required this.q1,
    required this.t0,
    required this.span,
    required this.drop,
    required this.tilt,
  });

  final double x1, y1, x0, drop, tilt;
  final int face;
  final Vec q1;
  double t0, span;
}

class _Body {
  _Body(this.p, this.v, this.w, this.q);

  Vec p, v, w, q;
  int still = 0;
  bool inside = false;
  Mat m = const [];
  List<Vec> r = const [];
  Vec end = const [];
}

class _Contact {
  _Contact(this.a, this.ra, this.n, this.depth, this.mu, this.e,
      [this.b, this.rb]);

  final _Body a;
  final Vec ra;
  final Vec n;
  final double depth, mu, e;
  final _Body? b;
  final Vec? rb;
  double t = 0;
  double j = 0;
}

(List<List<Vec>>, List<int>)? _attempt(
  DieShape shape,
  int n,
  double radius,
  int seed,
) {
  final rng = Random(seed);
  double r() => rng.nextDouble();
  const w = kTrayWidth, h = kTrayHeight;
  final speed = _throwSpeed * (shape.sides == 4 ? 1.15 : 1);
  final inr = shape.inradius * radius;
  final iI = 1 / (shape.inertia * radius * radius);
  final verts = [for (final v in shape.vertices) vMul(v, radius)];
  final cols = min(n, max(1, (h / (2.1 * radius)).floor()));
  final bodies = <_Body>[];
  for (var i = 0; i < n; i++) {
    final row = i ~/ cols;
    final c = i % cols;
    final inRow = min(cols, n - row * cols);
    bodies.add(_Body(
      [
        -w / 2 - radius * 1.3 - row * 2.1 * radius,
        (c - (inRow - 1) / 2) * 2.1 * radius + (r() - .5) * .1 * radius,
        radius * 1.6 + r() * radius * 1.2,
      ],
      [
        speed * (.85 + r() * .35) + row * 1.1,
        (r() - .5) * speed * .55,
        .6 + r() * 1.8,
      ],
      [
        (r() - .5) * _throwSpin,
        _throwSpin * (.7 + r() * .6),
        (r() - .5) * _throwSpin,
      ],
      _qNorm([r() - .5, r() - .5, r() - .5, r() - .5]),
    ));
  }

  const planes = <(Vec, double)>[
    ([0, 0, 1], 0),
    ([-1, 0, 0], -w / 2),
    ([0, 1, 0], -h / 2),
    ([0, -1, 0], -h / 2),
    ([1, 0, 0], -w / 2),
  ];

  Vec rel(_Contact c) {
    final u = vAdd(c.a.v, vCross(c.a.w, c.ra));
    final b = c.b;
    return b == null ? u : vSub(u, vAdd(b.v, vCross(b.w, c.rb!)));
  }

  void push(_Contact c, Vec p) {
    c.a.v = vAdd(c.a.v, p);
    c.a.w = vAdd(c.a.w, vMul(vCross(c.ra, p), iI));
    final b = c.b;
    if (b != null) {
      b.v = vSub(b.v, p);
      b.w = vSub(b.w, vMul(vCross(c.rb!, p), iI));
    }
  }

  double mass(_Contact c, Vec d) {
    final ca = vCross(c.ra, d);
    var k = 1 + iI * vDot(ca, ca);
    if (c.b != null) {
      final cb = vCross(c.rb!, d);
      k += 1 + iI * vDot(cb, cb);
    }
    return k;
  }

  final frames = <List<Vec>>[];
  var settled = false;
  const steps = 2.5 / _dt;
  for (var step = 0; step <= steps; step++) {
    for (final b in bodies) {
      b.m = qMatrix(b.q);
      b.r = [for (final v in verts) mApply(b.m, v)];
    }
    if (step % 4 == 0) {
      frames.add([
        for (final b in bodies) [...b.p, ...b.q],
      ]);
    }
    if (bodies.every((b) => b.still > 24)) {
      settled = true;
      break;
    }
    final contacts = <_Contact>[];
    for (final b in bodies) {
      b.v[2] -= _gravity * _dt;
    }
    for (var i = 0; i < n; i++) {
      final a = bodies[i];
      for (var j = i + 1; j < n; j++) {
        final b = bodies[j];
        final dx = a.p[0] - b.p[0], dy = a.p[1] - b.p[1];
        var l = sqrt(dx * dx + dy * dy);
        if (l == 0) l = 1e-6;
        final g = 2.04 * radius - l;
        if (g > 0 && (a.p[2] - b.p[2]).abs() < 2 * radius) {
          final k = _shove * g / radius * _dt / l;
          a.v[0] += dx * k;
          a.v[1] += dy * k;
          b.v[0] -= dx * k;
          b.v[1] -= dy * k;
        }
      }
      if (!a.inside && a.v[0] < 3) a.v[0] += 30 * _dt;
      if (a.inside) {
        for (var c = 0; c < 2; c++) {
          final lim = (c == 1 ? h : w) / 2 - radius * 1.01;
          final o = a.p[c].abs() - lim;
          if (o > 0) a.v[c] -= a.p[c].sign * _shove * o / radius * _dt;
        }
      }
    }
    for (final b in bodies) {
      for (var k = 0; k < planes.length; k++) {
        final (normal, d) = planes[k];
        if (k == 4 && !b.inside) {
          if (b.p[0] > -w / 2 + radius) {
            b.inside = true;
          } else {
            continue;
          }
        }
        final base = d - vDot(normal, b.p);
        for (final x in b.r) {
          final depth = base - vDot(normal, x);
          if (depth > -1e-3) {
            contacts.add(_Contact(
              b,
              x,
              normal,
              depth,
              k == 0 ? .42 : 0,
              k == 0 ? _bounce : .5,
            ));
          }
        }
      }
    }
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        if (i == j) continue;
        final a = bodies[i], b = bodies[j];
        final d = vSub(a.p, b.p);
        if (vDot(d, d) > 4 * radius * radius) continue;
        final mt = [
          for (var c = 0; c < 3; c++) [b.m[0][c], b.m[1][c], b.m[2][c]],
        ];
        for (final x in a.r) {
          final dx = vAdd(d, x);
          final l = mApply(mt, dx);
          var best = -1e9;
          DieFace? face;
          for (final f in shape.faces) {
            final s = vDot(f.normal, l) - f.offset * radius;
            if (s > best) {
              best = s;
              face = f;
            }
            if (best > 0) break;
          }
          if (best < 0) {
            contacts.add(_Contact(
              a,
              x,
              mApply(b.m, face!.normal),
              -best,
              .04,
              .35,
              b,
              dx,
            ));
          }
        }
        if (i < j) {
          final l = vLen(d);
          final o = 2 * inr - l;
          if (o > 0) {
            final normal = l != 0 ? vMul(d, 1 / l) : <double>[1, 0, 0];
            contacts.add(_Contact(
              a,
              vMul(normal, -inr),
              normal,
              o,
              0,
              .35,
              b,
              vMul(normal, inr),
            ));
          }
        }
      }
    }
    for (final c in contacts) {
      final vn = vDot(rel(c), c.n);
      c.t = (vn < -.9 ? -c.e * vn : 0) + max(0.0, c.depth - .004) * 18;
    }
    for (var it = 0; it < 8; it++) {
      for (final c in contacts) {
        final vn = vDot(rel(c), c.n);
        final o = c.j;
        c.j = max(0.0, o + (c.t - vn) / mass(c, c.n));
        final dj = c.j - o;
        if (dj != 0) push(c, vMul(c.n, dj));
        final u = rel(c);
        final tv = vSub(u, vMul(c.n, vDot(u, c.n)));
        final l = vLen(tv);
        if (l > 1e-6 && c.j > 0) {
          final dir = vMul(tv, -1 / l);
          final f = min(l / mass(c, dir), c.mu * c.j);
          push(c, vMul(dir, f / (it > 0 ? 2 : 1)));
        }
      }
    }
    for (final b in bodies) {
      final touch =
          contacts.any((c) => identical(c.a, b) && c.n[2] == 1 && c.b == null);
      var z = -1.0;
      for (final u in shape.up) {
        z = max(z, vDot(b.m[2], u));
      }
      final flat = z > .997;
      b.w = vMul(b.w, touch ? (flat ? .985 : .9945) : .9995);
      if (touch) {
        b.v[0] *= .995;
        b.v[1] *= .995;
      }
      b.p = vAdd(b.p, vMul(b.v, _dt));
      final dq = _qMul([0, ...b.w], b.q);
      b.q = _qNorm([for (var i = 0; i < 4; i++) b.q[i] + .5 * _dt * dq[i]]);
      b.still = flat && vLen(b.v) < .16 && vLen(b.w) < .5 / max(radius, .3) * .5
          ? b.still + 1
          : 0;
    }
  }
  if (!settled) return null;

  final up = <int>[];
  final rest = <Vec>[];
  for (final b in bodies) {
    final m = qMatrix(b.q);
    var bi = 0;
    var bz = -2.0;
    for (var k = 0; k < shape.up.length; k++) {
      final z = vDot(m[2], shape.up[k]);
      if (z > bz) {
        bz = z;
        bi = k;
      }
    }
    up.add(bi);
    if (bz < .9985) return null;
    if ((b.p[2] - inr).abs() > .05 * radius) return null;
    final pose = [...b.p, ...b.q];
    if (!dieInsideTray(shape, pose, radius)) return null;
    rest.add(pose);
    final u = mApply(m, shape.up[bi]);
    final ax = vCross(u, const [0, 0, 1]);
    final q = vLen(ax) > 1e-7
        ? _qNorm(_qMul(_axisQ(ax, asin(min(1.0, vLen(ax)))), b.q))
        : b.q;
    b.end = [b.p[0], b.p[1], inr, ...q];
  }
  for (var i = 0; i < n; i++) {
    for (var j = i + 1; j < n; j++) {
      if (diceOverlap(shape, rest[i], rest[j], radius)) return null;
    }
  }
  const ease = 8;
  for (var f = 1; f <= ease; f++) {
    final last = frames.last;
    frames.add([
      for (var i = 0; i < n; i++)
        [
          for (var c = 0; c < 7; c++)
            last[i][c] + (bodies[i].end[c] - last[i][c]) * (f / ease),
        ],
    ]);
  }
  return (frames, up);
}

List<Vec> _placed(DieShape shape, Vec pose, double radius) {
  final m = poseMatrix(pose);
  return [for (final v in shape.vertices) vMul(mApply(m, v), radius)];
}

/// Whether every corner of the die at [pose] is within the tray walls.
bool dieInsideTray(DieShape shape, Vec pose, double radius) =>
    _placed(shape, pose, radius).every(
      (x) =>
          (pose[0] + x[0]).abs() <= kTrayWidth / 2 + .03 &&
          (pose[1] + x[1]).abs() <= kTrayHeight / 2 + .03,
    );

/// Whether two dice of [shape] interpenetrate at poses [a] and [b].
bool diceOverlap(DieShape shape, Vec a, Vec b, double radius) {
  final d = vSub(b, a);
  if (vLen(d) > 2 * radius) return false;
  final ma = poseMatrix(a), mb = poseMatrix(b);
  final ra = _placed(shape, a, radius), rb = _placed(shape, b, radius);

  bool apart(Vec n) {
    var aMin = double.infinity, aMax = -double.infinity;
    var bMin = double.infinity, bMax = -double.infinity;
    final shift = vDot(d, n);
    for (var i = 0; i < ra.length; i++) {
      final pa = vDot(ra[i], n), pb = vDot(rb[i], n) + shift;
      aMin = min(aMin, pa);
      aMax = max(aMax, pa);
      bMin = min(bMin, pb);
      bMax = max(bMax, pb);
    }
    final slack = .03 * radius;
    return aMax <= bMin + slack || bMax <= aMin + slack;
  }

  for (final f in shape.faces) {
    if (apart(mApply(ma, f.normal)) || apart(mApply(mb, f.normal))) {
      return false;
    }
  }
  Vec edge(Mat m, DieEdge e) =>
      mApply(m, vSub(shape.vertices[e.a], shape.vertices[e.b]));
  final eb = [for (final g in shape.edges) edge(mb, g)];
  for (final e in shape.edges) {
    final ea = edge(ma, e);
    for (final g in eb) {
      final c = vCross(ea, g);
      if (vLen(c) > 1e-4 && apart(vUnit(c))) return false;
    }
  }
  return true;
}
