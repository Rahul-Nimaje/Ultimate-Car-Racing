/// Second half of the race in server_test.dart: sends the results the game produced. Run it with
/// `flutter test`; see tools/online_test.sh.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'server_test.dart' show Phone, raceDir;

void main() {
  test('all results count and everyone sees the same standings', () async {
    final results =
        jsonDecode(await File('$raceDir/results.json').readAsString()) as List;
    final phones = <Phone>[];
    late String lobby;
    for (final (i, result) in results.indexed) {
      final launch =
          jsonDecode(await File('$raceDir/launch$i.json').readAsString())
              as Map;
      lobby = launch['online']['lobbyId'] as String;
      final phone = Phone();
      await phone.client.auth.setSession(launch['refresh'] as String);
      final outcome = await phone.backend.submitRace(
          launch['sessionId'] as String, (result['splits'] as List).cast());
      expect(outcome.accepted, isTrue, reason: outcome.reason);
      expect(outcome.coins, greaterThan(0));
      phones.add(phone);
    }
    for (final phone in phones) {
      final room = await phone.backend.watchLobby(lobby);
      expect(room.isDecided, isTrue);
      expect([
        for (final p in room.standings) p.slot
      ], [
        for (final r in [
          ...results
        ]..sort((a, b) => (a['place'] as int).compareTo(b['place'] as int)))
          r['slot']
      ], reason: 'the places in the game are the places on the server');
    }
  });
}
