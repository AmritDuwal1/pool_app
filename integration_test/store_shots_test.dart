// Drives the app through the screens used for the App Store / Play Store
// screenshots and previews. Run by tool/store/capture.py, which watches for
// `CHECKPOINT <name>` lines and screenshots (or, for `burst-*`, screenshots
// repeatedly) while the app holds still. Needs a server; capture.py points
// the app at the local one.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:cuerift/game/widgets/controls.dart';
import 'package:cuerift/main.dart' as app;
import 'package:cuerift/screens/leaderboard_screen.dart';
import 'package:cuerift/screens/profile_screen.dart';
import 'package:cuerift/screens/shop_screen.dart';

import 'helpers.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('store screenshots', (tester) async {
    await app.main();
    await waitFor(tester, find.text('Play the computer'));
    await checkpoint(tester, 'lobby');

    for (final (icon, screen, name) in [
      (Icons.storefront_rounded, ShopScreen, 'cues'),
      (Icons.person_rounded, ProfileScreen, 'profile'),
      (Icons.leaderboard_rounded, LeaderboardScreen, 'leaderboard'),
    ]) {
      await tester.tap(find.byIcon(icon).first);
      await waitFor(tester, find.byType(screen));
      await checkpoint(tester, name);
      await back(tester);
    }

    await tester.tap(find.byIcon(Icons.card_giftcard_rounded));
    await waitFor(tester, find.text('Daily reward'));
    await checkpoint(tester, 'daily');
    await tester.tapAt(const Offset(20, 20));
    await idle(tester, const Duration(milliseconds: 600));

    await tester.tap(find.text('Play the computer'));
    await waitFor(tester, find.text('Hustler'));
    await checkpoint(tester, 'pick-level', seconds: 3);
    await tester.tap(find.text('Hustler'));
    await waitFor(tester, find.byType(PowerBar));
    // The app preview starts as the table appears, so it opens on the break.
    // ignore: avoid_print
    print('PREVIEW start');
    await checkpoint(tester, 'table');

    // Our shots: announce a burst, let the watcher catch up, then shoot so
    // it captures the balls in motion. The computer plays its own turns.
    var shots = 0;
    final end = DateTime.now().add(const Duration(seconds: 120));
    while (shots < 4 && DateTime.now().isBefore(end)) {
      final c = tester.widget<PowerBar>(find.byType(PowerBar)).c;
      if (c.result != null) break;
      if (c.canAim) {
        await idle(tester, const Duration(milliseconds: 500));
        // ignore: avoid_print
        print('CHECKPOINT burst-$shots');
        await idle(tester, const Duration(milliseconds: 2500));
        final drag = shots == 0 ? 260.0 : 150.0;
        await tester.timedDrag(find.byType(PowerBar), Offset(0, drag), const Duration(milliseconds: 600));
        await idle(tester, const Duration(seconds: 7));
        shots++;
      } else {
        await idle(tester, const Duration(milliseconds: 300));
      }
    }
    // ignore: avoid_print
    print('PREVIEW end');
    await idle(tester, const Duration(seconds: 2));
  });
}
