// Deletes the account from Settings and checks the app starts over as a new
// guest. Needs a server:
//
//   flutter test integration_test/delete_account_test.dart -d <device> \
//     --dart-define=API_BASE=http://127.0.0.1:8000
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:cuerift/main.dart' as app;
import 'package:cuerift/screens/settings_screen.dart';
import 'package:cuerift/state/providers.dart';

import 'helpers.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('delete account from settings', (tester) async {
    await app.main();
    await waitFor(tester, find.text('Play the computer'));
    final container = ProviderScope.containerOf(tester.element(find.text('Play the computer')));
    final before = container.read(profileProvider)!;

    await tester.tap(find.byIcon(Icons.settings_rounded).first);
    await waitFor(tester, find.byType(SettingsScreen));
    await tester.tap(find.text('Delete account'));
    await waitFor(tester, find.text('Delete your account?'));
    await checkpoint(tester, 'delete-confirm', seconds: 2);

    // Cancelling keeps the account.
    await tester.tap(find.text('Cancel'));
    await idle(tester, const Duration(milliseconds: 600));
    expect(container.read(profileProvider)!.id, before.id);

    await tester.tap(find.text('Delete account'));
    await waitFor(tester, find.text('Delete forever'));
    await tester.tap(find.text('Delete forever'));
    await waitFor(tester, find.text('Your account was deleted'));
    await checkpoint(tester, 'deleted', seconds: 2);

    final after = container.read(profileProvider)!;
    expect(after.id, isNot(before.id));
    expect(after.isGuest, isTrue);
    // ignore: avoid_print
    print('DELETED ${before.id} (${before.username}) -> new guest ${after.id} (${after.username})');
  });
}
