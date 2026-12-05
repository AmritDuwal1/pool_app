// End-to-end ranked match against the headless bot, with the server running:
//
//   dart run tool/bot_opponent.dart --resign-after 3 &
//   flutter test integration_test/online_test.dart -d <device>
//
// Queues on the first table, plays our turns with the default aim, watches
// the bot's shots replay, and ends when the game does (the bot resigns at its
// fourth turn). Prints `CHECKPOINT <name>` like the smoke test.
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:velvet_break/game/game_models.dart';
import 'package:velvet_break/game/widgets/controls.dart';
import 'package:velvet_break/main.dart' as app;
import 'package:velvet_break/screens/matchmaking_screen.dart';

import 'helpers.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('a ranked match against the bot', (tester) async {
    await app.main();
    await waitFor(tester, find.text('PLAY')); // the table list loads after the lobby
    await tester.tap(find.text('PLAY').first);
    await waitFor(tester, find.byType(MatchmakingScreen));
    await checkpoint(tester, 'online-queue', seconds: 1);
    await waitFor(tester, find.byType(PowerBar), timeout: const Duration(seconds: 60));
    final c = tester.widget<PowerBar>(find.byType(PowerBar)).c;
    expect(c.kind, GameKind.online);
    await checkpoint(tester, 'online-table');

    var ours = 0, theirs = 0;
    final end = DateTime.now().add(const Duration(minutes: 3));
    while (c.result == null && DateTime.now().isBefore(end)) {
      if (c.canAim) {
        await checkpoint(tester, 'online-aim-$ours', seconds: 2);
        await tester.timedDrag(find.byType(PowerBar), const Offset(0, 150), const Duration(milliseconds: 600));
        await idle(tester, const Duration(milliseconds: 700));
        await checkpoint(tester, 'online-shot-$ours', seconds: 2);
        ours++;
      } else if (c.animating && !c.localSeats.contains(c.strikeSeat)) {
        // The bot's shot, replayed from the server's broadcast.
        if (theirs < 2) await checkpoint(tester, 'online-replay-$theirs', seconds: 1);
        theirs++;
        while (c.animating) {
          await idle(tester, const Duration(milliseconds: 100));
        }
      } else {
        await idle(tester, const Duration(milliseconds: 200));
      }
    }
    expect(c.result, isNotNull, reason: 'the match should finish');
    expect(ours, greaterThan(0));
    await waitFor(tester, find.text('Lobby'), timeout: const Duration(seconds: 10));
    await checkpoint(tester, 'online-result');
  });
}
