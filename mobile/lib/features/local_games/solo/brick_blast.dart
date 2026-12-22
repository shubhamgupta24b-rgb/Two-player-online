import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/audio/game_audio.dart';
import '../../../core/ui/tokens.dart';
import '../shell/local_game_info.dart';
import '../shell/ticking_play.dart';
import 'solo_common.dart';

const _cols = 8, _rows = 10, _height = 10.8;
const _floor = 10.35, _radius = .105, _speed = 13.0;
const _volleySize = 32, _launchGap = .046;
const _diagonal = .7071067811865476;

enum _Shape { square, left, right }

class _Brick {
  final int column;
  int row;
  final _Shape shape;
  int hp;
  final int strength;
  int lastHit = -1000;

  _Brick(this.column, this.row, this.shape, this.hp) : strength = hp;

  // Outward planes in cell coordinates. The triangle's diagonal reflects balls
  // just like its vertical and horizontal edges.
  Iterable<(Offset, double)> get planes sync* {
    const inset = .055, edge = 1 - inset;
    yield (const Offset(0, -1), -inset);
    if (shape != _Shape.right) yield (const Offset(-1, 0), -inset);
    if (shape != _Shape.left) yield (const Offset(1, 0), edge);
    switch (shape) {
      case _Shape.square:
        yield (const Offset(0, 1), edge);
      case _Shape.left:
        yield (const Offset(_diagonal, _diagonal), _diagonal);
      case _Shape.right:
        yield (const Offset(-_diagonal, _diagonal), 0);
    }
  }

  Path path(double scale) {
    final cell = Rect.fromLTWH(
      column * scale,
      row * scale,
      scale,
      scale,
    ).deflate(scale * .055);
    if (shape == _Shape.square) {
      return Path()
        ..addRRect(RRect.fromRectAndRadius(cell, Radius.circular(scale * .1)));
    }
    return Path()
      ..moveTo(cell.left, cell.top)
      ..lineTo(cell.right, cell.top)
      ..lineTo(shape == _Shape.left ? cell.left : cell.right, cell.bottom)
      ..close();
  }
}

class _Ball {
  Offset position, velocity;
  _Ball(this.position, this.velocity);
}

typedef _Impact = ({double time, Offset normal, _Brick? brick});

double _dot(Offset a, Offset b) => a.dx * b.dx + a.dy * b.dy;

class BrickBlastLogic extends SoloLogic {
  final Random _random;
  final _bricks = <_Brick>[];
  final _balls = <_Ball>[];
  Offset _origin = const Offset(_cols / 2, _floor);
  Offset? _direction;
  double? _firstReturn;
  double _untilLaunch = 0;
  double _volleyAge = 0;
  int _remaining = 0;
  int _last = 0;
  int wave = 1;

  BrickBlastLogic({Random? random}) : _random = random ?? Random() {
    for (var row = 0; row < 4; row++) {
      _addRow(row);
    }
  }

  bool get firing => _remaining > 0 || _balls.isNotEmpty;
  int get ballsInPlay => _remaining + _balls.length;
  int get brickCount => _bricks.length;

  void aim(Offset target) {
    if (firing || over) return;
    final delta = target - _origin;
    final direction = Offset(delta.dx, min(delta.dy, -.28));
    _direction = direction / direction.distance;
    // Shallow shots otherwise spend too long travelling along a single row.
    if (_direction!.dy > -.24) {
      _direction = Offset(delta.dx.sign * sqrt(1 - .24 * .24), -.24);
    }
    notifyListeners();
  }

  void cancelAim() {
    if (firing || _direction == null) return;
    _direction = null;
    notifyListeners();
  }

  void launch() {
    if (firing || over || _direction == null) return;
    _remaining = _volleySize;
    _untilLaunch = 0;
    _volleyAge = 0;
    _firstReturn = null;
    GameAudio.sfx('shoot');
    notifyListeners();
  }

  void recall() {
    if (!firing || over) return;
    _finishVolley();
    notifyListeners();
  }

  void _addRow(int row) {
    final columns = List.generate(_cols, (column) => column)..shuffle(_random);
    for (final column in columns.take(3 + _random.nextInt(3))) {
      final shape = _random.nextInt(4);
      final hp = min(170, 8 + wave * 3 + _random.nextInt(19));
      _bricks.add(
        _Brick(column, row, switch (shape) {
          0 => _Shape.left,
          1 => _Shape.right,
          _ => _Shape.square,
        }, hp),
      );
    }
  }

  void _finishVolley() {
    _origin = Offset(_firstReturn ?? _origin.dx, _floor);
    _balls.clear();
    _remaining = 0;
    _direction = null;
    if (_bricks.any((brick) => brick.row == _rows - 1)) {
      gameOver(200);
      return;
    }
    for (final brick in _bricks) {
      brick.row++;
    }
    wave++;
    _addRow(0);
  }

  @override
  void step(int now) {
    final dt = ((now - _last) / 1000).clamp(0.0, .04);
    _last = now;
    if (!firing || dt == 0) return;
    _volleyAge += dt;
    _untilLaunch -= dt;
    if (_remaining > 0 && _untilLaunch <= 0) {
      _balls.add(_Ball(_origin, _direction! * _speed));
      _remaining--;
      _untilLaunch += _launchGap;
    }
    final previousScore = score;
    _balls.removeWhere((ball) => _move(ball, dt));
    if (score - previousScore >= 10) GameAudio.sfx('pop');
    if (!firing || _volleyAge >= 15) _finishVolley();
    notifyListeners();
  }

  bool _move(_Ball ball, double dt) {
    for (var bounces = 0; dt > .000001 && bounces < 6; bounces++) {
      final hit = _impact(ball.position, ball.velocity, dt);
      if (hit == null) {
        ball.position += ball.velocity * dt;
        return false;
      }
      ball.position += ball.velocity * hit.time;
      if (hit.normal == Offset.zero) {
        _firstReturn ??= ball.position.dx.clamp(_radius, _cols - _radius);
        return true;
      }
      final brick = hit.brick;
      if (brick != null) {
        brick.lastHit = now;
        brick.hp--;
        score++;
        if (brick.hp == 0) {
          score += 10;
          _bricks.remove(brick);
        }
      }
      ball.position += hit.normal * .0001;
      ball.velocity -= hit.normal * (2 * _dot(ball.velocity, hit.normal));
      dt -= hit.time;
    }
    return false;
  }

  _Impact? _impact(Offset position, Offset velocity, double duration) {
    _Impact? hit;
    var limit = duration;
    void check(double time, Offset normal) {
      if (time < 0 || time > limit) return;
      limit = time;
      hit = (time: time, normal: normal, brick: null);
    }

    if (velocity.dx < 0) {
      check((_radius - position.dx) / velocity.dx, const Offset(1, 0));
    } else if (velocity.dx > 0) {
      check((_cols - _radius - position.dx) / velocity.dx, const Offset(-1, 0));
    }
    if (velocity.dy < 0) {
      check((_radius - position.dy) / velocity.dy, const Offset(0, 1));
    } else if (velocity.dy > 0) {
      check((_floor - position.dy) / velocity.dy, Offset.zero);
    }
    for (final brick in _bricks) {
      final p =
          position - Offset(brick.column.toDouble(), brick.row.toDouble());
      final end = p + velocity * limit;
      if (min(p.dx, end.dx) > 1 + _radius ||
          max(p.dx, end.dx) < -_radius ||
          min(p.dy, end.dy) > 1 + _radius ||
          max(p.dy, end.dy) < -_radius) {
        continue;
      }
      var enter = -double.infinity, exit = limit;
      var normal = Offset.zero;
      for (final (axis, edge) in brick.planes) {
        final distance = edge + _radius - _dot(axis, p);
        final speed = _dot(axis, velocity);
        if (speed.abs() < .000001) {
          if (distance < 0) exit = -1;
        } else if (speed > 0) {
          exit = min(exit, distance / speed);
        } else if (distance / speed > enter) {
          enter = distance / speed;
          normal = axis;
        }
      }
      if (exit >= 0 && enter >= -0.000001 && enter <= exit) {
        limit = max(0, enter);
        hit = (time: limit, normal: normal, brick: brick);
      }
    }
    return hit;
  }

  Iterable<Offset> get _guide sync* {
    final direction = _direction;
    if (direction == null || firing) return;
    var start = _origin, ray = direction;
    for (var segment = 0; segment < 3; segment++) {
      final hit = _impact(start, ray, 14);
      final distance = hit?.time ?? 14;
      for (var d = .27; d < distance; d += .24) {
        yield start + ray * d;
      }
      if (hit == null || hit.brick != null || hit.normal == Offset.zero) return;
      start += ray * distance + hit.normal * .0001;
      ray -= hit.normal * (2 * _dot(ray, hit.normal));
    }
  }
}

final brickBlastInfo = LocalGameInfo(
  id: 'brick_blast',
  title: 'Brick Blast',
  emoji: '🧱',
  color: const Color(0xFF197C83),
  tagline: 'Aim a volley and break the wall.',
  rules: const [
    'Touch or drag on the board to aim. Release to launch a volley.',
    'Every hit drops a brick’s number. At zero, the brick breaks for bonus points.',
    'The first ball back sets the next launch spot. Recall ends the volley early.',
    'A new row arrives after every volley. Keep bricks away from the bottom line.',
  ],
  scoreUnit: 'points',
  splitScreen: false,
  minPlayers: 1,
  maxPlayers: 1,
  play: (players, onFinished) => TickingPlay<BrickBlastLogic>(
    create: BrickBlastLogic.new,
    onFinished: onFinished,
    builder: (context, game) => SoloFrame(
      title: 'Brick Blast',
      score: game.score,
      extra: 'Wave ${game.wave}',
      child: _BlastBoard(game),
    ),
  ),
);

class _BlastBoard extends StatelessWidget {
  final BrickBlastLogic game;
  const _BlastBoard(this.game);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth > constraints.maxHeight * 1.24;
      final side = SizedBox(
        width: wide ? 170 : null,
        height: wide ? null : 54,
        child: Center(
          child: game.firing
              ? OutlinedButton.icon(
                  onPressed: game.recall,
                  icon: const Icon(Icons.keyboard_double_arrow_down_rounded),
                  label: Text(
                    'Recall · ${game.ballsInPlay.toString().padLeft(2, '0')}',
                  ),
                )
              : Text(
                  game.over
                      ? 'Bricks reached the line'
                      : 'Aim and release · $_volleySize balls',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
        ),
      );
      final board = Expanded(
        child: Center(
          child: AspectRatio(
            aspectRatio: _cols / _height,
            child: LayoutBuilder(
              builder: (context, bounds) {
                final scale = bounds.maxWidth / _cols;
                final canAim = !game.firing && !game.over;
                return Focus(
                  onKeyEvent: (_, event) {
                    if (canAim &&
                        event is KeyDownEvent &&
                        event.logicalKey == LogicalKeyboardKey.space) {
                      game.aim(const Offset(_cols / 2, 0));
                      game.launch();
                      return KeyEventResult.handled;
                    }
                    return KeyEventResult.ignored;
                  },
                  child: Semantics(
                    label: 'Brick Blast board. Aim and release to shoot.',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: canAim
                          ? (d) => game.aim(d.localPosition / scale)
                          : null,
                      onTap: canAim ? game.launch : null,
                      onPanStart: canAim
                          ? (d) => game.aim(d.localPosition / scale)
                          : null,
                      onPanUpdate: canAim
                          ? (d) => game.aim(d.localPosition / scale)
                          : null,
                      onPanEnd: canAim ? (_) => game.launch() : null,
                      onPanCancel: canAim ? game.cancelAim : null,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: CustomPaint(
                          painter: _BlastPainter(game),
                          size: bounds.biggest,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
      return wide
          ? Row(children: [board, side])
          : Column(children: [board, side]);
    },
  );
}

class _BlastPainter extends CustomPainter {
  final BrickBlastLogic game;
  _BlastPainter(this.game);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / _cols;
    final paint = Paint();
    final area = Offset.zero & size;
    canvas.drawRect(area, paint..color = const Color(0xFF16192B));
    paint
      ..color = const Color(0xFF292E45)
      ..strokeWidth = 1;
    for (var x = 1; x < _cols; x++) {
      canvas.drawLine(
        Offset(x * scale, 0),
        Offset(x * scale, _rows * scale),
        paint,
      );
    }
    for (var y = 1; y < _rows; y++) {
      canvas.drawLine(
        Offset(0, y * scale),
        Offset(size.width, y * scale),
        paint,
      );
    }
    canvas.drawLine(
      Offset(0, _rows * scale),
      Offset(size.width, _rows * scale),
      paint
        ..color = game.over ? const Color(0xFFFF587E) : const Color(0xFF6C546D),
    );
    for (final brick in game._bricks) {
      final base = switch (brick.strength) {
        <= 25 => const Color(0xFF6CE4D2),
        <= 40 => const Color(0xFFADC1FF),
        <= 65 => const Color(0xFFFFCA86),
        _ => const Color(0xFFFF8CB2),
      };
      final path = brick.path(scale);
      final bounds = path.getBounds();
      final flash = (1 - (game.now - brick.lastHit) / 100).clamp(0.0, 1.0);
      canvas.drawPath(
        path,
        paint
          ..color = Colors.white
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(base, Colors.white, .24 + flash * .42)!,
              Color.lerp(base, const Color(0xFF433656), .18)!,
            ],
          ).createShader(bounds),
      );
      paint
        ..shader = null
        ..style = PaintingStyle.stroke
        ..strokeWidth = scale * .035
        ..color = Colors.white38;
      canvas.drawPath(path, paint);
      paint.style = PaintingStyle.fill;
      final x = switch (brick.shape) {
        _Shape.left => .34,
        _Shape.right => .66,
        _Shape.square => .5,
      };
      final label = TextPainter(
        text: TextSpan(
          text: '${brick.hp}',
          style: TextStyle(
            fontFamily: Fonts.display,
            fontSize: scale * (brick.shape == _Shape.square ? .42 : .33),
            color: const Color(0xFF232339),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final y = brick.shape == _Shape.square ? .5 : .29;
      label.paint(
        canvas,
        Offset(
          (brick.column + x) * scale - label.width / 2,
          (brick.row + y) * scale - label.height / 2,
        ),
      );
      label.dispose();
    }
    for (final point in game._guide) {
      canvas.drawCircle(
        point * scale,
        scale * .043,
        paint..color = const Color(0xFFC1FDEE),
      );
    }
    final launcher = (game._firstReturn ?? game._origin.dx);
    canvas.drawCircle(
      Offset(launcher, _floor) * scale,
      scale * .22,
      paint..color = const Color(0xFF394260),
    );
    void ball(Offset position) {
      canvas.drawCircle(
        position * scale,
        scale * _radius,
        paint..color = const Color(0xFFFFD694),
      );
      canvas.drawCircle(
        (position - const Offset(.027, .028)) * scale,
        scale * .035,
        paint..color = const Color(0xFFFFF4DA),
      );
    }

    if (!game.firing) ball(game._origin);
    for (final shot in game._balls) {
      ball(shot.position);
    }
  }

  @override
  bool shouldRepaint(covariant _BlastPainter oldDelegate) => true;
}
