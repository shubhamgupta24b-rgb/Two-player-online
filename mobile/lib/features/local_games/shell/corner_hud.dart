import 'package:flutter/material.dart';
import '../../guess_person/models/gp_player.dart';
import '../../../core/ui/components.dart';
import 'corner_pods.dart';

/// What one player's corner pod shows. Games describe it through [GameHud] /
/// [ScoreHud]; the [CornerHudHost] draws it.
class HudPodData {
  final String name;
  final Color color;
  final int seat;
  final String? score;
  final String? tag;
  final String? prompt;
  final Widget? detail;
  final bool active;
  final bool dim;
  const HudPodData({
    required this.name,
    required this.color,
    required this.seat,
    this.score,
    this.tag,
    this.prompt,
    this.detail,
    this.active = false,
    this.dim = false,
  });

  /// Same visible text/state (widgets in [detail] are never equal, so a pod
  /// with one always counts as changed).
  bool sameAs(HudPodData o) =>
      name == o.name &&
      color == o.color &&
      seat == o.seat &&
      score == o.score &&
      tag == o.tag &&
      prompt == o.prompt &&
      active == o.active &&
      dim == o.dim &&
      detail == null &&
      o.detail == null;
}

/// Where every game puts its players' scores: 1 player top-left; 2 players on
/// diagonally opposite corners (the local player bottom-left, the opponent
/// top-right); 3-4 players on all four corners; 5-6 players also on the left
/// and right edge midpoints.
class CornerHud {
  static const _order = [
    BoardSlot.bottomLeft,
    BoardSlot.topRight,
    BoardSlot.topLeft,
    BoardSlot.bottomRight,
    BoardSlot.midLeft,
    BoardSlot.midRight,
  ];

  static BoardSlot slotFor(int i, int me, int count) {
    if (count <= 1) return BoardSlot.topLeft;
    return _order[((i - me) % count) % _order.length];
  }

  static CornerHudHostState? of(BuildContext context) =>
      context.findAncestorStateOfType<CornerHudHostState>();

  /// The pod for [slot], or null when no player sits there.
  static Widget? podAt(BoardSlot slot, List<HudPodData> data, int me,
      {bool compact = true, BoardSlot? render}) {
    for (var i = 0; i < data.length; i++) {
      if (slotFor(i, me, data.length) != slot) continue;
      final d = data[i];
      return PlayerCornerPod(
        slot: render ?? slot,
        name: d.name,
        color: d.color,
        seat: d.seat,
        score: d.score,
        tag: d.tag,
        prompt: d.prompt,
        detail: d.detail,
        active: d.active,
        dim: d.dim,
        compact: compact,
      );
    }
    return null;
  }

  static List<HudPodData> fromPlayers(
    List<GpPlayer> players, {
    String Function(int i)? name,
    String? Function(int i)? score,
    String? Function(int i)? tag,
    String? Function(int i)? prompt,
    Widget? Function(int i)? detail,
    int? turn,
    Set<int> dimmed = const {},
  }) =>
      [
        for (var i = 0; i < players.length; i++)
          HudPodData(
            name: name?.call(i) ?? players[i].name,
            color: players[i].color,
            seat: PlayerPalette.indexOf(players[i].color) ?? i,
            score: score?.call(i),
            tag: tag?.call(i),
            prompt: prompt?.call(i),
            detail: detail?.call(i),
            active: turn == i,
            dim: dimmed.contains(i) || (turn != null && turn != i),
          ),
      ];
}

/// Wraps a game's play area. The game's header ([GameHud] / [ScoreHud]) draws the
/// top-corner pods in its own row and hands the rest to this host, which draws
/// the bottom corners in a strip under the game and the left/right midpoints
/// (5-6 players) in slim rails beside it, so pods never cover the board.
class CornerHudHost extends StatefulWidget {
  /// The seat of the person holding this phone (bottom-left).
  final int me;
  final Widget child;
  const CornerHudHost({super.key, this.me = 0, required this.child});

  @override
  State<CornerHudHost> createState() => CornerHudHostState();
}

class CornerHudHostState extends State<CornerHudHost> {
  final ValueNotifier<List<HudPodData>> pods = ValueNotifier(const []);
  List<HudPodData>? _pending;
  bool _pendingRails = true;
  bool _queued = false;

  /// Whether 5-6 player edge pods sit in side rails (true) or in an extra
  /// row above the bottom corners (a game too wide to give up side space).
  final ValueNotifier<bool> rails = ValueNotifier(true);

  int get me => widget.me;

  /// Called by a header while it builds; the strips update after the frame.
  void publish(List<HudPodData> data, {bool edgeRails = true}) {
    final cur = pods.value;
    if (cur.length == data.length && rails.value == edgeRails) {
      var same = true;
      for (var i = 0; i < data.length && same; i++) {
        same = cur[i].sameAs(data[i]);
      }
      if (same) return;
    }
    _pending = data;
    _pendingRails = edgeRails;
    if (_queued) return;
    _queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      final p = _pending;
      _pending = null;
      if (mounted && p != null) {
        rails.value = _pendingRails;
        pods.value = p;
      }
    });
  }

  @override
  void dispose() {
    pods.dispose();
    rails.dispose();
    super.dispose();
  }

  Widget _rail(BoardSlot slot) => ValueListenableBuilder<bool>(
        valueListenable: rails,
        builder: (context, on, _) => ValueListenableBuilder<List<HudPodData>>(
          valueListenable: pods,
          builder: (context, d, _) {
            final pod = on ? CornerHud.podAt(slot, d, widget.me) : null;
            if (pod == null) return const SizedBox.shrink();
            return Padding(
              padding: EdgeInsets.only(
                  left: slot == BoardSlot.midLeft ? 2 : 0,
                  right: slot == BoardSlot.midRight ? 2 : 0),
              child: Center(child: pod),
            );
          },
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Expanded(
        child: Row(children: [
          _rail(BoardSlot.midLeft),
          Expanded(child: widget.child),
          _rail(BoardSlot.midRight),
        ]),
      ),
      ValueListenableBuilder<bool>(
        valueListenable: rails,
        builder: (context, on, _) => ValueListenableBuilder<List<HudPodData>>(
          valueListenable: pods,
          builder: (context, d, _) {
            final me = widget.me;
            final l = CornerHud.podAt(BoardSlot.bottomLeft, d, me);
            final r = CornerHud.podAt(BoardSlot.bottomRight, d, me);
            final ml = on
                ? null
                : CornerHud.podAt(BoardSlot.midLeft, d, me,
                    render: BoardSlot.bottomLeft);
            final mr = on
                ? null
                : CornerHud.podAt(BoardSlot.midRight, d, me,
                    render: BoardSlot.bottomRight);
            Widget row(Widget? a, Widget? b) => Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                          child: Align(
                              alignment: Alignment.bottomLeft,
                              child: a ?? const SizedBox.shrink())),
                      const SizedBox(width: 8),
                      Expanded(
                          child: Align(
                              alignment: Alignment.bottomRight,
                              child: b ?? const SizedBox.shrink())),
                    ]);
            if (l == null && r == null && ml == null && mr == null) {
              return const SizedBox.shrink();
            }
            return Padding(
              padding: const EdgeInsets.fromLTRB(10, 2, 10, 4),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (ml != null || mr != null) ...[
                  row(ml, mr),
                  const SizedBox(height: 4),
                ],
                row(l, r),
              ]),
            );
          },
        ),
      ),
    ]);
  }
}
