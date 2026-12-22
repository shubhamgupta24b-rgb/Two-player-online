import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth/account_api.dart';
import '../auth/authentication_manager.dart';

/// The coin rules. Change them here; the server has the same numbers in
/// server/src/accounts/coins.js and is the one that decides.
abstract final class CoinRules {
  /// Coins for each Online Win (a game won while signed in: online against people, against
  /// the computer, or a solo game that reached its goal). Ad views earn nothing.
  static const int coinsPerWin = 1;

  /// 100 coins = Rs 1.
  static const int coinsPerRupee = 100;

  /// The smallest withdrawal: 1,000 coins (Rs 10).
  static const int minWithdrawCoins = 1000;

  /// "Rs 1,250.50" style amount for [coins], with the rupee sign.
  static String rupees(int coins) {
    final whole = count(coins ~/ coinsPerRupee);
    final paise = coins % coinsPerRupee;
    return paise == 0
        ? '\u20B9$whole'
        : '\u20B9$whole.${paise.toString().padLeft(2, '0')}';
  }

  /// "1 coin", "1,250 coins".
  static String coinsLabel(int n) => '${count(n)} ${n == 1 ? 'coin' : 'coins'}';

  /// 1250 -> "1,250".
  static String count(int n) {
    final s = n.abs().toString();
    final out = StringBuffer(n < 0 ? '-' : '');
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
      out.write(s[i]);
    }
    return out.toString();
  }
}

/// The full-screen ads the ad service reports as shown. Since code41 they earn no coins.
enum AdViewKind {
  interstitial('interstitial'),
  rewarded('rewarded'),
  rewardedInterstitial('rewarded_interstitial');

  const AdViewKind(this.wire);
  final String wire;
}

/// Coins for Online Wins, for signed-in accounts only (guests earn nothing).
///
/// The server adds the Online Win and its coin together when it records the win, so the
/// phone never claims coins itself: it only reads the totals. Ad views earn nothing.
class CoinWallet extends ChangeNotifier {
  CoinWallet({AccountApi? api, Random? random})
      : _apiOverride = api,
        _random = random ?? Random.secure();

  static final instance = CoinWallet();

  final AccountApi? _apiOverride;
  final Random _random;
  AuthenticationManager? _auth;

  AccountApi get _api => _apiOverride ?? _auth?.api ?? AccountApi();

  String? _accountId;
  int _coins = 0, _onlineWins = 0, _requested = 0;
  List<WithdrawalInfo> _withdrawals = const [];
  bool _known = false;
  Future<void>? _refreshing;
  String? _withdrawRequestId;
  Timer? _followUp;

  /// How many coins the balance went up by since the last time it was read (the "+1 coin" note).
  final ValueNotifier<int> earned = ValueNotifier(0);

  /// Signed in with an account, so Online Wins earn coins.
  bool get active => _accountId != null;

  /// The server's totals have been seen at least once (or were cached on this phone).
  bool get known => _known;

  /// The coin balance on the server (includes coins earned from ads before the change).
  int get coins => _coins;

  /// Online Wins on the server: the leaderboard count.
  int get onlineWins => _onlineWins;

  /// Coins already moved into withdrawal requests.
  int get coinsRequested => _requested;
  List<WithdrawalInfo> get withdrawals => _withdrawals;

  /// What can be requested now: the server balance in whole rupees, if at least the minimum.
  int get withdrawableCoins {
    if (!active) return 0;
    final whole =
        (_coins ~/ CoinRules.coinsPerRupee) * CoinRules.coinsPerRupee;
    return whole >= CoinRules.minWithdrawCoins ? whole : 0;
  }

  bool get canWithdraw => withdrawableCoins > 0;

  /// Coins still needed before the first withdrawal is possible.
  int get coinsToMinimum => max(0, CoinRules.minWithdrawCoins - coins);

  void attach(AuthenticationManager auth) {
    if (identical(_auth, auth)) return;
    _auth?.removeListener(_onAuth);
    _auth = auth;
    auth.addListener(_onAuth);
    unawaited(_onAuth());
  }

  @override
  void dispose() {
    _auth?.removeListener(_onAuth);
    earned.dispose();
    _followUp?.cancel();
    super.dispose();
  }

  static String _key(String id) => 'coins_v1_$id';

  Future<void> _onAuth() async {
    final auth = _auth;
    final id = auth != null && auth.isAccount ? auth.userId : null;
    if (id == _accountId) return;
    _accountId = id;
    _coins = _onlineWins = _requested = 0;
    _withdrawals = const [];
    _known = false;
    _withdrawRequestId = null;
    _followUp?.cancel();
    notifyListeners();
    if (id == null) return;
    await _loadLocal(id);
    if (_accountId != id) return;
    notifyListeners();
    unawaited(refresh());
  }

  Future<void> _loadLocal(String id) async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_key(id));
      if (raw == null || _accountId != id) return;
      final j = jsonDecode(raw);
      if (j is! Map) return;
      _coins = (j['coins'] as num?)?.toInt() ?? 0;
      _onlineWins = (j['onlineWins'] as num?)?.toInt() ?? 0;
      _requested = (j['requested'] as num?)?.toInt() ?? 0;
      _known = j['known'] == true;
      _withdrawRequestId = j['wr'] is String ? j['wr'] as String : null;
    } catch (error) {
      debugPrint('[coins] could not read saved coins: $error');
    }
  }

  /// Caches this account's totals on the phone so the balance shows before the server answers.
  Future<void> _saveLocal() async {
    final id = _accountId;
    if (id == null) return;
    final data = jsonEncode({
      'coins': _coins,
      'onlineWins': _onlineWins,
      'requested': _requested,
      'known': _known,
      'wr': _withdrawRequestId,
    });
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key(id), data);
    } catch (error) {
      debugPrint('[coins] could not save coins: $error');
    }
  }

  String _newId() {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    return List.generate(
      20,
      (_) => chars[_random.nextInt(chars.length)],
    ).join();
  }

  void _apply(CoinTotals r, {bool announce = false}) {
    final before = _coins;
    _coins = r.coins;
    _onlineWins = r.onlineWins;
    _requested = r.coinsRequested;
    _withdrawals = r.withdrawals;
    _known = true;
    if (announce && _coins > before) earned.value += _coins - before;
    notifyListeners();
  }

  /// Reads the balance and Online Wins from the server. Safe to call any time; only one
  /// request runs at once. [announce] shows the "+1 coin" note if the balance went up.
  Future<void> refresh({bool announce = false}) {
    final running = _refreshing;
    if (running != null) return running;
    final f = _refresh(announce).whenComplete(() => _refreshing = null);
    return _refreshing = f;
  }

  Future<void> _refresh(bool announce) async {
    final id = _accountId;
    final token = _auth?.accountToken;
    if (id == null || token == null) return;
    try {
      final r = await _api.coins(token);
      if (_accountId != id) return;
      _apply(r, announce: announce);
      await _saveLocal();
    } on AccountException catch (e) {
      debugPrint('[coins] totals not refreshed: ${e.code}');
    } catch (e) {
      debugPrint('[coins] totals not refreshed: $e');
    }
  }

  /// A game on this phone just reported an Online Win to the server (against the computer or
  /// a solo goal). Reads the new totals, and once more a little later in case the server
  /// recorded the win just after the first read.
  void winReported() {
    if (!active) return;
    unawaited(refresh(announce: true));
    _followUp?.cancel();
    _followUp = Timer(const Duration(seconds: 4), () {
      if (active) unawaited(refresh(announce: true));
    });
  }

  /// Requests a payout of every whole rupee in the balance to [upi]. Throws
  /// [AccountException] (shown as is). A retry after a failure reuses the same request id,
  /// so a request that did reach the server is not made twice.
  Future<WithdrawalInfo> withdraw(String upi) async {
    final id = _accountId;
    final token = _auth?.accountToken;
    if (id == null || token == null) {
      throw const AccountException(
        'UNAUTHORIZED',
        'Sign in to withdraw coins.',
      );
    }
    final amount = withdrawableCoins;
    if (amount <= 0) {
      throw AccountException(
        'NOT_ENOUGH_COINS',
        'You can withdraw from ${CoinRules.count(CoinRules.minWithdrawCoins)} coins.',
      );
    }
    final requestId = _withdrawRequestId ??= _newId();
    await _saveLocal();
    final (w, left) = await _api.withdraw(
      token,
      coins: amount,
      upi: upi.trim(),
      requestId: requestId,
    );
    if (_accountId == id) {
      _withdrawRequestId = null;
      _coins = left;
      _requested += w.coins;
      _withdrawals = [w, ..._withdrawals.where((x) => x.id != w.id)];
      notifyListeners();
      await _saveLocal();
    }
    return w;
  }
}
