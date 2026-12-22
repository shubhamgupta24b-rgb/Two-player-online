import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/features/local_games/crazy_colours/crazy_colours_table.dart';

void main() {
  testWidgets('Crazy Colours table: computers play while a person watches', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    int? winner;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CrazyColoursTable(
            seed: 3,
            seats: const [
              CcSeat('You'),
              CcSeat('CPU 1', computer: true),
              CcSeat('CPU 2', computer: true),
              CcSeat('CPU 3', computer: true),
            ],
            onFinished: (w, _, _) => winner = w,
          ),
        ),
      ),
    );
    expect(find.text('ONE!'), findsWidgets);
    // Let the person draw or play whenever it is their turn.
    for (var i = 0; i < 400 && winner == null; i++) {
      final draw = find.text('Draw');
      final keep = find.text('Keep');
      final take = find.textContaining('Take +');
      if (keep.evaluate().isNotEmpty) {
        await tester.tap(keep);
      } else if (take.evaluate().isNotEmpty) {
        await tester.tap(take.first);
      } else if (draw.evaluate().isNotEmpty) {
        await tester.tap(draw);
      } else if (find.text('Pick a colour').evaluate().isNotEmpty ||
          find.textContaining('Colour Roulette!').evaluate().isNotEmpty) {
        await tester.tap(find.text('▲ R'));
      } else if (find.text('Swap hands with…').evaluate().isNotEmpty) {
        await tester.tap(find.textContaining('cards').first);
      } else if (find.text('Challenge').evaluate().isNotEmpty) {
        await tester.tap(find.text('Draw 4'));
      } else if (find.text('Your turn').evaluate().isNotEmpty) {
        // Holding a playable card in No Mercy: tap a lifted card twice.
        final cards = find.byType(CcCardView);
        var played = false;
        for (final e in cards.evaluate().toList().reversed) {
          final w = e.widget as CcCardView;
          if (w.card != null && !w.dim && w.width < 80) {
            final f = find.byKey(ValueKey('cc-hand-${w.card!.id}'));
            await tester.tap(f, warnIfMissed: false);
            await tester.pump();
            await tester.tap(f, warnIfMissed: false);
            played = true;
            break;
          }
        }
        if (!played) break;
      }
      await tester.pump(const Duration(milliseconds: 3000));
    }
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
    expect(winner, isNotNull, reason: 'the hand should finish');
  });
}
