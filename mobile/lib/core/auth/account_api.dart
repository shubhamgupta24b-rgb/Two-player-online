import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show kDebugMode;
import '../../config.dart';
import '../debug/demo_data.dart';

/// An error from the accounts server, with a message fit to show the player.
class AccountException implements Exception {
  final String code;
  final String message;
  const AccountException(this.code, this.message);
  @override
  String toString() => message;

  static String messageFor(String code, [String? server]) {
    switch (code) {
      case 'INVALID_CREDENTIALS':
        return 'Wrong username or password.';
      case 'USERNAME_TAKEN':
        return 'That username is taken. Try another.';
      case 'INVALID_USERNAME':
      case 'WEAK_PASSWORD':
        return server ?? 'Check your username and password.';
      case 'RATE_LIMITED':
        return 'Too many tries. Wait a few minutes and try again.';
      case 'UNAUTHORIZED':
        return 'Your sign-in has expired. Please sign in again.';
      case 'ACCOUNTS_DISABLED':
        return 'Accounts are not available on the server yet.';
      case 'INVALID_UPI':
      case 'INVALID_AMOUNT':
      case 'NOT_ENOUGH_COINS':
        return server ?? 'Check the amount and your UPI ID.';
      case 'OFFLINE':
        return 'Can\'t reach the server. Check your internet and try again (it may take a minute to wake up).';
      default:
        return 'Something went wrong. Please try again.';
    }
  }
}

class AuthResult {
  final String token, id, username;
  const AuthResult(this.token, this.id, this.username);
}

class LeaderboardRow {
  final int rank, wins;
  final String username;
  const LeaderboardRow(this.rank, this.username, this.wins);
}

class LeaderboardData {
  final List<LeaderboardRow> top;
  final LeaderboardRow? me; // rank 0: signed in, no wins yet

  /// True when the server counts wins against bots (older servers don't say so).
  final bool botWinsCounted;

  /// My wins split into online (against people) and against bots, when the server sends it.
  final int? myOnline, myBots;
  const LeaderboardData(
      {required this.top,
      required this.me,
      this.botWinsCounted = false,
      this.myOnline,
      this.myBots});

  factory LeaderboardData.fromJson(Map<String, dynamic> j) {
    final me = j['me'] as Map?;
    final mine = j['mine'] as Map?;
    final features = j['features'] as Map?;
    return LeaderboardData(
      botWinsCounted: features?['botWins'] == true,
      myOnline: (mine?['online'] as num?)?.toInt(),
      myBots: (mine?['bots'] as num?)?.toInt(),
      top: [
        for (final r in (j['top'] as List? ?? const []))
          if (r is Map)
            LeaderboardRow((r['rank'] as num?)?.toInt() ?? 0,
                '${r['username'] ?? ''}', (r['wins'] as num?)?.toInt() ?? 0),
      ],
      me: me == null
          ? null
          : LeaderboardRow((me['rank'] as num?)?.toInt() ?? 0,
              '${me['username'] ?? ''}', (me['wins'] as num?)?.toInt() ?? 0),
    );
  }
}

/// One payout request, as the server shows it (the UPI ID comes back masked).
class WithdrawalInfo {
  final String id, upi, status;
  final int coins;
  final num rupees;
  final DateTime? createdAt;
  const WithdrawalInfo(
      {required this.id,
      required this.coins,
      required this.rupees,
      required this.upi,
      required this.status,
      this.createdAt});

  factory WithdrawalInfo.fromJson(Map j) => WithdrawalInfo(
        id: '${j['id'] ?? ''}',
        coins: (j['coins'] as num?)?.toInt() ?? 0,
        rupees: (j['rupees'] as num?) ?? 0,
        upi: '${j['upi'] ?? ''}',
        status: '${j['status'] ?? 'pending'}',
        createdAt: j['createdAt'] is num
            ? DateTime.fromMillisecondsSinceEpoch((j['createdAt'] as num).toInt())
            : null,
      );
}

/// The signed-in account's coin totals on the server.
class CoinTotals {
  final int coins, adViews, onlineWins, coinsRequested;
  final List<WithdrawalInfo> withdrawals;
  const CoinTotals(
      {required this.coins,
      required this.adViews,
      this.onlineWins = 0,
      this.coinsRequested = 0,
      this.withdrawals = const []});

  factory CoinTotals.fromJson(Map<String, dynamic> j) => CoinTotals(
        coins: (j['coins'] as num?)?.toInt() ?? 0,
        adViews: (j['adViews'] as num?)?.toInt() ?? 0,
        onlineWins: (j['onlineWins'] as num?)?.toInt() ?? 0,
        coinsRequested: (j['coinsRequested'] as num?)?.toInt() ?? 0,
        withdrawals: [
          for (final w in (j['withdrawals'] as List? ?? const []))
            if (w is Map) WithdrawalInfo.fromJson(w),
        ],
      );
}

/// Sends one JSON request. Returns the HTTP status and decoded body.
typedef JsonRequest = Future<(int, Map<String, dynamic>)> Function(
    String method, String path,
    {Map<String, dynamic>? body, String? bearer});

/// Accounts and leaderboard API on the internet server (never the Wi-Fi host).
class AccountApi {
  AccountApi({JsonRequest? request, String? baseUrl})
      : _request = request ?? _httpRequest(baseUrl ?? AppConfig.defaultServerUrl);
  final JsonRequest _request;

  static JsonRequest _httpRequest(String base) =>
      (method, path, {body, bearer}) async {
        final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
        try {
          final req = await client.openUrl(method, Uri.parse('$base$path'));
          req.headers.set(HttpHeaders.acceptHeader, 'application/json');
          if (bearer != null) req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $bearer');
          if (body != null) {
            req.headers.contentType = ContentType.json;
            req.write(jsonEncode(body));
          }
          final res = await req.close().timeout(const Duration(seconds: 45));
          final text = await res.transform(utf8.decoder).join();
          Map<String, dynamic> json = const {};
          try {
            final d = jsonDecode(text);
            if (d is Map<String, dynamic>) json = d;
          } catch (_) {}
          return (res.statusCode, json);
        } on SocketException {
          throw const AccountException('OFFLINE', '');
        } on TimeoutException {
          throw const AccountException('OFFLINE', '');
        } on HandshakeException {
          throw const AccountException('OFFLINE', '');
        } finally {
          client.close(force: true);
        }
      };

  Future<Map<String, dynamic>> _call(String method, String path,
      {Map<String, dynamic>? body, String? bearer}) async {
    final (int status, Map<String, dynamic> json) result;
    // Debug builds only: worst-case or empty data from Settings (see demo_data.dart).
    if (kDebugMode) {
      final demo = DemoDataSwitch.reply(method, path);
      if (demo != null) return demo;
    }
    try {
      result = await _request(method, path, body: body, bearer: bearer);
    } on AccountException catch (e) {
      throw AccountException(e.code, AccountException.messageFor(e.code));
    } catch (_) {
      throw AccountException('OFFLINE', AccountException.messageFor('OFFLINE'));
    }
    final (status, json) = result;
    if (status >= 200 && status < 300 && json['ok'] == true) return json;
    final code = '${json['error'] ?? (status == 429 ? 'RATE_LIMITED' : status == 401 ? 'UNAUTHORIZED' : 'INTERNAL')}';
    throw AccountException(code, AccountException.messageFor(code, json['message'] as String?));
  }

  AuthResult _auth(Map<String, dynamic> j) {
    final u = (j['user'] as Map?) ?? const {};
    return AuthResult('${j['token']}', '${u['id']}', '${u['username']}');
  }

  Future<AuthResult> register(String username, String password) async =>
      _auth(await _call('POST', '/api/auth/register',
          body: {'username': username, 'password': password}));

  Future<AuthResult> login(String username, String password) async =>
      _auth(await _call('POST', '/api/auth/login',
          body: {'username': username, 'password': password}));

  Future<void> deleteAccount(String token, String password) =>
      _call('DELETE', '/api/account', body: {'password': password}, bearer: token);

  Future<void> logoutEverywhere(String token) =>
      _call('POST', '/api/auth/logout-all', bearer: token);

  /// Tells the server I won a game against the computer (signed in, online). The server
  /// applies its own checks and may refuse; this never throws, and an older server without
  /// the endpoint just means no win is counted. Returns true when it was counted.
  Future<bool> reportBotWin(String token,
      {required String game, required int players, required int durationMs}) async {
    try {
      final j = await _call('POST', '/api/wins/bot',
          body: {'game': game, 'players': players, 'durationMs': durationMs}, bearer: token);
      return j['counted'] == true;
    } catch (_) {
      return false;
    }
  }

  /// My coin balance, ad-view count and recent withdrawal requests.
  Future<CoinTotals> coins(String token) async =>
      CoinTotals.fromJson(await _call('GET', '/api/coins', bearer: token));

  /// Sends ad views recorded on this phone ({id, kind, at}); the server credits each id once.
  Future<CoinTotals> sendAdViews(String token, List<Map<String, dynamic>> views) async =>
      CoinTotals.fromJson(
          await _call('POST', '/api/coins/ads', body: {'views': views}, bearer: token));

  /// Asks for a payout of [coins] to [upi]. The same [requestId] is never paid twice.
  Future<(WithdrawalInfo, int)> withdraw(String token,
      {required int coins, required String upi, required String requestId}) async {
    final j = await _call('POST', '/api/coins/withdraw',
        body: {'coins': coins, 'upi': upi, 'requestId': requestId}, bearer: token);
    return (
      WithdrawalInfo.fromJson((j['withdrawal'] as Map?) ?? const {}),
      (j['coins'] as num?)?.toInt() ?? 0,
    );
  }

  Future<LeaderboardData> leaderboard({String? token, int limit = 50}) async =>
      LeaderboardData.fromJson(await _call('GET', '/api/leaderboard?limit=$limit', bearer: token));
}
