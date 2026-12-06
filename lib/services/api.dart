import 'package:dio/dio.dart';

import '../config.dart';
import '../models/models.dart';
import 'session_store.dart';

class ApiException implements Exception {
  ApiException(this.code, this.message, {this.status});
  final String code;
  final String message;
  final int? status;

  bool get isNetwork => code == 'network';
  bool get isAuth => status == 401;

  @override
  String toString() => message;
}

/// Typed REST client. Attaches the access token, refreshes it once on a 401
/// and maps server errors (`{"error": {"code", "message"}}`) to
/// [ApiException].
class ApiClient {
  ApiClient(this.store, {String? baseUrl}) {
    final options = BaseOptions(
      baseUrl: '${baseUrl ?? AppConfig.apiBase}/api/',
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 15),
      contentType: Headers.jsonContentType,
    );
    _dio = Dio(options);
    _plain = Dio(options);
    _dio.interceptors.add(
      QueuedInterceptorsWrapper(
        onRequest: (req, handler) async {
          if (req.extra['auth'] != false) {
            final token = await store.accessToken();
            if (token != null) req.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(req);
        },
        onError: (err, handler) async {
          final req = err.requestOptions;
          if (err.response?.statusCode == 401 && req.extra['auth'] != false && req.extra['retried'] != true) {
            if (await _refreshTokens()) {
              req.extra['retried'] = true;
              req.headers['Authorization'] = 'Bearer ${await store.accessToken()}';
              try {
                return handler.resolve(await _plain.fetch(req));
              } on DioException catch (e) {
                return handler.next(e);
              }
            }
          }
          handler.next(err);
        },
      ),
    );
  }

  final SessionStore store;
  late final Dio _dio;
  late final Dio _plain;

  Future<bool> _refreshTokens() async {
    final refresh = await store.refreshToken();
    if (refresh == null) return false;
    try {
      final res = await _plain.post<Map<String, dynamic>>('auth/refresh/', data: {'refresh': refresh});
      final data = res.data!;
      await store.saveTokens(access: data['access'] as String, refresh: data['refresh'] as String?);
      return true;
    } on DioException {
      return false;
    }
  }

  /// Current access token for WebSocket URLs; [refresh] forces a new one.
  Future<String?> accessToken({bool refresh = false}) async {
    if (refresh) await _refreshTokens();
    return store.accessToken();
  }

  Future<T> _call<T>(Future<Response<dynamic>> Function() run, T Function(dynamic data) parse) async {
    try {
      final res = await run();
      return parse(res.data);
    } on DioException catch (e) {
      throw _map(e);
    }
  }

  ApiException _map(DioException e) {
    final res = e.response;
    if (res == null) {
      return ApiException('network', "Can't reach the game server. Check your connection.");
    }
    final data = res.data;
    if (data is Map && data['error'] is Map) {
      final err = (data['error'] as Map).cast<String, dynamic>();
      var message = (err['message'] as String?) ?? 'Something went wrong.';
      final fields = err['fields'];
      if (fields is Map && fields.isNotEmpty) {
        final first = fields.values.first;
        if (first is List && first.isNotEmpty) message = '${first.first}';
      }
      return ApiException((err['code'] as String?) ?? 'error', message, status: res.statusCode);
    }
    return ApiException('http_${res.statusCode}', 'Server error (${res.statusCode}).', status: res.statusCode);
  }

  Map<String, dynamic> _map0(dynamic d) => (d as Map).cast<String, dynamic>();
  List<Map<String, dynamic>> _list(dynamic d) => [for (final e in d as List) (e as Map).cast<String, dynamic>()];
  Options get _noAuth => Options(extra: {'auth': false});

  // ------------------------------------------------------------------ auth

  Future<Map<String, dynamic>> createGuest() => _call(() => _dio.post('auth/guest/', options: _noAuth), _map0);

  Future<Map<String, dynamic>> guestLogin(int id, String secret) =>
      _call(() => _dio.post('auth/guest/login/', data: {'guest_id': id, 'secret': secret}, options: _noAuth), _map0);

  Future<Map<String, dynamic>> register(String username, String email, String password) =>
      _call(() => _dio.post('auth/register/', data: {'username': username, 'email': email, 'password': password}), _map0);

  Future<Map<String, dynamic>> login(String login, String password) =>
      _call(() => _dio.post('auth/login/', data: {'login': login, 'password': password}, options: _noAuth), _map0);

  Future<Profile> me() => _call(() => _dio.get('me/'), (d) => Profile.fromJson(_map0(d)));

  /// Permanently deletes the signed-in account (see /privacy).
  Future<void> deleteMe() => _call(() => _dio.delete('me/', data: {'confirm': 'DELETE'}), (_) {});

  Future<Profile> updateMe(Map<String, dynamic> fields) => _call(() => _dio.patch('me/', data: fields), (d) => Profile.fromJson(_map0(d)));

  // --------------------------------------------------------------- economy

  Future<List<TableTier>> tables() => _call(() => _dio.get('tables/'), (d) => [for (final t in _list(d)) TableTier.fromJson(t)]);

  Future<List<CueItem>> cues() => _call(() => _dio.get('cues/'), (d) => [for (final c in _list(d)) CueItem.fromJson(c)]);

  Future<int> buyCue(String slug) => _call(() => _dio.post('cues/$slug/buy/'), (d) => (_map0(d)['coins'] as num).toInt());

  Future<void> equipCue(String slug) => _call(() => _dio.post('cues/$slug/equip/'), (_) {});

  Future<DailyStatus> daily() => _call(() => _dio.get('rewards/daily/'), (d) => DailyStatus.fromJson(_map0(d)));

  Future<Map<String, dynamic>> claimDaily() => _call(() => _dio.post('rewards/daily/'), _map0);

  // --------------------------------------------------------------- matches

  Future<List<MatchSummary>> history() => _call(() => _dio.get('matches/'), (d) => [for (final m in _list(d)) MatchSummary.fromJson(m)]);

  Future<String?> activeMatch() => _call(() => _dio.get('matches/active/'), (d) => _map0(d)['match_id'] as String?);

  Future<Leaderboard> leaderboard(String by) =>
      _call(() => _dio.get('leaderboard/', queryParameters: {'by': by}), (d) => Leaderboard.fromJson(_map0(d)));

  Future<String> createRoom() => _call(() => _dio.post('rooms/'), (d) => _map0(d)['code'] as String);

  Future<String> joinRoom(String code) =>
      _call(() => _dio.post('rooms/join/', data: {'code': code}), (d) => _map0(d)['match_id'] as String);
}
