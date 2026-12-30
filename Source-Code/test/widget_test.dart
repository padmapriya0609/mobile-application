import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_lights/main.dart';

void main() {
  testWidgets('home screen shows welcome actions', (tester) async {
    await tester.pumpWidget(const LittleLightsApp());

    expect(find.text('Little Lights'), findsOneWidget);
    expect(find.text('Welcome!'), findsOneWidget);
    expect(find.text('Login'), findsOneWidget);
    expect(find.text('Register'), findsOneWidget);
  });

  testWidgets('login button opens login screen', (tester) async {
    await tester.pumpWidget(const LittleLightsApp());

    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();

    expect(find.text('Welcome back'), findsOneWidget);
  });

  testWidgets('register button opens parent registration', (tester) async {
    await tester.pumpWidget(const LittleLightsApp());

    await tester.tap(find.text('Register'));
    await tester.pumpAndSettle();

    expect(find.text('Parent Registration'), findsOneWidget);
  });
}
