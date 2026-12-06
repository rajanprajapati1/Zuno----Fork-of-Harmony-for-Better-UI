import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:zuno/main.dart';
import 'package:zuno/ui/screens/Auth/login_screen.dart';
import 'package:zuno/ui/utils/theme_controller.dart';

class _TestThemeController extends GetxController implements ThemeController {
  @override
  final themedata = Rxn<ThemeData>(ThemeData.dark());

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory testDirectory;

  setUp(() async {
    testDirectory = await Directory.systemTemp.createTemp('zuno-widget-test-');
    Hive.init(testDirectory.path);
    await Hive.openBox('AppPrefs');
    Get.put<ThemeController>(_TestThemeController());
  });

  tearDown(() async {
    Get.reset();
    await Hive.close();
    await testDirectory.delete(recursive: true);
  });

  testWidgets('Zuno starts at sign-in and validates an empty login',
      (tester) async {
    await tester.pumpWidget(const MyApp());
    // The sign-in background loops, so advance the entrance animation only.
    await tester.pump(const Duration(milliseconds: 750));

    expect(find.byType(LoginScreen), findsOneWidget);
    await tester.tap(find.text('Sign in'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(TextFormField), findsNWidgets(2));
    await tester.tap(find.text('Continue'));
    await tester.pump();

    expect(find.text('Email is required'), findsOneWidget);
    expect(find.text('Password is required'), findsOneWidget);
    expect(Hive.box('AppPrefs').get('isLoggedIn'), isNot(true));
  });
}
