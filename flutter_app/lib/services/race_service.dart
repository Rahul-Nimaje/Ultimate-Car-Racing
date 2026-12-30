import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'game_backend.dart';
import 'models.dart';
import 'race_engine.dart';

sealed class RaceReport {
  const RaceReport();
}

class RaceAbandoned extends RaceReport {
  const RaceAbandoned();
}

class RaceScored extends RaceReport {
  const RaceScored(this.totalMs, this.outcome);
  final int totalMs;
  final SubmitOutcome outcome;
}

/// Finished, but the result is stored on the device until the server is reachable.
class RaceQueued extends RaceReport {
  const RaceQueued(this.totalMs);
  final int totalMs;
}

/// Runs a race end to end and makes sure a finished result is not lost offline.
class RaceService {
  RaceService(this._backend, this._engine);
  final GameBackend _backend;
  final RaceEngine _engine;

  /// Shows a car in the 3D showroom.
  Future<void> show(String name, String paintHex) async {
    await _engine.ensureAvailable();
    await _engine.show(name, paintHex);
  }

  /// [racer] is the name the crowd cheers; [prize] is what the ceremonies say the race earns.
  Future<RaceReport> race(String raceId,
      {String? racer, RaceInfo? prize}) async {
    // Checked first so a build without the game does not use up a race session.
    await _engine.ensureAvailable();
    return _run({
      ...await _backend.startRace(raceId),
      if (prize != null) 'prize': {'coins': prize.coins, 'xp': prize.xp},
    }, racer);
  }

  /// Races the others in a room that has started.
  Future<RaceReport> raceFriends(Lobby lobby) async {
    await _engine.ensureAvailable();
    final report = await _run(lobby.launch!, lobby.me?.username);
    if (report is RaceAbandoned) {
      // So that nobody waits for a time. They will notice anyway if this gets lost.
      await _backend.leaveLobby(lobby.id).catchError((_) {});
    }
    return report;
  }

  Future<RaceReport> _run(Json launch, String? racer) async {
    final user = _backend.userId!;
    final outcome =
        await _engine.run({...launch, if (racer != null) 'racerName': racer});
    if (outcome == null) return const RaceAbandoned();

    // Saved before sending, so a crash or lost reply can be retried.
    // The server pays each session once, which makes repeats harmless.
    await _update(user, (q) => q..[outcome.sessionId] = outcome.splitsMs);
    final total = outcome.splitsMs.last;
    try {
      final result = await _backend.submitRace(
        outcome.sessionId,
        outcome.splitsMs,
      );
      await _update(user, (q) => q..remove(outcome.sessionId));
      return RaceScored(total, result);
    } on OfflineException {
      return RaceQueued(total);
    } on GameRuleException {
      return RaceQueued(total);
    }
  }

  /// Sends stored results. Returns how many were accepted.
  Future<int> flush() async {
    final user = _backend.userId;
    if (user == null) return 0;
    if (await _engine.takeUndelivered() case final lost?) {
      await _update(user, (q) => q..[lost.sessionId] = lost.splitsMs);
    }
    var accepted = 0;
    for (final MapEntry(:key, :value) in (await _load(user)).entries) {
      try {
        if ((await _backend.submitRace(key, value)).accepted) accepted++;
      } on OfflineException {
        break;
      } on GameRuleException catch (e) {
        // Keep it unless the server says this session can never succeed.
        if (e.code != 'SESSION_NOT_FOUND' && e.code != 'BAD_REQUEST') continue;
      }
      await _update(user, (q) => q..remove(key));
    }
    return accepted;
  }

  /// Deletes the account, and the results on this device that still waited for it.
  Future<void> deleteAccount() async {
    final user = _backend.userId!;
    await _backend.deleteAccount();
    await (await SharedPreferences.getInstance()).remove(_key(user));
  }

  // Keyed by user: another account on this device must not submit them.
  static String _key(String user) => 'pending_races_$user';

  Future<Map<String, List<int>>> _load(String user) async {
    final raw = (await SharedPreferences.getInstance()).getString(_key(user));
    if (raw == null) return {};
    return (jsonDecode(raw) as Json).map(
      (k, v) => MapEntry(k, (v as List).cast<int>()),
    );
  }

  Future<void> _update(
    String user,
    Map<String, List<int>> Function(Map<String, List<int>>) change,
  ) async {
    final queue = change(await _load(user));
    await (await SharedPreferences.getInstance()).setString(
      _key(user),
      jsonEncode(queue),
    );
  }
}
