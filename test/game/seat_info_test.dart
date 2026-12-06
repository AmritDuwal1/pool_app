import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cuerift/game/game_models.dart';
import 'package:cuerift/game/widgets/hud.dart';

void main() {
  test('server snapshots flag the bot seat', () {
    final bot = SeatInfo.fromServer({'id': 9, 'username': 'CueRift Bot', 'avatar': 'a8', 'level': 10, 'is_bot': true});
    final human = SeatInfo.fromServer({'id': 3, 'username': 'ann', 'avatar': 'a2', 'level': 4});
    expect(bot.isAi, isTrue);
    expect(bot.name, 'CueRift Bot');
    expect(human.isAi, isFalse);
  });

  testWidgets('the bot tag reads BOT', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Center(child: BotTag())));
    expect(find.text('BOT'), findsOneWidget);
  });
}
