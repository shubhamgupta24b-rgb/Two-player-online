import 'package:flutter/material.dart';
import '../../../core/ui/components.dart';
import '../../guess_person/models/gp_player.dart';
import '../widgets/dice.dart';
import 'game_hud.dart' show sentence;

/// A seat around the board. The four corners sit outside the board; the two
/// mid-edge slots are used when a game has 5 or 6 players.
enum BoardSlot {
  topLeft,
  topCenter,
  topRight,
  bottomLeft,
  bottomCenter,
  bottomRight,
  midLeft,
  midRight,
}

extension BoardSlotX on BoardSlot {
  bool get isLeft =>
      this == BoardSlot.topLeft ||
      this == BoardSlot.bottomLeft ||
      this == BoardSlot.midLeft;
  bool get isMid => this == BoardSlot.midLeft || this == BoardSlot.midRight;
  bool get isTop =>
      this == BoardSlot.topLeft ||
      this == BoardSlot.topCenter ||
      this == BoardSlot.topRight;
}

/// Where each player sits around the board.
class CornerSeats {
  /// Ludo board seats: 0 top-left, 1 top-right, 2 bottom-right, 3 bottom-left.
  /// 2-player Ludo uses opposite yards (seats 0 and 2).
  static const ludoSlot = [
    BoardSlot.topLeft,
    BoardSlot.topRight,
    BoardSlot.bottomRight,
    BoardSlot.bottomLeft,
  ];

  /// Map Ludo's [seats] list (player index → board corner) onto slots.
  static Map<int, BoardSlot> fromLudo(List<int> seats) => {
        for (var i = 0; i < seats.length; i++) i: ludoSlot[seats[i] % 4],
      };

  /// Score corners for every game: 2 players sit on diagonally opposite corners
  /// (player 0 bottom-left, player 1 top-right), 3-4 players fill all four
  /// corners (bottom-left, top-right, top-left, bottom-right), and a 5th and 6th
  /// player take the left and right edge midpoints.
  static Map<int, BoardSlot> around(int count) {
    const order = [
      BoardSlot.bottomLeft,
      BoardSlot.topRight,
      BoardSlot.topLeft,
      BoardSlot.bottomRight,
      BoardSlot.midLeft,
      BoardSlot.midRight,
    ];
    if (count <= 1) return {0: BoardSlot.topLeft};
    return {for (var i = 0; i < count && i < 6; i++) i: order[i]};
  }

  /// Two-player "facing" seats: player 0 at the near/bottom-left edge
  /// (chess White, checkers near), player 1 at the far/top-right corner.
  static Map<int, BoardSlot> facing(int count, {int? near}) {
    final n = near ?? 0;
    final far = count > 1 ? 1 - n : n;
    if (count <= 1) return {n: BoardSlot.bottomLeft};
    return {n: BoardSlot.bottomLeft, far: BoardSlot.topRight};
  }
}

/// Lays the [board] in the centre with a player pod in each occupied corner
/// (and mid-edge slots for 5–6 players). Top pods sit above the board, bottom
/// pods below it, so dice and turn badges sit right outside each player's seat.
class CornerPodsAround extends StatelessWidget {
  final List<GpPlayer> players;
  final Map<int, BoardSlot> seats;
  final int? turn;
  final Widget board;
  final String? Function(int i)? score;
  final String? Function(int i)? tag;
  final Widget? Function(int i)? detail;
  final Widget? Function(int i)? action;
  final String? Function(int i)? prompt;
  final String? status;
  final Set<int> dimmed;

  const CornerPodsAround({
    super.key,
    required this.players,
    required this.seats,
    required this.board,
    this.turn,
    this.score,
    this.tag,
    this.detail,
    this.action,
    this.prompt,
    this.status,
    this.dimmed = const {},
  });

  @override
  Widget build(BuildContext context) {
    Widget? pod(BoardSlot slot) {
      final i = seats.entries
          .where((e) => e.value == slot)
          .map((e) => e.key)
          .firstOrNull;
      if (i == null || i >= players.length) return null;
      final p = players[i];
      final active = turn == i;
      return PlayerCornerPod(
        slot: slot,
        name: p.name,
        color: p.color,
        seat: PlayerPalette.indexOf(p.color) ?? i,
        score: score?.call(i),
        tag: tag?.call(i),
        prompt: prompt?.call(i),
        detail: detail?.call(i),
        action: action?.call(i),
        active: active,
        dim: dimmed.contains(i) || (turn != null && !active),
      );
    }

    Widget row(BoardSlot left, BoardSlot? mid, BoardSlot right, bool top) {
      final l = pod(left), m = mid == null ? null : pod(mid), r = pod(right);
      if (l == null && m == null && r == null) {
        return const SizedBox.shrink();
      }
      final align = top ? CrossAxisAlignment.start : CrossAxisAlignment.end;
      return Padding(
        padding: EdgeInsets.only(bottom: top ? 8 : 0, top: top ? 10 : 8),
        child: Row(
          crossAxisAlignment: align,
          children: [
            Expanded(
              child: Align(
                alignment: top ? Alignment.topLeft : Alignment.bottomLeft,
                child: l ?? const SizedBox.shrink(),
              ),
            ),
            if (mid != null)
              Expanded(
                child: Align(
                  alignment: top ? Alignment.topCenter : Alignment.bottomCenter,
                  child: m ?? const SizedBox.shrink(),
                ),
              ),
            Expanded(
              child: Align(
                alignment: top ? Alignment.topRight : Alignment.bottomRight,
                child: r ?? const SizedBox.shrink(),
              ),
            ),
          ],
        ),
      );
    }

    final midL = pod(BoardSlot.midLeft), midR = pod(BoardSlot.midRight);
    final hasTopMid = seats.containsValue(BoardSlot.topCenter);
    final hasBotMid = seats.containsValue(BoardSlot.bottomCenter);
    final statusLine = (status == null || status!.isEmpty)
        ? null
        : Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              stripEmoji(status!),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: Fonts.body,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: Color(0xFFD9D2C5),
                height: 1.2,
              ),
            ),
          );

    return Column(children: [
      row(BoardSlot.topLeft, hasTopMid ? BoardSlot.topCenter : null,
          BoardSlot.topRight, true),
      if (statusLine != null) statusLine,
      Expanded(
        child: Row(children: [
          if (midL != null) SizedBox(width: 62, child: Center(child: midL)),
          Expanded(child: Center(child: board)),
          if (midR != null) SizedBox(width: 62, child: Center(child: midR)),
        ]),
      ),
      row(BoardSlot.bottomLeft, hasBotMid ? BoardSlot.bottomCenter : null,
          BoardSlot.bottomRight, false),
    ]);
  }
}

/// One player's espresso plaque at a board corner: badge, name, score/progress,
/// and (for dice games) their own ivory die.
class PlayerCornerPod extends StatelessWidget {
  final BoardSlot slot;
  final String name;
  final Color color;
  final int seat;
  final String? score;
  final String? tag;
  final String? prompt;
  final Widget? detail;
  final Widget? action;
  final bool active;
  final bool dim;
  final bool compact;

  const PlayerCornerPod({
    super.key,
    required this.slot,
    required this.name,
    required this.color,
    required this.seat,
    this.score,
    this.tag,
    this.prompt,
    this.detail,
    this.action,
    this.active = false,
    this.dim = false,
    this.compact = false,
  });

  /// The slim vertical plaque used at the left/right edge midpoints.
  Widget _midPlaque() {
    final ink = active ? const Color(0xFFF3EFE6) : const Color(0xFFD9D2C5);
    return Semantics(
      label:
          '$name${score != null ? ', $score' : ''}${active ? ', playing now' : ''}',
      container: true,
      child: Opacity(
        opacity: dim && !active ? 0.55 : 1,
        child: Container(
          width: 58,
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 5),
          decoration: BoxDecoration(
            color: active ? const Color(0xFF3A3632) : const Color(0xFF2C2A27),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: active
                  ? Color.lerp(color, const Color(0xFFFFD23F), 0.45)!
                  : const Color(0x40D9D2C5),
              width: active ? 2 : 1,
            ),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            PlayerBadge(
                index: seat,
                size: 24,
                color: color,
                initial: name.isEmpty ? null : name),
            const SizedBox(height: 3),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: Fonts.body,
                fontSize: 11,
                fontWeight: FontWeight.w900,
                color: ink,
                height: 1.1,
              ),
            ),
            if (score != null)
              Text(
                score!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: Fonts.display,
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: ink,
                  height: 1.1,
                ),
              ),
            if (tag != null && tag!.isNotEmpty)
              Text(
                tag!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: Fonts.body,
                  fontSize: 9,
                  fontWeight: FontWeight.w900,
                  color: color,
                ),
              ),
            if (detail != null)
              Padding(padding: const EdgeInsets.only(top: 2), child: detail!),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (slot.isMid) return _midPlaque();
    final ink = active ? const Color(0xFFF3EFE6) : const Color(0xFFD9D2C5);
    final align =
        slot.isLeft ? CrossAxisAlignment.start : CrossAxisAlignment.end;

    Widget nameRow({required bool tight}) => Row(children: [
          if (!tight && slot.isLeft) ...[
            PlayerBadge(
                index: seat,
                size: 22,
                color: color,
                initial: name.isEmpty ? null : name),
            const SizedBox(width: 6),
          ],
          if (tight)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: PlayerBadge(index: seat, size: 16, color: color),
            ),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: slot.isLeft ? TextAlign.left : TextAlign.right,
              style: TextStyle(
                fontFamily: Fonts.body,
                fontSize: tight ? 12 : 13,
                fontWeight: FontWeight.w900,
                color: ink,
                height: 1.1,
              ),
            ),
          ),
          if (score != null) ...[
            const SizedBox(width: 4),
            Text(
              score!,
              style: TextStyle(
                fontFamily: Fonts.display,
                fontSize: tight ? 14 : 16,
                fontWeight: FontWeight.w900,
                color: ink,
                height: 1,
              ),
            ),
          ],
          if (!tight && !slot.isLeft) ...[
            const SizedBox(width: 6),
            PlayerBadge(
                index: seat,
                size: 22,
                color: color,
                initial: name.isEmpty ? null : name),
          ],
        ]);

    Widget info({required bool tight}) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: align,
          children: [
            nameRow(tight: tight),
            if (prompt != null && prompt!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  sentence(stripEmoji(prompt!)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: slot.isLeft ? TextAlign.left : TextAlign.right,
                  style: TextStyle(
                    fontFamily: Fonts.body,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: active ? const Color(0xFFFFD23F) : ink,
                  ),
                ),
              ),
            if (detail != null)
              Padding(padding: const EdgeInsets.only(top: 3), child: detail!),
          ],
        );

    final label =
        '$name${score != null ? ', $score' : ''}${active ? ', playing now' : ''}${prompt != null ? ', $prompt' : ''}';

    return Semantics(
      label: label,
      container: true,
      child: Opacity(
        opacity: dim && !active ? 0.55 : 1,
        child: LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth.isFinite ? box.maxWidth : 220.0;
          final stacked = action != null && w < 148;
          // Hug the corner instead of stretching across half the row.
          final podW = stacked
              ? w
              : (w.isFinite ? w.clamp(0, 204).toDouble() : 204.0);
          final body = stacked
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: align,
                  children: [
                    info(tight: true),
                    if (action != null)
                      Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: action!),
                  ],
                )
              : Row(
                  children: [
                    if (slot.isLeft && action != null) ...[
                      action!,
                      const SizedBox(width: 6),
                    ],
                    Expanded(child: info(tight: false)),
                    if (!slot.isLeft && action != null) ...[
                      const SizedBox(width: 6),
                      action!,
                    ],
                  ],
                );
          return ConstrainedBox(
            constraints: BoxConstraints(minHeight: compact ? 40 : 56, maxWidth: 220),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: podW,
              padding: compact
                  ? const EdgeInsets.fromLTRB(6, 3, 6, 3)
                  : const EdgeInsets.fromLTRB(6, 5, 6, 5),
              decoration: BoxDecoration(
                color:
                    active ? const Color(0xFF3A3632) : const Color(0xFF2C2A27),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: active
                      ? Color.lerp(color, const Color(0xFFFFD23F), 0.45)!
                      : const Color(0x40D9D2C5),
                  width: active ? 2 : 1,
                ),
                boxShadow: active
                    ? [
                        BoxShadow(
                          color: color.withValues(alpha: 0.45),
                          blurRadius: 10,
                          spreadRadius: 0.5,
                        ),
                      ]
                    : const [
                        BoxShadow(
                          color: Color(0x66000000),
                          blurRadius: 6,
                          offset: Offset(0, 2),
                        ),
                      ],
              ),
              child: Stack(clipBehavior: Clip.none, children: [
                body,
                if (tag != null && tag!.isNotEmpty)
                  Positioned(
                    top: -14,
                    left: slot.isLeft ? 6 : null,
                    right: slot.isLeft ? null : 6,
                    child: EdgeTag(tag!, color: color),
                  ),
              ]),
            ),
          );
        }),
      ),
    );
  }
}

/// A 56dp-tappable ivory die for the active player, or a dim static face
/// for everyone else (so [RollingDice] stays a unique tap target).
class CornerDie extends StatelessWidget {
  final int value;
  final int rollId;
  final Color color;
  final VoidCallback? onRoll;
  final bool active;

  const CornerDie({
    super.key,
    required this.value,
    required this.rollId,
    required this.color,
    this.onRoll,
    this.active = false,
  });

  static const double _face = 52;
  static const double _hit = 56;

  @override
  Widget build(BuildContext context) {
    final child = active
        ? RollingDice(
            value: value,
            rollId: rollId,
            color: color,
            size: _face,
            onTap: onRoll,
          )
        : Opacity(
            opacity: 0.72,
            child: DiceFace(value: value.clamp(1, 6), size: _face),
          );
    return ExcludeSemantics(
      excluding: active,
      child: SizedBox(
        width: _hit,
        height: _hit,
        child: Center(child: child),
      ),
    );
  }
}

/// Compact "TURN" chip used in non-dice board games when a pod has no die.
class TurnBadge extends StatelessWidget {
  final bool active;
  const TurnBadge({super.key, required this.active});

  @override
  Widget build(BuildContext context) {
    if (!active) return const SizedBox.shrink();
    return Container(
      constraints: const BoxConstraints(minWidth: 56, minHeight: 28),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFFFD23F),
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Text(
        'TURN',
        style: TextStyle(
          fontFamily: Fonts.body,
          fontSize: 11,
          fontWeight: FontWeight.w900,
          color: Color(0xFF2A1A08),
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}
