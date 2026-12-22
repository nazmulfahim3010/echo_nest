import 'package:echo_nest/app/theme.dart';
import 'package:echo_nest/app/widgets/echo_nest_logo.dart';
import 'package:echo_nest/features/splash/presentation/splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('EchoNestLogo renders with accessible semantics', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: EchoTheme.dark(),
        home: const Scaffold(
          body: Center(
            child: EchoNestLogo(size: 64),
          ),
        ),
      ),
    );

    expect(find.bySemanticsLabel('Echo Nest logo'), findsOneWidget);
  });

  testWidgets('SplashScreen renders branding and completes animation', (tester) async {
    var completed = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: EchoTheme.dark(),
        home: SplashScreen(onFinished: () => completed = true),
      ),
    );

    expect(find.bySemanticsLabel('Echo Nest logo'), findsOneWidget);
    expect(find.text('echo nest'), findsOneWidget);
    expect(find.text('Your music, at home.'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 2600));
    expect(completed, isTrue);
  });
}
