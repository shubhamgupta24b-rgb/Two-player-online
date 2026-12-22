import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/core/ui/app_flavor.dart';
import 'package:multiplayer_game/features/login/login_screen.dart';
import 'package:multiplayer_game/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('App boots through splash to guest login', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const App());
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(appName), findsOneWidget);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
  });
}
