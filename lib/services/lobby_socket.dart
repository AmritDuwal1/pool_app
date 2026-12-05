import '../config.dart';
import 'api.dart';
import 'socket.dart';

/// Opens `/ws/lobby/` for matchmaking and private-room notifications.
JsonSocket lobbySocket(ApiClient api) => JsonSocket(() async {
  final token = await api.accessToken();
  return Uri.parse('${AppConfig.wsBase}/ws/lobby/?token=${Uri.encodeQueryComponent(token ?? '')}');
});
