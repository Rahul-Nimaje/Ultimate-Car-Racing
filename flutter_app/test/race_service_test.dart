import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ultimate_racing/services/demo.dart';
import 'package:ultimate_racing/services/models.dart';
import 'package:ultimate_racing/services/race_engine.dart';
import 'package:ultimate_racing/services/race_service.dart';

/// Drops the connection while the player is racing.
class _TunnelEngine extends DemoRaceEngine {
  _TunnelEngine(this.backend);
  final DemoBackend backend;

  @override
  Future<RaceOutcome?> run(Json launch) {
    backend.offline = true;
    return super.run(launch);
  }
}

class _MissingEngine extends DemoRaceEngine {
  @override
  Future<void> ensureAvailable() async => throw const EngineUnavailable();
}

/// The app was killed during the race and Android delivered the result later.
class _RestartedEngine extends DemoRaceEngine {
  RaceOutcome? lost = const RaceOutcome(sessionId: 's9', splitsMs: [1, 2]);

  @override
  Future<RaceOutcome?> takeUndelivered() async {
    final result = lost;
    lost = null;
    return result;
  }
}

void main() {
  late DemoBackend backend;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    backend = DemoBackend();
    await backend.signIn('a@b.c', 'password');
  });

  test('an online race is scored once and leaves nothing queued', () async {
    final races = RaceService(backend, DemoRaceEngine());
    final report = await races.race('harbor_loop');
    expect((report as RaceScored).outcome.coins, 250);
    expect(await races.flush(), 0);
    expect(backend.coins, 1250);
  });

  test('a result finished offline survives a restart and pays once', () async {
    final report =
        await RaceService(backend, _TunnelEngine(backend)).race('harbor_loop');
    expect(report, isA<RaceQueued>());

    final restarted = RaceService(backend, DemoRaceEngine());
    expect(await restarted.flush(), 0);
    backend.offline = false;
    expect(await restarted.flush(), 1);
    expect(await restarted.flush(), 0);
    expect(backend.coins, 1250);
  });

  test('a result delivered after an app restart is still submitted', () async {
    final races = RaceService(backend, _RestartedEngine());
    expect(await races.flush(), 1);
    expect(await races.flush(), 0);
    expect(backend.coins, 1250);
  });

  test('a build without the game does not open a session', () async {
    await expectLater(
      RaceService(backend, _MissingEngine()).race('harbor_loop'),
      throwsA(isA<EngineUnavailable>()),
    );
    expect((await backend.startRace('harbor_loop'))['sessionId'], 's1');
  });

  test('engine replies are only trusted when well formed and matching', () {
    String reply(String session, String status, String splits) =>
        '{"protocol":1,"sessionId":"$session","status":"$status","splitsMs":$splits}';
    expect(RaceOutcome.parse(reply('s', 'finished', '[1,2]'), 's')?.splitsMs,
        [1, 2]);
    expect(RaceOutcome.parse(reply('x', 'finished', '[1,2]'), 's'), isNull);
    expect(RaceOutcome.parse(reply('s', 'abandoned', '[]'), 's'), isNull);
    expect(RaceOutcome.parse(reply('s', 'finished', '[]'), 's'), isNull);
    expect(RaceOutcome.parse(reply('s', 'finished', '"no"'), 's'), isNull);
    expect(RaceOutcome.parse('not json', 's'), isNull);
  });
}
