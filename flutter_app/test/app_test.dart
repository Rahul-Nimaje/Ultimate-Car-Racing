import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ultimate_racing/app.dart';
import 'package:ultimate_racing/core/ui.dart';
import 'package:ultimate_racing/services/controls.dart';
import 'package:ultimate_racing/services/credits.dart';
import 'package:ultimate_racing/services/demo.dart';
import 'package:ultimate_racing/services/race_engine.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    daytime.value = true;
    chosenMap.value = 'harbor_loop';
  });

  Future<DemoBackend> signIn(WidgetTester tester, RaceEngine engine) async {
    tester.view.physicalSize = const Size(915, 412);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // The light on the track map laps for ever otherwise.
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final backend = DemoBackend();
    await tester.pumpWidget(RacingApp(backend: backend, engine: engine));
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'), 'a@b.c');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'), 'password');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    return backend;
  }

  testWidgets('sign in, race, see the reward and history', (tester) async {
    await signIn(tester, DemoRaceEngine());
    await tester.tap(find.text('Start race'));
    await tester.pumpAndSettle();
    expect(find.text('2:29.600'), findsOneWidget);
    expect(find.textContaining('250 coins'), findsOneWidget);
    expect(
        find.textContaining('New achievement: First Finish'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('1250 coins'), findsOneWidget);
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('First Finish'), findsOneWidget);
    await tester.ensureVisible(find.text('Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Create an account'), findsOneWidget);
  });

  testWidgets('another map is raced, paid and has its own times',
      (tester) async {
    final backend = await signIn(tester, DemoRaceEngine());
    await tester.ensureVisible(find.byTooltip('Skyline Ring'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Skyline Ring'));
    await tester.pumpAndSettle();
    expect(find.text('Skyline Ring'), findsOneWidget);
    expect(find.text('3 laps, three rivals'), findsOneWidget);
    await tester.ensureVisible(find.text('Start race'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start race'));
    await tester.pumpAndSettle();
    expect(find.text('3:44.400'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(backend.coins, 1300);
    expect((await backend.history()).single.raceId, 'skyline_ring');

    await tester.tap(find.text('Times'));
    await tester.pumpAndSettle();
    expect(find.text('Skyline Ring'), findsOneWidget);
    expect(find.text('3:44.400'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Riverside'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Riverside'));
    await tester.pumpAndSettle();
    expect(find.text('Riverside'), findsOneWidget);
    expect(find.text('3:44.400'), findsNothing);
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Skyline Ring,'), findsOneWidget);
  });

  testWidgets('fit an upgrade and repaint', (tester) async {
    final backend = await signIn(tester, DemoRaceEngine());
    await tester.tap(find.text('Garage'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tune'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Harbor blue'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Fit for 400'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fit for 400'));
    await tester.pumpAndSettle();
    expect(find.text('Level 1 of 2'), findsOneWidget);
    expect(backend.coins, 600);
    expect((await backend.garage()).owned.single.paintHex, '#1C6DD0');
  });

  testWidgets('explains when the 3D game is not in the build', (tester) async {
    // A null reply is what Flutter receives when no native handler exists.
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      GodotRaceEngine.channel.name,
      (_) async => null,
    );
    await signIn(tester, GodotRaceEngine());
    await tester.tap(find.text('Start race'));
    await tester.pumpAndSettle();
    expect(find.textContaining('does not include the 3D game'), findsOneWidget);
    expect(find.text('Start race'), findsOneWidget);
  });

  testWidgets('steering choices are kept and sent to the game', (tester) async {
    final sent = <Map<String, dynamic>>[];
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(GodotRaceEngine.channel, (call) async {
      if (call.method == 'isAvailable') return true;
      if (call.method != 'race') return null;
      sent.add(jsonDecode(call.arguments as String) as Map<String, dynamic>);
      // Left the race after switching to the wheel in the pause menu.
      return '{"protocol":1,"sessionId":"s1","status":"abandoned",'
          '"splitsMs":[],"steering":"wheel"}';
    });
    await signIn(tester, GodotRaceEngine());
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Swipe'));
    await tester.ensureVisible(find.text('Automatic gas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Automatic gas'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Crowd cheers your name'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crowd cheers your name'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Skip automatically'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip automatically'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Chosen on the race screen, without losing the settings above.
    await tester.tap(find.text('Night'));
    await tester.pumpAndSettle();
    expect(daytime.value, isFalse);
    await tester.tap(find.text('Start race'));
    await tester.pumpAndSettle();
    expect(sent.single['controls'], {
      'steering': 'swipe',
      'sensitivity': 1.0,
      'autoGas': true,
      'assist': true,
      'cheerName': false,
      'scene': 'night',
      'ceremony': 'never',
    });
    expect(sent.single['racerName'], isNotEmpty);
    expect(sent.single['prize'], {'coins': 250, 'xp': 60});
    expect((await Controls.load()).ceremony, Ceremony.never);
    expect((await Controls.load()).steering, Steering.wheel);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Garage'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View in 3D'));
    await tester.pumpAndSettle();
    expect(sent.last['mode'], 'view');
    expect(sent.last['car'], {'name': 'Vento S', 'paintHex': '#D7263D'});
  });

  testWidgets('licences and privacy can be read', (tester) async {
    await signIn(tester, DemoRaceEngine());
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    for (final (button, content) in [
      ('Licences', 'Car Concept'),
      ('Privacy', 'What we store'),
    ]) {
      await tester.ensureVisible(find.text(button));
      await tester.pumpAndSettle();
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
      expect(find.text(content), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
  });

  test('every credit has an author, a licence and a source', () {
    final credits =
        parseCredits(File('assets/licences/credits.md').readAsStringSync());
    expect(credits.length, greaterThan(12));
    for (final c in credits) {
      expect(
          [c.name, c.author, c.licence, c.changes], everyElement(isNotEmpty));
      expect(c.links, isNotEmpty, reason: c.name);
    }
    expect(credits.first.licence, 'CC BY 4.0');
    expect(credits.first.links.last, contains('creativecommons.org'));
  });

  testWidgets('an account is deleted only after a second yes', (tester) async {
    SharedPreferences.setMockInitialValues({'pending_races_demo': '{}'});
    final backend = await signIn(tester, DemoRaceEngine());
    await tester.tap(find.text('Start race'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    for (final answer in ['Keep it', 'Delete everything']) {
      expect(backend.userId, isNotNull);
      await tester.ensureVisible(find.text('Delete account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(answer));
      await tester.pumpAndSettle();
    }
    expect(backend.userId, isNull);
    expect(find.text('Create an account'), findsOneWidget);
    expect(await backend.history(), isEmpty);
    expect((await SharedPreferences.getInstance()).getKeys(),
        isNot(contains('pending_races_demo')));
  });

  for (final size in const [Size(568, 320), Size(915, 412), Size(900, 700)]) {
    testWidgets('every tab fits a ${size.width} by ${size.height} screen',
        (tester) async {
      await signIn(tester, DemoRaceEngine());
      tester.view.physicalSize = size;
      // Many people set larger text on their phone.
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final tab in ['Garage', 'Times', 'Profile', 'Race']) {
        await tester.tap(find.text(tab).last);
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Tilt'), findsOneWidget);
    });
  }
}
