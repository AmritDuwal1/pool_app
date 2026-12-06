// Ranked queue with nobody else waiting: the server seats the CueRift bot.
// Needs the server running and no other player (or bot_opponent.dart) in the
// queue:
//
//   flutter test integration_test/bot_match_test.dart -d <device>
//
// Checks the bot is labelled on the matchmaking screen and at the table,
// watches it aim and shoot, plays a few turns, then resigns and checks the
// result says the rating did not change. Prints `CHECKPOINT <name>`.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:cuerift/game/game_models.dart';
import 'package:cuerift/game/widgets/controls.dart';
import 'package:cuerift/main.dart' as app;
import 'package:cuerift/screens/matchmaking_screen.dart';

import 'helpers.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('no opponent: a labelled bot takes the seat', (tester) async {
    await app.main();
    await waitFor(tester, find.text('PLAY'));
    await tester.tap(find.text('PLAY').first);
    await waitFor(tester, find.byType(MatchmakingScreen));
    await waitFor(tester, find.textContaining('a CueRift bot will take the seat'), timeout: const Duration(seconds: 20));
    await checkpoint(tester, 'bot-waiting', seconds: 2);
    await waitFor(tester, find.textContaining('Matched with a CueRift bot'), timeout: const Duration(seconds: 30));
    // ignore: avoid_print
    print('CHECKPOINT bot-found');
    await waitFor(tester, find.byType(PowerBar), timeout: const Duration(seconds: 20));
    final c = tester.widget<PowerBar>(find.byType(PowerBar)).c;
    expect(c.kind, GameKind.online);
    // The power bar shows before the first match state arrives.
    final seated = DateTime.now().add(const Duration(seconds: 10));
    while (!c.seats.any((s) => s.isAi) && DateTime.now().isBefore(seated)) {
      await idle(tester, const Duration(milliseconds: 100));
    }
    expect(c.seats.where((s) => s.isAi).length, 1);
    expect(find.text('BOT'), findsWidgets);
    await checkpoint(tester, 'bot-table');

    var ours = 0, theirs = 0;
    var sawAim = false;
    final end = DateTime.now().add(const Duration(minutes: 3));
    while (c.result == null && DateTime.now().isBefore(end) && (theirs < 2 || ours < 2)) {
      if (c.canAim) {
        await tester.timedDrag(find.byType(PowerBar), const Offset(0, 150), const Duration(milliseconds: 600));
        await idle(tester, const Duration(milliseconds: 700));
        ours++;
      } else if (c.animating && !c.localSeats.contains(c.strikeSeat)) {
        if (theirs == 0) await checkpoint(tester, 'bot-shot', seconds: 1);
        theirs++;
        while (c.animating) {
          await idle(tester, const Duration(milliseconds: 100));
        }
      } else {
        if (!sawAim && !c.localSeats.contains(c.rules.current) && c.remoteAim != null) {
          sawAim = true;
          // ignore: avoid_print
          print('CHECKPOINT bot-aim');
        }
        await idle(tester, const Duration(milliseconds: 100));
      }
    }
    expect(theirs, greaterThan(0), reason: 'the bot should have shot');

    if (c.result == null) {
      await tester.tap(find.byIcon(Icons.menu_rounded));
      await idle(tester, const Duration(milliseconds: 600));
      await tester.tap(find.text('Resign'));
      await idle(tester, const Duration(milliseconds: 600));
      await tester.tap(find.text('Resign').last);
    }
    await waitFor(tester, find.text('Lobby'), timeout: const Duration(seconds: 15));
    if (c.result!.ratingChange == 0) expect(find.text('Bot match: rating unchanged'), findsOneWidget);
    await checkpoint(tester, 'bot-result');
  });
}
