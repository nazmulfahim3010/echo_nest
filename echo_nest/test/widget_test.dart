import 'package:echo_nest/app/theme.dart';
import 'package:echo_nest/app/widgets/echo_nest_logo.dart';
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
}
