import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config.dart';
import '../../core/auth/authentication_manager.dart';
import '../../core/coins/coin_wallet.dart';
import '../../core/lan/lan_host.dart';
import '../../core/network/lan_discovery.dart';
import '../../core/network/socket_manager.dart';
import '../../core/room/room_manager.dart';
import '../../core/ui/components.dart';
import '../create_room/create_room_screen.dart';
import '../join_room/join_room_screen.dart';
import '../lobby/lobby_screen.dart';
import '../local_games/local_games_hub_screen.dart';
import '../quick_play/quick_play_screen.dart';
import '../records/records_screen.dart';
import '../privacy/privacy_screen.dart';
import '../account/account_screen.dart';
import '../leaderboard/leaderboard_screen.dart';
import '../coins/coin_widgets.dart';
import '../coins/coins_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final SocketManager _socket = context.read<SocketManager>();
  bool _rejoined = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _rejoinRoom());
    _socket.connected.addListener(_onConnection);
  }

  void _onConnection() {
    if (_socket.connected.value) _rejoinRoom();
  }

  Future<void> _rejoinRoom() async {
    if (_rejoined || !_socket.connected.value || !mounted) return;
    final rm = context.read<RoomManager>();
    final nav = Navigator.of(context);
    await rm.resync();
    if (rm.room != null && mounted && !_rejoined) {
      _rejoined = true;
      nav.push(MaterialPageRoute(builder: (_) => const LobbyScreen()));
    }
  }

  @override
  void dispose() {
    _socket.connected.removeListener(_onConnection);
    super.dispose();
  }

  void _open(Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  Future<void> _connect({String? done}) async {
    final token = context.read<AuthenticationManager>().token;
    final wifi = AppConfig.mode == ServerMode.wifi;
    try {
      await _socket.connect(AppConfig.serverUrl, token);
      if (mounted) showToast(context, done ?? 'Connected!', tone: Tone.success);
    } catch (_) {
      if (!mounted) return;
      showToast(
        context,
        wifi
            ? 'The host isn\'t answering. Is their app still open, on the same hotspot or Wi-Fi?'
            : 'Not connected yet. The server may be waking up (up to a minute): it keeps trying by itself.',
        tone: Tone.warn,
        duration: const Duration(seconds: 4),
      );
    }
  }

  Future<void> _useOnline() async {
    if (AppConfig.mode == ServerMode.online && _socket.connected.value) return;
    if (AppConfig.hosting) await LanHost.stop();
    await AppConfig.useOnline();
    if (!mounted) return;
    setState(() {});
    await _connect(done: 'Online: play with friends anywhere');
  }

  Future<void> _useWifi() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.tk.onLight ? Colors.white : context.tk.sheet,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => const _WifiSearchSheet(),
    );
    if (choice == null || !mounted) return;
    if (choice == _WifiSearchSheet.host) {
      try {
        await LanHost.start();
      } catch (_) {
        if (mounted) {
          showToast(
            context,
            'Could not start hosting on this phone. Close other game apps and try again.',
            tone: Tone.danger,
            duration: const Duration(seconds: 4),
          );
        }
        return;
      }
      await AppConfig.useWifi(LanHost.selfUrl, hosting: true);
      if (!mounted) return;
      setState(() {});
      await _connect(done: 'This phone is hosting: create a room!');
      if (mounted) await _showHostHelp();
      return;
    }
    if (AppConfig.hosting) await LanHost.stop();
    await AppConfig.useWifi(choice);
    if (!mounted) return;
    setState(() {});
    await _connect(done: 'Connected to the host on this Wi-Fi');
  }

  Future<void> _showHostHelp() async {
    final ips = await LanHost.addresses();
    if (!mounted) return;
    final extra = ips.isEmpty ? '' : '\n\nThis phone: ${ips.join(' · ')}';
    await showAppDialog<void>(
      context,
      emoji: null,
      title: 'Hosting on this phone',
      message:
          '1. Turn on this phone\'s hotspot (or stay on the same Wi-Fi as your friends).\n'
          '2. Friends connect to it, open RivalRoom and tap Same Wi-Fi, then Join a friend.\n'
          '3. Create a room here and share the code (or use Quick Play).\n\n'
          'No internet needed. Keep this app open while you play.$extra',
      actions: [
        Builder(
          builder: (c) =>
              GoldButton('Got it', onPressed: () => Navigator.pop(c)),
        ),
      ],
    );
  }

  Future<void> _rooms() async {
    final wifi = AppConfig.mode == ServerMode.wifi;
    await showAppSheet<void>(
      context,
      title: wifi ? 'Rooms on this Wi-Fi' : 'Play online',
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SheetOption(
            icon: GameIcons.plus,
            tint: PlayerPalette.colors[0],
            title: 'Create room',
            text: 'Host a game and share the code',
            onTap: () {
              Navigator.pop(ctx);
              _open(const CreateRoomScreen());
            },
          ),
          const SizedBox(height: 10),
          _SheetOption(
            icon: GameIcons.forward,
            tint: PlayerPalette.colors[1],
            title: 'Join room',
            text: "Enter a friend's 6-letter code",
            onTap: () {
              Navigator.pop(ctx);
              _open(const JoinRoomScreen());
            },
          ),
          const SizedBox(height: 10),
          _SheetOption(
            icon: GameIcons.bolt,
            tint: PlayerPalette.colors[2],
            title: 'Quick play',
            text: 'Jump into an open room',
            onTap: () {
              Navigator.pop(ctx);
              _open(const QuickPlayScreen());
            },
          ),
        ],
      ),
    );
  }

  Future<void> _playOnline() async {
    if (AppConfig.mode == ServerMode.wifi) await _useOnline();
    if (mounted) await _rooms();
  }

  Future<void> _sameWifi() async {
    final before = AppConfig.mode;
    await _useWifi();
    if (mounted &&
        AppConfig.mode == ServerMode.wifi &&
        (before != ServerMode.wifi || _socket.connected.value)) {
      await _rooms();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    final s = context.skin;
    final ink = t.light ? LightColors.ink : const Color(0xFFF3EFE6);
    final auth = context.watch<AuthenticationManager>();
    final account = auth.isAccount;
    final initial = auth.displayName.trim().isEmpty
        ? '?'
        : auth.displayName.trim()[0].toUpperCase();
    return Scaffold(
      backgroundColor: s.bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: ink,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Account',
          icon: CircleAvatar(
            backgroundColor: t.light ? LightColors.surfaceDeep : Skin.clay,
            foregroundColor: s.ink,
            child: Text(initial),
          ),
          onPressed: () => _open(const AccountScreen()),
        ),
        actions: [
          CoinChip(
            onTap: () => _open(
              CoinWallet.instance.active
                  ? const CoinsScreen()
                  : const AccountScreen(),
            ),
          ),
          ThemeToggleButton(color: ink),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings),
            onPressed: () => showSettingsSheet(context),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
              children: [
                Text(
                  'RivalRooms',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: Fonts.display,
                    fontSize: 36,
                    fontWeight: FontWeight.w900,
                    color: ink,
                  ),
                ),
                const SizedBox(height: 12),
                GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: 2,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 1.1,
                  children: [
                    _arcadeMode(
                      'SOLO',
                      'GAMES',
                      const Color(0xFFF34F58),
                      () => _open(const LocalGamesHubScreen(players: 1)),
                    ),
                    _arcadeMode(
                      '2',
                      'PLAYERS',
                      const Color(0xFF0EC6DE),
                      () => _open(const LocalGamesHubScreen(players: 2)),
                    ),
                    _arcadeMode(
                      '3',
                      'PLAYERS',
                      const Color(0xFF81D633),
                      () => _open(const LocalGamesHubScreen(players: 3)),
                    ),
                    _arcadeMode(
                      '4',
                      'PLAYERS',
                      const Color(0xFFFFBF00),
                      () => _open(const LocalGamesHubScreen(players: 4)),
                    ),
                    _arcadeMode(
                      '2 VS 2',
                      'TEAM PLAY',
                      const Color(0xFFAE65C5),
                      () => _open(
                        const LocalGamesHubScreen(players: 4, teamOnly: true),
                      ),
                    ),
                    _arcadeMode(
                      '5–6',
                      'PLAYERS',
                      const Color(0xFFE447A8),
                      () => _open(
                        const LocalGamesHubScreen(players: 5, playersMax: 6),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _arcadeAction(
                        'Players online',
                        _playOnline,
                        semanticsLabel: 'Play online with friends',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _arcadeAction(
                        'Same Wi-Fi',
                        _sameWifi,
                        semanticsLabel: 'Play on the same Wi-Fi',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                CoinCard(
                  onOpen: () => _open(const CoinsScreen()),
                  onSignIn: () => _open(const AccountScreen()),
                ),
                const SizedBox(height: 12),
                _arcadeAction(
                  'My records',
                  () => _open(const RecordsScreen()),
                  semanticsLabel: 'Open my records',
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _arcadeAction(
                        'Leaderboard',
                        () => _open(const LeaderboardScreen()),
                        key: const Key('home_leaderboard'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _arcadeAction(
                        account ? 'Account' : 'Sign in',
                        () => _open(const AccountScreen()),
                        key: const Key('home_account'),
                      ),
                    ),
                  ],
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(kTouchTarget, kTouchTarget),
                  ),
                  onPressed: () => _open(const PrivacyScreen()),
                  child: Text('Privacy', style: TextStyle(color: ink)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _arcadeAction(
    String label,
    VoidCallback onTap, {
    Key? key,
    String? semanticsLabel,
  }) => Semantics(
    button: true,
    label: semanticsLabel ?? label,
    child: ExcludeSemantics(
      // Same squash on press as the other buttons (no Material ripple).
      child: Squash(
        key: key,
        enabled: true,
        onTap: () {
          haptic(HapticWeight.selection);
          onTap();
        },
        builder: (down) => Container(
          constraints: const BoxConstraints(minHeight: 56),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: down ? context.skin.clayHigh : context.skin.clay,
            borderRadius: BorderRadius.circular(Radii.card),
            border: context.tk.light
                ? Border.all(color: LightColors.hairline)
                : null,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: Fonts.body,
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: context.skin.ink,
            ),
          ),
        ),
      ),
    ),
  );

  Widget _arcadeMode(
    String number,
    String label,
    Color color,
    VoidCallback onTap,
  ) => Semantics(
    button: true,
    label: '$number $label',
    child: ExcludeSemantics(
      child: Squash(
        enabled: true,
        onTap: () {
          haptic(HapticWeight.selection);
          onTap();
        },
        builder: (_) => Material(
        color: context.skin.clay,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.lg),
          side: context.tk.light
              ? const BorderSide(color: LightColors.hairline)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
            children: [
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        number,
                        style: TextStyle(
                          fontFamily: Fonts.display,
                          fontSize: 64,
                          fontWeight: FontWeight.w900,
                          // On white, bright colours are deepened just enough to read.
                          color: context.tk.light ? largeTextOn(color, Colors.white) : color,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Container(
                width: double.infinity,
                color: color,
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF1C1914),
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A section title with a short gold bar ("FEATURED GAMES"), and an optional link.
class SectionHeader extends StatelessWidget {
  final String text;
  final String? action;
  final VoidCallback? onAction;
  const SectionHeader(this.text, {super.key, this.action, this.onAction});
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 4,
        height: 16,
        decoration: BoxDecoration(
          color: Brand.gold,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Semantics(
          header: true,
          child: Text(
            text.toUpperCase(),
            style: TextStyle(
              fontFamily: Fonts.body,
              fontSize: 13,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.82,
              color: context.tk.onBg,
            ),
          ),
        ),
      ),
      if (action != null)
        TextButton(
          onPressed: onAction,
          style: TextButton.styleFrom(
            foregroundColor:
                context.tk.flat ? FlatPalette.ink : context.tk.accentInk,
            minimumSize: const Size(kTouchTarget, kTouchTarget),
          ),
          child: Text(
            action!,
            style: const TextStyle(
              fontFamily: Fonts.body,
              fontSize: 13,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
    ],
  );
}

/// An option row in a sheet: icon tile, title, a line of help.
class _SheetOption extends StatelessWidget {
  final GameIcons icon;
  final Color tint;
  final String title, text;
  final VoidCallback onTap;
  const _SheetOption({
    required this.icon,
    required this.tint,
    required this.title,
    required this.text,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    return Semantics(
      button: true,
      label: title,
      excludeSemantics: true,
      child: SkinPanel(
        radius: Radii.lg,
        depth: 0.8,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: context.skin.surface(
                  tint: tint,
                  radius: Radii.card,
                  depth: 0.5,
                ),
                child: GameIcon(
                  icon,
                  size: 22,
                  color: t.flat
                      ? onColor(tint)
                      : (t.light
                          ? fillFor(tint)
                          : Color.lerp(tint, Colors.white, 0.5)!),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontFamily: Fonts.display,
                        fontSize: 18,
                        color: t.text,
                      ),
                    ),
                    Text(
                      text,
                      style: TextStyle(
                        fontFamily: Fonts.body,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: t.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              GameIcon(GameIcons.forward, size: 16, color: t.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Same Wi-Fi / hotspot: Host on this phone (pops [host]) or Join a friend, which searches
/// this Wi-Fi/hotspot for a phone or laptop hosting games and pops its URL when found;
/// or type the host's address.
class _WifiSearchSheet extends StatefulWidget {
  static const host = 'host';
  const _WifiSearchSheet();
  @override
  State<_WifiSearchSheet> createState() => _WifiSearchSheetState();
}

class _WifiSearchSheetState extends State<_WifiSearchSheet> {
  double progress = 0;
  bool choosing = true; // host or join?
  bool searching = false;
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    setState(() {
      searching = true;
      progress = 0;
    });
    final url = await LanDiscovery.find(
      onProgress: (p) {
        if (mounted) setState(() => progress = p);
      },
    );
    if (!mounted) return;
    if (url != null) {
      Navigator.pop(context, url);
    } else {
      setState(() => searching = false);
    }
  }

  void _typed() {
    final url = AppConfig.normalise(
      _ctrl.text.contains(':') || _ctrl.text.startsWith('http')
          ? _ctrl.text
          : '${_ctrl.text}:${LanDiscovery.port}',
    );
    if (url != null) Navigator.pop(context, url);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    final muted = TextStyle(
      fontFamily: Fonts.body,
      fontSize: 14,
      fontWeight: FontWeight.w700,
      height: 1.4,
      color: t.textMuted,
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        22 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: t.text.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'SAME WI-FI · NO INTERNET',
            textAlign: TextAlign.center,
            style: t.cardStyles.label,
          ),
          const SizedBox(height: 2),
          Text(
            choosing
                ? 'Play on one hotspot'
                : (searching ? 'Looking for the host…' : 'No host found yet'),
            textAlign: TextAlign.center,
            style: t.cardStyles.h2,
          ),
          const SizedBox(height: 14),
          if (choosing) ...[
            Text(
              'One phone hosts, the others join it. No internet needed.',
              textAlign: TextAlign.center,
              style: muted,
            ),
            const SizedBox(height: 14),
            _SheetOption(
              icon: GameIcons.wifi,
              tint: PlayerPalette.colors[3],
              title: 'Host on this phone',
              text: 'Turn on your hotspot. Friends join it and play here.',
              onTap: () => Navigator.pop(context, _WifiSearchSheet.host),
            ),
            const SizedBox(height: 10),
            _SheetOption(
              icon: GameIcons.search,
              tint: PlayerPalette.colors[2],
              title: 'Join a friend',
              text:
                  "Connect to the host's hotspot (or same Wi-Fi), then search.",
              onTap: () {
                setState(() => choosing = false);
                _search();
              },
            ),
          ] else if (searching) ...[
            Text(
              'Searching this Wi-Fi or hotspot…',
              textAlign: TextAlign.center,
              style: muted,
            ),
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: progress == 0 ? null : progress,
                minHeight: 8,
                color: Brand.gold,
                backgroundColor: t.text.withValues(alpha: 0.12),
              ),
            ),
          ] else ...[
            Text(
              '1. One friend taps Same Wi-Fi, then Host on this phone, and turns on their hotspot.\n'
              '2. Connect this phone to that hotspot (Settings, Wi-Fi).\n'
              '3. Tap Search again.\n\n'
              'Have internet? Use Play online instead.',
              style: muted,
            ),
            const SizedBox(height: 14),
            GoldButton(
              'Search again',
              icon: GameIcons.search,
              onPressed: _search,
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    keyboardType: TextInputType.url,
                    style: TextStyle(
                      fontFamily: Fonts.body,
                      fontWeight: FontWeight.w800,
                      color: t.text,
                    ),
                    decoration: InputDecoration(
                      hintText: "Host's address, e.g. 192.168.43.1",
                      hintStyle: TextStyle(
                        fontFamily: Fonts.body,
                        fontWeight: FontWeight.w700,
                        color: t.textMuted,
                      ),
                      fillColor: t.onLight
                          ? FlatPalette.option
                          : (t.light
                              ? LightColors.surfaceDeep
                              : Colors.white.withValues(alpha: 0.08)),
                    ),
                    onSubmitted: (_) => _typed(),
                  ),
                ),
                const SizedBox(width: 8),
                KitButton(
                  'Use',
                  style: KitButtonStyle.outline,
                  onPressed: _typed,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
