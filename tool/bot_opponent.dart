// A headless opponent for trying online play without a second device.
//
//   dart run tool/bot_opponent.dart [options]
//
//   --server URL        game server (default http://localhost:8000)
//   --tier SLUG         ranked table to queue on (default corner-hall)
//   --room CODE         join a private table instead of queueing
//   --level NAME        rookie | hustler | shark (default rookie)
//   --resign-after N    resign at the turn after its Nth shot
//   --fast              don't wait for shot animations (bot vs bot)
//
// It signs up as a new guest, finds a match, then plays its turns with the
// built-in computer opponent, pausing after each shot for as long as the
// balls take to stop, as a person watching the table would.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:velvet_break/engine/engine.dart';

Future<void> main(List<String> args) async {
  final opts = <String, String>{};
  for (var i = 0; i < args.length; i++) {
    if (!args[i].startsWith('--')) continue;
    final key = args[i].substring(2);
    final hasValue = i + 1 < args.length && !args[i + 1].startsWith('--');
    opts[key] = hasValue ? args[++i] : 'true';
  }
  final server = opts['server'] ?? 'http://localhost:8000';
  final levelName = (opts['level'] ?? 'rookie').toLowerCase();
  final level = AiLevel.all.firstWhere((l) => l.name.toLowerCase() == levelName, orElse: () => AiLevel.rookie);
  final resignAfter = int.tryParse(opts['resign-after'] ?? '');
  final fast = opts['fast'] == 'true';

  final http = HttpClient();
  try {
    final guest = await _post(http, '$server/api/auth/guest/', const {});
    final token = (guest['tokens'] as Map)['access'] as String;
    _log('signed in as ${(guest['user'] as Map)['username']}');

    final wsBase = server.replaceFirst(RegExp('^http'), 'ws');
    final room = opts['room'];
    final matchId = room != null
        ? (await _post(http, '$server/api/rooms/join/', {'code': room}, token: token))['match_id'] as String
        : await _findMatch(wsBase, token, opts['tier'] ?? 'corner-hall');
    _log('match $matchId');
    await _play(wsBase, token, matchId, level, resignAfter: resignAfter, fast: fast);
  } finally {
    http.close(force: true);
  }
}

void _log(String message) {
  final t = DateTime.now().toIso8601String().substring(11, 19);
  stdout.writeln('[bot $t] $message');
}

Future<Map<String, dynamic>> _post(HttpClient http, String url, Map<String, dynamic> body, {String? token}) async {
  final req = await http.postUrl(Uri.parse(url));
  req.headers.contentType = ContentType.json;
  if (token != null) req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
  req.write(jsonEncode(body));
  final res = await req.close();
  final text = await res.transform(utf8.decoder).join();
  if (res.statusCode >= 300) throw HttpException('POST $url: ${res.statusCode} $text');
  return (jsonDecode(text) as Map).cast<String, dynamic>();
}

/// Queues on [tier] over the lobby socket until the server pairs us.
Future<String> _findMatch(String wsBase, String token, String tier) async {
  final ws = await WebSocket.connect('$wsBase/ws/lobby/?token=$token');
  final found = Completer<String>();
  ws.listen(
    (raw) {
      final m = (jsonDecode(raw as String) as Map).cast<String, dynamic>();
      switch (m['type']) {
        case 'hello':
          ws.add(jsonEncode({'type': 'queue.join', 'tier': tier}));
        case 'queue.joined':
          _log('waiting for an opponent at $tier');
        case 'match.found':
          if (!found.isCompleted) found.complete(m['match_id'] as String);
        case 'error':
          if (!found.isCompleted) found.completeError(StateError('${m['code']}: ${m['message']}'));
      }
    },
    onDone: () {
      if (!found.isCompleted) found.completeError(StateError('lobby socket closed (${ws.closeCode})'));
    },
  );
  try {
    return await found.future;
  } finally {
    await ws.close();
  }
}

Future<void> _play(String wsBase, String token, String matchId, AiLevel level, {int? resignAfter, required bool fast}) async {
  final ws = await WebSocket.connect('$wsBase/ws/match/$matchId/?token=$token');
  final over = Completer<void>();
  var shots = 0;
  var lastSeq = -1;
  Timer? pending;

  // Plays (or resigns) once it's our turn, after [wait].
  void consider(Map<String, dynamic> st, Duration wait) {
    pending?.cancel();
    if (st['status'] != 'active') {
      final result = st['result'] as Map?;
      final you = st['you'];
      _log(
        result == null ? 'match ${st['status']}' : 'game over: ${result['winner'] == you ? 'bot won' : 'bot lost'} (${result['reason']})',
      );
      if (!over.isCompleted) over.complete();
      return;
    }
    final you = (st['you'] as num).toInt();
    final rules = RulesState.fromJson((st['rules'] as Map).cast<String, dynamic>());
    final seq = (st['seq'] as num).toInt();
    if (rules.current != you || seq == lastSeq) return;
    pending = Timer(fast ? const Duration(milliseconds: 200) : wait, () {
      lastSeq = seq;
      if (resignAfter != null && shots >= resignAfter) {
        _log('resigning');
        ws.add(jsonEncode({'type': 'resign'}));
        return;
      }
      final shot = planShot(
        AiRequest(balls: BallSet.fromJson(st['balls'] as List), rules: rules, seat: you, level: level, seed: seq * 7919 + you),
      );
      shots++;
      _log('shot $shots at seq $seq');
      ws.add(jsonEncode({'type': 'shot', 'seq': seq, 'shot': shot.toJson()}));
    });
  }

  ws.listen(
    (raw) {
      final m = (jsonDecode(raw as String) as Map).cast<String, dynamic>();
      final st = (m['state'] as Map?)?.cast<String, dynamic>();
      switch (m['type']) {
        case 'state':
          // First look at the table (or a resync): give the other side a moment.
          consider(st!, const Duration(milliseconds: 2500));
        case 'shot':
          final duration = (m['duration'] as num?)?.toDouble() ?? 0;
          consider(st!, Duration(milliseconds: (duration * 1000).round() + 1500));
        case 'timeout':
        case 'game_over':
          consider(st!, const Duration(milliseconds: 1200));
        case 'presence':
          _log('opponent ${m['connected'] == true ? 'connected' : 'disconnected'}');
        case 'error':
          _log('server says ${m['code']}: ${m['message']}');
      }
    },
    onDone: () {
      pending?.cancel();
      if (!over.isCompleted) over.complete();
    },
  );
  await over.future;
  await ws.close();
}
