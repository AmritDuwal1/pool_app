// Helpers shared by the integration tests.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pumps frames in real time for [d] (the app runs live, not on a fake
/// clock, so animations, sockets and isolates all make progress).
Future<void> idle(WidgetTester tester, Duration d) async {
  final end = DateTime.now().add(d);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 30));
  }
}

Future<void> waitFor(WidgetTester tester, Finder f, {Duration timeout = const Duration(seconds: 30)}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 50));
    if (f.evaluate().isNotEmpty) return;
  }
  throw TestFailure('Timed out waiting for $f');
}

/// Lets transitions settle, then announces [name] and holds still long
/// enough for the watcher (which reads the log with some delay) to capture
/// the screen.
Future<void> checkpoint(WidgetTester tester, String name, {int seconds = 4}) async {
  await idle(tester, const Duration(milliseconds: 500));
  // ignore: avoid_print
  print('CHECKPOINT $name');
  await idle(tester, Duration(seconds: seconds));
}

Future<void> back(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
  await idle(tester, const Duration(milliseconds: 600));
}
