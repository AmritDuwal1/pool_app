// End-to-end smoke test on a simulator/device, against a running server:
//
//   flutter test integration_test/smoke_test.dart -d <device>
//
// Signs in as a guest, visits every menu screen, then plays the opening of a
// game against the computer. It prints `CHECKPOINT <name>` before pausing on
// each screen so a script can capture screenshots.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:velvet_break/game/widgets/controls.dart';
import 'package:velvet_break/main.dart' as app;
import 'package:velvet_break/screens/leaderboard_screen.dart';
import 'package:velvet_break/screens/profile_screen.dart';
import 'package:velvet_break/screens/settings_screen.dart';
import 'package:velvet_break/screens/shop_screen.dart';

import 'helpers.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('lobby, menus and a game against the computer', (tester) async {
    await app.main();
    await waitFor(tester, find.text('Play the computer'));
    await checkpoint(tester, 'lobby');

    for (final (icon, screen, name) in [
      (Icons.storefront_rounded, ShopScreen, 'cues'),
      (Icons.person_rounded, ProfileScreen, 'profile'),
      (Icons.leaderboard_rounded, LeaderboardScreen, 'leaderboard'),
      (Icons.settings_rounded, SettingsScreen, 'settings'),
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
    await checkpoint(tester, 'pick-level');
    await tester.tap(find.text('Hustler'));
    await waitFor(tester, find.byType(PowerBar));
    await checkpoint(tester, 'table');

    // Play a few of our turns with the default aim; the computer plays its own.
    var shots = 0;
    final end = DateTime.now().add(const Duration(seconds: 90));
    while (shots < 3 && DateTime.now().isBefore(end)) {
      final c = tester.widget<PowerBar>(find.byType(PowerBar)).c;
      if (c.result != null) break;
      if (c.canAim) {
        await checkpoint(tester, 'aim-$shots');
        final drag = shots == 0 ? 240.0 : 120.0;
        await tester.timedDrag(find.byType(PowerBar), Offset(0, drag), const Duration(milliseconds: 600));
        await idle(tester, const Duration(milliseconds: 700));
        await checkpoint(tester, 'shot-$shots', seconds: 6);
        shots++;
      } else {
        await idle(tester, const Duration(milliseconds: 500));
      }
    }
    await checkpoint(tester, 'end');
  });
}
