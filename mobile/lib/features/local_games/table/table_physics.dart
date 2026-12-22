import 'dart:math';
import 'package:flutter/material.dart';

/// A disc on a table. Positions are in table units (width [TableSim.w]).
class Puck {
  final int id;
  double x, y, vx, vy, r;
  final double mass;
  bool pocketed = false;
  Puck(
    this.id,
    this.x,
    this.y, {
    this.r = 0.028,
    this.vx = 0,
    this.vy = 0,
    this.mass = 1,
  });

  double get speed => sqrt(vx * vx + vy * vy);
}

/// Deterministic 2D discs: friction, cushion bounces, circle collisions, pockets.
///
/// Every step is split into sub-steps small enough that no disc moves more than a
/// fraction of the smallest radius, so fast shots never tunnel through a disc or a
/// cushion. Cushions always apply (a disc can never leave the table); a disc drops
/// when its centre comes within [pocketR] of a pocket centre.
///
/// It also records what happened during a shot (call [beginShot] first): the order
/// discs were pocketed, the first disc the cue disc (id 0) touched, and which discs
/// hit a cushion after that first contact. Rules code reads these to judge fouls.
class TableSim {
  final double w, h;
  final List<Puck> pucks;
  final List<Offset> pockets;
  final double pocketR;

  /// Velocity-proportional damping per second (air / cloth drag).
  final double friction;

  /// Constant rolling/sliding deceleration in table units per second squared, so a
  /// moving disc always comes to rest in finite time.
  final double rolling;
  final double restitution;
  final double cushionRestitution;

  /// Below this speed a disc is treated as stopped.
  static const double restSpeed = 0.03;

  TableSim({
    required this.w,
    required this.h,
    required this.pucks,
    required this.pockets,
    this.pocketR = 0.05,
    this.friction = 1.35,
    this.rolling = 0.12,
    this.restitution = 0.86,
    double? cushionRestitution,
  }) : cushionRestitution = cushionRestitution ?? restitution;

  // ---- Shot events ----
  final List<int> pocketOrder = [];
  int? firstHit;
  final Set<int> cushionAfterContact = {};
  final Set<int> cushionBalls = {};

  void beginShot() {
    pocketOrder.clear();
    firstHit = null;
    cushionAfterContact.clear();
    cushionBalls.clear();
  }

  bool get resting => pucks.every((p) => p.pocketed || p.speed < restSpeed);

  Puck byId(int id) => pucks.firstWhere((p) => p.id == id);

  /// Stops everything (used as a safety net if motion ever runs too long).
  void halt() {
    for (final p in pucks) {
      p.vx = 0;
      p.vy = 0;
    }
  }

  /// True when a disc of radius [r] at ([x], [y]) would overlap another disc on the
  /// table (ignoring [exceptId]) or stick out past a cushion.
  bool blocked(double x, double y, double r, {int? exceptId}) {
    if (x < r || x > w - r || y < r || y > h - r) return true;
    for (final p in pucks) {
      if (p.pocketed || p.id == exceptId) continue;
      final dx = p.x - x, dy = p.y - y;
      if (dx * dx + dy * dy < (p.r + r) * (p.r + r)) return true;
    }
    for (final c in pockets) {
      if ((Offset(x, y) - c).distance < pocketR) return true;
    }
    return false;
  }

  /// Advances [dt] seconds.
  void step(double dt) {
    if (dt <= 0) return;
    var maxSpeed = 0.0;
    var minR = double.infinity;
    for (final p in pucks) {
      if (p.pocketed) continue;
      maxSpeed = max(maxSpeed, p.speed);
      minR = min(minR, p.r);
    }
    if (minR == double.infinity) return;
    // At least 180 slices a second, and never more than 40% of the smallest radius
    // of travel per slice (two discs closing head-on still overlap before passing).
    final byTime = (dt * 180).ceil();
    final byDistance = (maxSpeed * dt / (minR * 0.4)).ceil();
    final n = max(1, max(byTime, byDistance)).clamp(1, 4000);
    final slice = dt / n;
    for (var i = 0; i < n; i++) {
      _once(slice);
    }
  }

  void _once(double dt) {
    for (final p in pucks) {
      if (p.pocketed) continue;
      var s = p.speed;
      if (s > 0) {
        final damp = max(0.0, 1 - friction * dt);
        final next = max(0.0, s * damp - rolling * dt);
        if (next < restSpeed) {
          p.vx = 0;
          p.vy = 0;
        } else {
          p.vx *= next / s;
          p.vy *= next / s;
        }
      }
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      if (_tryPocket(p)) continue;
      var hit = false;
      if (p.x < p.r) {
        p.x = p.r;
        p.vx = p.vx.abs() * cushionRestitution;
        hit = true;
      } else if (p.x > w - p.r) {
        p.x = w - p.r;
        p.vx = -p.vx.abs() * cushionRestitution;
        hit = true;
      }
      if (p.y < p.r) {
        p.y = p.r;
        p.vy = p.vy.abs() * cushionRestitution;
        hit = true;
      } else if (p.y > h - p.r) {
        p.y = h - p.r;
        p.vy = -p.vy.abs() * cushionRestitution;
        hit = true;
      }
      if (hit) {
        cushionBalls.add(p.id);
        if (firstHit != null) cushionAfterContact.add(p.id);
        _tryPocket(p);
      }
    }
    for (var i = 0; i < pucks.length; i++) {
      for (var j = i + 1; j < pucks.length; j++) {
        final a = pucks[i], b = pucks[j];
        if (a.pocketed || b.pocketed) continue;
        final dx = b.x - a.x, dy = b.y - a.y;
        final minD = a.r + b.r;
        final d2 = dx * dx + dy * dy;
        if (d2 >= minD * minD || d2 < 1e-16) continue;
        final dist = sqrt(d2);
        final nx = dx / dist, ny = dy / dist;
        final overlap = minD - dist;
        final share = b.mass / (a.mass + b.mass);
        a.x -= nx * overlap * share;
        a.y -= ny * overlap * share;
        b.x += nx * overlap * (1 - share);
        b.y += ny * overlap * (1 - share);
        final rel = (a.vx - b.vx) * nx + (a.vy - b.vy) * ny;
        if (rel > 0) {
          if (firstHit == null) {
            if (a.id == 0) firstHit = b.id;
            if (b.id == 0) firstHit = a.id;
          }
          final impulse = rel * (1 + restitution) / (1 / a.mass + 1 / b.mass);
          a.vx -= impulse * nx / a.mass;
          a.vy -= impulse * ny / a.mass;
          b.vx += impulse * nx / b.mass;
          b.vy += impulse * ny / b.mass;
        }
      }
    }
  }

  bool _tryPocket(Puck p) {
    for (final c in pockets) {
      if ((Offset(p.x, p.y) - c).distance < pocketR) {
        p.pocketed = true;
        p.vx = 0;
        p.vy = 0;
        p.x = c.dx;
        p.y = c.dy;
        pocketOrder.add(p.id);
        return true;
      }
    }
    return false;
  }
}
