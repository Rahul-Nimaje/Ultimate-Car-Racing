import 'dart:convert';

import 'package:flutter/services.dart';

import 'controls.dart';
import 'models.dart';

class RaceOutcome {
  const RaceOutcome({required this.sessionId, required this.splitsMs});

  /// Null when the race was abandoned or the reply cannot be trusted.
  static RaceOutcome? parse(String raw, [String? expectedSession]) {
    try {
      final j = jsonDecode(raw) as Json;
      if (j['protocol'] != 1 ||
          j['status'] != 'finished' ||
          (expectedSession != null && j['sessionId'] != expectedSession)) {
        return null;
      }
      final splits = [
        for (final s in j['splitsMs'] as List) (s as num).toInt(),
      ];
      return splits.isEmpty
          ? null
          : RaceOutcome(sessionId: j['sessionId'] as String, splitsMs: splits);
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  final String sessionId;
  final List<int> splitsMs;
}

/// This build does not contain the Godot game.
class EngineUnavailable implements Exception {
  const EngineUnavailable();
}

abstract interface class RaceEngine {
  /// Throws [EngineUnavailable] when there is nothing to launch.
  Future<void> ensureAvailable();

  /// Opens the 3D scene and completes when the player leaves it.
  Future<RaceOutcome?> run(Json launch);

  /// Shows a car in 3D and completes when the player closes it.
  Future<void> show(String name, String paintHex);

  /// A finished race whose [run] call was lost because the app was restarted meanwhile.
  Future<RaceOutcome?> takeUndelivered();
}

/// Talks to the native side; see docs/bridge.md.
class GodotRaceEngine implements RaceEngine {
  static const channel = MethodChannel('ultimate_racing/engine');

  @override
  Future<void> ensureAvailable() async {
    try {
      if (await channel.invokeMethod<bool>('isAvailable') ?? false) return;
    } on MissingPluginException {
      // Platform without a native bridge yet.
    }
    throw const EngineUnavailable();
  }

  @override
  Future<RaceOutcome?> run(Json launch) async {
    final controls = await Controls.load();
    final raw = await channel.invokeMethod<String>(
        'race', jsonEncode({...launch, 'controls': controls.toJson()}));
    if (raw == null) return null;
    // The steering can be changed in the pause menu.
    final used = RegExp(r'"steering":"(\w+)"').firstMatch(raw)?.group(1);
    if (Steering.values.asNameMap()[used] case final steering?) {
      await controls.copyWith(steering: steering).save();
    }
    return RaceOutcome.parse(raw, launch['sessionId'] as String);
  }

  @override
  Future<void> show(String name, String paintHex) => channel.invokeMethod(
      'race',
      jsonEncode({
        'protocol': 1,
        'mode': 'view',
        'sessionId': '',
        'car': {'name': name, 'paintHex': paintHex},
      }));

  @override
  Future<RaceOutcome?> takeUndelivered() async {
    try {
      final raw = await channel.invokeMethod<String>('takeUndelivered');
      return raw == null ? null : RaceOutcome.parse(raw);
    } on MissingPluginException {
      return null;
    }
  }
}
