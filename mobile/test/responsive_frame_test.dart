import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiplayer_game/core/ui/responsive_frame.dart';

void main() {
  testWidgets('wide layout keeps phone-width content', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: ResponsiveFrame(
          child: Container(key: const Key('content'), color: Colors.blue),
        ),
      ),
    );

    final rect = tester.getRect(find.byKey(const Key('content')));
    expect(rect.width, ResponsiveFrame.maxContentWidth);
    expect(rect.left, (1280 - ResponsiveFrame.maxContentWidth) / 2);
    expect(
      MediaQuery.sizeOf(tester.element(find.byKey(const Key('content')))),
      const Size(ResponsiveFrame.maxContentWidth, 800),
    );
  });

  testWidgets('phone layout fills available width', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: ResponsiveFrame(
          child: Container(key: const Key('content'), color: Colors.blue),
        ),
      ),
    );

    final rect = tester.getRect(find.byKey(const Key('content')));
    expect(rect.width, 390);
    expect(rect.left, 0);
  });
}
