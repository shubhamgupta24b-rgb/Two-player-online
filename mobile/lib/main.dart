import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'core/ads/ad_mob_service.dart';
import 'config.dart';
import 'core/audio/game_audio.dart';
import 'core/settings/app_settings.dart';
import 'core/auth/authentication_manager.dart';
import 'core/coins/coin_wallet.dart';
import 'core/lan/lan_host.dart';
import 'core/network/socket_manager.dart';
import 'core/room/room_manager.dart';
import 'core/session/game_session_manager.dart';
import 'core/ui/app_flavor.dart';
import 'core/ui/app_ui.dart';
import 'core/ui/responsive_frame.dart';
import 'features/coins/coin_widgets.dart';
import 'features/splash/splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Edge to edge (required from Android 15): the app draws behind transparent system
  // bars and every screen pads itself with SafeArea. Only the icon brightness is set:
  // bar colours are deprecated on Android 15 and ignored there.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  // Render the first frame before touching preferences, LAN sockets, or ad consent.
  // These services are useful but must never be prerequisites for opening the app.
  runApp(const App());
  unawaited(_initializeBackgroundServices());
  unawaited(AdMobService.instance.initialize());
  unawaited(_initializeFirebase());
}

/// Starts Firebase (project rivalrooms-1a269, Android app com.shubhamgupta.partygames)
/// in the background after the first frame. Firebase is optional: if it fails, the app
/// keeps running and ads still initialize, because ad startup does not depend on it.
Future<void> _initializeFirebase() async {
  try {
    await Firebase.initializeApp().timeout(const Duration(seconds: 10));
    debugPrint('[startup] Firebase initialized');
  } catch (error) {
    debugPrint('[startup] Firebase unavailable; continuing without it: $error');
  }
}

Future<void> _initializeBackgroundServices() async {
  await Future.wait([
    _startupStep('configuration', AppConfig.load),
    _startupStep('audio preferences', GameAudio.init),
    _startupStep('app preferences', AppSettings.init),
  ]);

  // This phone was hosting games for the others (hotspot, no internet): start its server again.
  if (AppConfig.hosting) {
    try {
      await LanHost.start().timeout(const Duration(seconds: 3));
    } catch (error, stack) {
      debugPrint(
        '[startup] LAN host unavailable; continuing without hosting: $error',
      );
      debugPrintStack(stackTrace: stack);
      AppConfig.mode = ServerMode.online;
      AppConfig.serverUrl = AppConfig.defaultServerUrl;
      AppConfig.hosting = false;
      unawaited(
        AppConfig.useOnline().timeout(const Duration(seconds: 3)).catchError((
          Object error,
          StackTrace stack,
        ) {
          debugPrint('[startup] Could not persist online fallback: $error');
        }),
      );
    }
  }
}

Future<void> _startupStep(
  String name,
  Future<void> Function() initialize,
) async {
  try {
    await initialize().timeout(const Duration(seconds: 3));
  } catch (error, stack) {
    debugPrint('[startup] $name unavailable; using defaults: $error');
    debugPrintStack(stackTrace: stack);
  }
}

class App extends StatefulWidget {
  const App({super.key});
  @override
  State<App> createState() => _AppState();
}

/// Status and navigation bar icons that read on the app's background.
SystemUiOverlayStyle appOverlayStyle(Brightness brightness) =>
    brightness == Brightness.light
        ? const SystemUiOverlayStyle(
            statusBarIconBrightness: Brightness.dark,
            statusBarBrightness: Brightness.light,
            systemNavigationBarIconBrightness: Brightness.dark,
          )
        : const SystemUiOverlayStyle(
            statusBarIconBrightness: Brightness.light,
            statusBarBrightness: Brightness.dark,
            systemNavigationBarIconBrightness: Brightness.light,
          );

final _darkTheme = buildAppTheme();
final _lightTheme = buildAppTheme(light: true);

class _AppState extends State<App> with WidgetsBindingObserver {
  final auth = AuthenticationManager();
  final socket = SocketManager();
  late final RoomManager rooms =
      RoomManager(socket, onMatchFinished: () => CoinWallet.instance.winReported());
  late final GameSessionManager session = GameSessionManager(socket);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Coins for Online Wins (signed-in accounts only; the server credits them).
    CoinWallet.instance.attach(auth);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    AdMobService.instance.handleLifecycleState(state);
    // Back in the app: read the latest coins and Online Wins.
    if (state == AppLifecycleState.resumed) {
      unawaited(CoinWallet.instance.refresh());
    }
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: auth),
        Provider.value(value: socket),
        ChangeNotifierProvider.value(value: rooms),
        ChangeNotifierProvider.value(value: session),
      ],
      // The player's theme (Settings): dark (default), light, or follow the system.
      // Games keep the dark look either way (GameThemeScope).
      child: ValueListenableBuilder<ThemeMode>(
        valueListenable: AppSettings.themeMode,
        builder: (context, mode, _) => MaterialApp(
          title: appName,
          debugShowCheckedModeBanner: false,
          theme: flatStyle ? _darkTheme : _lightTheme,
          darkTheme: _darkTheme,
          themeMode: flatStyle ? ThemeMode.dark : mode,
          builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
            value: appOverlayStyle(Theme.of(context).brightness),
            child: ResponsiveFrame(
              child: CoinToastLayer(
                adShowing: () => AdMobService.instance.fullScreenShowing,
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
          home: const SplashScreen(),
        ),
      ),
    );
  }
}
