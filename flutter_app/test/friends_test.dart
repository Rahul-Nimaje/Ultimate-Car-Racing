import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ultimate_racing/app.dart';
import 'package:ultimate_racing/core/ui.dart';
import 'package:ultimate_racing/services/demo.dart';
import 'package:ultimate_racing/services/game_backend.dart';
import 'package:ultimate_racing/services/invites.dart';
import 'package:ultimate_racing/services/models.dart';
import 'package:ultimate_racing/services/race_engine.dart';
import 'package:ultimate_racing/services/race_service.dart';

/// A server that friends can reach, unlike the plain demo.
class _LinkedBackend extends DemoBackend {
  @override
  String? inviteLink(String code) => 'https://example.test/race-invite/$code';
}

class _QuitEngine extends DemoRaceEngine {
  @override
  Future<RaceOutcome?> run(Json launch) async => null;
}

void main() {
  late Map<String, DemoRoom> rooms;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    daytime.value = true;
    Invites.pending.value = null;
    rooms = {};
  });

  Future<DemoBackend> friend(String name) async {
    final backend = _LinkedBackend()..rooms = rooms;
    await backend.signUp('$name@b.c', 'password', name);
    return backend;
  }

  Future<DemoBackend> open(WidgetTester tester,
      {RaceEngine? engine,
      Size size = const Size(915, 412),
      double text = 1}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher
      ..accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true)
      ..textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final backend = _LinkedBackend()..rooms = rooms;
    await tester.pumpWidget(
        RacingApp(backend: backend, engine: engine ?? DemoRaceEngine()));
    await tester.pumpAndSettle();
    return backend;
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pumpAndSettle();
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  /// Lets the waiting room ask the server again.
  Future<void> wait(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  }

  Future<void> close(WidgetTester tester) =>
      tester.pumpWidget(const SizedBox());

  test('finds the code in whatever was pasted', () {
    for (final text in [
      'ABCD2345',
      ' abcd-2345 ',
      'ultimateracing://join/ABCD2345',
      'https://x.supabase.co/functions/v1/race-invite/ABCD2345',
      'Race me in Ultimate Street Racing! https://x.co/race-invite/ABCD2345 now',
    ]) {
      expect(Invites.codeIn(text), 'ABCD2345', reason: text);
    }
    for (final text in ['', 'ABCD', 'ABCD23456', 'ABCD234O', 'https://x.co/']) {
      expect(Invites.codeIn(text), isNull, reason: text);
    }
  });

  test('a race among friends pays once and an abandoned one is given up',
      () async {
    final a = await friend('ann'), b = await friend('bob');
    final room = await a.createLobby('harbor_loop', 2);
    await b.joinLobby(room.code);
    final started = await a.startLobby(room.id);
    final report = await RaceService(a, DemoRaceEngine()).raceFriends(started);
    expect((report as RaceScored).outcome.coins, 250);
    await RaceService(b, _QuitEngine())
        .raceFriends(await b.watchLobby(room.id));
    final end = await a.watchLobby(room.id);
    expect(end.isDecided, isTrue);
    expect([for (final p in end.standings) (p.username, p.gaveUp)],
        [('ann', false), ('bob', true)]);
  });

  testWidgets('a guest plays, sees the guest id and keeps the progress',
      (tester) async {
    await open(tester);
    await tap(tester, 'Play as guest');
    await tap(tester, 'Start race');
    await tap(tester, 'Continue');
    await tap(tester, 'Profile');
    expect(find.textContaining('guest_'), findsOneWidget);

    await tap(tester, 'Sign out');
    expect(find.text('Lose your progress?'), findsOneWidget);
    await tap(tester, 'Stay');

    await tap(tester, 'Keep my progress');
    expect(find.text('Play as guest'), findsNothing);
    Future<void> fill(String label, String value) =>
        tester.enterText(find.widgetWithText(TextFormField, label), value);
    await fill('Racer name', 'night_fox');
    await fill('Email', 'a@b.c');
    await fill('Password', 'password');
    await tap(tester, 'Create account');
    expect(find.text('night_fox'), findsOneWidget);
    expect(find.text('Keep my progress'), findsNothing);
    await tap(tester, 'Race');
    expect(find.text('1250 coins'), findsOneWidget);
  });

  testWidgets('host invites, friend joins, both race, standings follow',
      (tester) async {
    await open(tester);
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    await tap(tester, 'Play as guest');
    await tap(tester, 'Race friends');
    await tap(tester, '2');
    await tap(tester, 'Create race');
    expect(find.text('1 of 2 players'), findsOneWidget);
    expect(find.text('Waiting for friends'), findsOneWidget);
    await tester.tap(find.byTooltip('Copy link'));
    await tester.pumpAndSettle();
    final code = Invites.codeIn(copied.single)!;

    final bob = await friend('bob'), eve = await friend('eve');
    await bob.joinLobby(code);
    await bob.joinLobby(code);
    await expectLater(
        eve.joinLobby(code),
        throwsA(isA<GameRuleException>()
            .having((e) => e.code, 'code', 'LOBBY_FULL')));
    await wait(tester);
    expect(find.text('2 of 2 players'), findsOneWidget);
    expect(find.text('bob'), findsOneWidget);

    await tap(tester, 'Start race');
    expect(find.text('Race results'), findsOneWidget);
    expect(find.text('2:29.600'), findsOneWidget);
    expect(find.text('Waiting for the others to finish.'), findsOneWidget);
    final room = await bob.watchLobby(code);
    await RaceService(bob, DemoRaceEngine()).raceFriends(room);
    await wait(tester);
    expect(find.text('2:29.600'), findsNWidgets(2));
    expect(find.text('Waiting for the others to finish.'), findsNothing);
    await tap(tester, 'Continue');
    expect(find.text('1250 coins'), findsOneWidget);
    await close(tester);
  });

  testWidgets('an invitation waits for the sign-in and then opens the room',
      (tester) async {
    final host = await friend('host');
    final room = await host.createLobby('harbor_loop', 4);
    Invites.pending.value = room.code;
    final me = await open(tester);
    expect(find.textContaining('You are invited'), findsOneWidget);
    await tap(tester, 'Play as guest');
    expect(find.text('2 of 4 players'), findsOneWidget);
    expect(find.text('Waiting for the host to start.'), findsOneWidget);

    // The host starts: the race opens by itself.
    await host.startLobby(room.id);
    await wait(tester);
    expect(find.text('Race results'), findsOneWidget);
    expect((await host.watchLobby(room.id)).standings.first.totalMs, 149600);
    expect(me.coins, 1250);
    await tap(tester, 'Continue');
    expect(find.text('1250 coins'), findsOneWidget);
    await close(tester);
  });

  testWidgets('racing friends is in sight on a phone', (tester) async {
    await open(tester, size: const Size(868, 411));
    await tap(tester, 'Play as guest');
    expect(
        tester
            .getRect(find.widgetWithText(OutlinedButton, 'Race friends'))
            .bottom,
        lessThan(411 - 8));
  });

  testWidgets('leaving the waiting room frees the place', (tester) async {
    final host = await friend('host');
    final room = await host.createLobby('harbor_loop', 2);
    await open(tester);
    await tap(tester, 'Play as guest');
    Invites.pending.value = room.code;
    await tester.pumpAndSettle();
    expect((await host.watchLobby(room.id)).players, hasLength(2));
    await tester.tap(find.byType(BackButton).evaluate().isEmpty
        ? find.byIcon(Icons.arrow_back_rounded)
        : find.byType(BackButton));
    await tester.pumpAndSettle();
    expect((await host.watchLobby(room.id)).players, hasLength(1));
    await close(tester);
  });

  testWidgets('bad invitations are explained', (tester) async {
    final host = await friend('host');
    final full = await host.createLobby('harbor_loop', 2);
    await (await friend('bob')).joinLobby(full.code);
    final old = await host.createLobby('harbor_loop', 2);
    rooms[old.code]!.expired = true;
    final started = await host.createLobby('harbor_loop', 3);
    await (await friend('eve')).joinLobby(started.code);
    await host.startLobby(started.id);
    final backend = await open(tester);
    await tap(tester, 'Play as guest');
    for (final (code, text) in [
      ('ZZZZ9999', 'does not exist'),
      (full.code, 'is full'),
      (old.code, 'has expired'),
      (started.code, 'already started'),
    ]) {
      Invites.pending.value = code;
      await tester.pumpAndSettle();
      expect(find.textContaining(text), findsOneWidget);
      await tap(tester, 'Back');
    }

    // Typing nonsense never reaches the server; losing the connection offers another try.
    await tap(tester, 'Race friends');
    await tap(tester, 'Join race');
    expect(find.text('This is not a race link or code'), findsOneWidget);
    backend.offline = true;
    await tap(tester, 'Create race');
    expect(find.textContaining('No connection'), findsOneWidget);
    backend.offline = false;
    await tap(tester, 'Try again');
    expect(find.text('1 of 4 players'), findsOneWidget);
    await close(tester);
  });

  for (final (size, text) in [
    (const Size(568, 320), 1.0),
    (const Size(568, 320), 1.3),
    (const Size(915, 412), 1.3),
  ]) {
    testWidgets('friends screens fit $size at text size $text', (tester) async {
      await open(tester, size: size, text: text);
      await tap(tester, 'Play as guest');
      await tap(tester, 'Profile');
      await tap(tester, 'Keep my progress');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, 'Race');
      await tap(tester, 'Race friends');
      await tap(tester, 'Create race');
      final code = rooms.keys.single;
      for (final name in ['a_rather_long_name_1', 'bob', 'eve']) {
        await (await friend(name)).joinLobby(code);
      }
      await wait(tester);
      expect(find.text('4 of 4 players'), findsOneWidget);
      await tap(tester, 'Start race');
      expect(find.text('Standings'), findsOneWidget);
      await close(tester);
    });
  }
}
