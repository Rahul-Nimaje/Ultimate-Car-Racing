/// Tests the app's server code against a real Supabase, normally the one `supabase start` runs here:
///
///   flutter test test_server --dart-define=SUPABASE_URL=… --dart-define=SUPABASE_PUBLISHABLE_KEY=…
///
/// With --dart-define=RACE_DIR=… it also starts a race for three and writes launch0.json to
/// launch2.json there; tools/online_test.sh plays them and lets `finish_race.dart` send the results.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:ultimate_racing/services/game_backend.dart';
import 'package:ultimate_racing/services/models.dart';
import 'package:ultimate_racing/services/supabase_backend.dart';

const url = String.fromEnvironment('SUPABASE_URL');
const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
const raceDir = String.fromEnvironment('RACE_DIR');

/// Set when the server wants email addresses confirmed; [mailbox] then shows the emails it sent.
const confirmEmail = bool.fromEnvironment('CONFIRM_EMAIL');
const mailbox = String.fromEnvironment('MAILBOX');

/// Set for servers on the internet: they refuse the made-up addresses used here.
const skipEmail = bool.fromEnvironment('SKIP_EMAIL');

final _run = Random().nextInt(1 << 30).toRadixString(36);
String name(String who) => '${who}_$_run';

class Phone {
  Phone()
      : client = SupabaseClient(url, key,
            authOptions: const AuthClientOptions(
                authFlowType: AuthFlowType.implicit, autoRefreshToken: false));
  final SupabaseClient client;
  late final backend = SupabaseBackend(client, url: url, key: key);

  static Future<Phone> guest() async {
    final phone = Phone();
    await phone.backend.signInAsGuest();
    return phone;
  }

  Future<Player> get player async => (await backend.garage()).player;
}

Matcher refuses(String code) =>
    throwsA(isA<GameRuleException>().having((e) => e.code, 'code', code));

void main() {
  test('an ordinary account still works', () async {
    final a = Phone();
    final signedIn = await a.backend
        .signUp('${name('ann')}@test.local', 'password1', name('ann'));
    expect(signedIn, !confirmEmail);
    if (confirmEmail) return;
    expect((await a.player).username, name('ann'));
    expect((await a.player).isGuest, isFalse);
    await a.backend.signOut();
    await a.backend.signIn('${name('ann')}@test.local', 'password1');
    expect((await a.backend.startRace('harbor_loop'))['laps'], 2);
    await expectLater(
        Phone().backend.signIn('${name('ann')}@test.local', 'wrong-password'),
        throwsA(isA<AuthFailure>()));
  }, skip: skipEmail ? 'needs a server that takes made-up addresses' : false);

  test('a guest gets an own id and keeps everything when registering',
      () async {
    final a = await Phone.guest(), b = await Phone.guest();
    final before = await a.player;
    expect(before.isGuest, isTrue);
    expect(before.username, matches(r'^guest_[0-9a-f]{12}$'));
    expect(before.username, isNot((await b.player).username));

    final id = a.backend.userId;
    final cars = await a.backend.garage();
    await a.backend.setPaint(cars.owned.first.id, '#1B998B');
    if (skipEmail) {
      expect((await a.backend.garage()).owned.first.paintHex, '#1B998B');
      markTestSkipped(
          'registering needs a server that takes made-up addresses');
      return;
    }
    final mail = '${name('gus')}@test.local';
    final done = await a.backend.registerGuest(mail, 'password1', name('gus'));
    expect(done, !confirmEmail);
    if (confirmEmail) {
      expect((await a.player).isGuest, isTrue);
      expect((await a.backend.startRace('harbor_loop'))['laps'], 2,
          reason: 'still plays while the email waits');
      await _confirm(mail);
    }
    final again = Phone();
    await again.backend.signIn(mail, 'password1');
    expect(again.backend.userId, id);
    final after = await again.backend.garage();
    expect(after.player.isGuest, isFalse);
    expect(after.player.username, name('gus'));
    expect(after.owned.first.paintHex, '#1B998B');
    expect(after.player.coins, before.coins);

    if (confirmEmail) return;
    // Taken names and addresses are refused and leave the guest as they were.
    await expectLater(
        b.backend
            .registerGuest('${name('x')}@test.local', 'password1', name('gus')),
        refuses('NAME_TAKEN'));
    await expectLater(b.backend.registerGuest(mail, 'password1', name('bea')),
        throwsA(isA<AuthFailure>()));
    expect((await b.player).isGuest, isTrue);
  });

  test('a deleted account is gone, and only that one', () async {
    final a = await Phone.guest(), b = await Phone.guest();
    // With a race and a room of its own, which hang on the account too.
    await a.backend.startRace('harbor_loop');
    final room = await a.backend.createLobby('harbor_loop', 2);
    await b.backend.joinLobby(room.code);
    final token = a.client.auth.currentSession!.accessToken;
    await a.backend.deleteAccount();
    expect(a.backend.userId, isNull);
    a.client.functions.setAuth(token);
    final again = a.client.functions
        .invoke('race-start', body: {'raceId': 'harbor_loop'});
    await expectLater(
        again,
        throwsA(isA<FunctionException>()
            .having((e) => e.status, 'status', HttpStatus.unauthorized)));
    expect((await b.player).isGuest, isTrue);
  });

  test('joining: duplicates, a full race, bad codes, leaving, starting',
      () async {
    final [host, bob, eve, zoe] =
        await Future.wait([for (var i = 0; i < 4; i++) Phone.guest()]);
    final room = await host.backend.createLobby('harbor_loop', 3);
    expect(room.iAmHost, isTrue);
    expect(room.expiresIn, greaterThan(const Duration(minutes: 55)));
    await bob.backend.joinLobby(room.code.toLowerCase());
    // The same player twice at the same moment takes one place.
    await Future.wait([bob, bob].map((p) => p.backend.joinLobby(room.code)));
    expect((await host.backend.watchLobby(room.id)).players, hasLength(2));
    // Two people want the last place.
    final last = await Future.wait([eve, zoe].map((p) async {
      try {
        await p.backend.joinLobby(room.code);
        return 'in';
      } on GameRuleException catch (e) {
        return e.code;
      }
    }));
    expect(last, unorderedEquals(['in', 'LOBBY_FULL']));
    final (inside, outside) = last.first == 'in' ? (eve, zoe) : (zoe, eve);

    await expectLater(
        outside.backend.watchLobby(room.id), refuses('LOBBY_NOT_FOUND'));
    await expectLater(
        outside.backend.joinLobby('ZZZZ9999'), refuses('INVITE_INVALID'));
    await expectLater(
        outside.backend.joinLobby('hello'), throwsA(isA<GameRuleException>()));
    await expectLater(bob.backend.startLobby(room.id), refuses('NOT_HOST'));

    await inside.backend.leaveLobby(room.id);
    await outside.backend.joinLobby(room.code);
    await host.backend.leaveLobby(room.id);
    final left = await bob.backend.watchLobby(room.id);
    expect(left.iAmHost, isTrue, reason: 'the next player becomes the host');
    final started = await bob.backend.startLobby(room.id);
    expect(started.launch!['online']['players'], hasLength(2));
    expect(started.launch!['online']['token'], isNotEmpty);
    final other = await outside.backend.watchLobby(room.id);
    expect(other.launch!['sessionId'], isNot(started.launch!['sessionId']));
    await expectLater(
        host.backend.joinLobby(room.code), refuses('RACE_STARTED'));
  });

  test('the invitation link opens the app on a phone', () async {
    final host = await Phone.guest();
    final room = await host.backend.createLobby('harbor_loop', 2);
    Future<HttpClientResponse> get(String agent) async {
      final r = await HttpClient()
          .getUrl(Uri.parse(host.backend.inviteLink(room.code)));
      r
        ..followRedirects = false
        ..headers.set('user-agent', agent);
      return r.close();
    }

    final phone = await get('Mozilla/5.0 (Linux; Android 14)');
    expect(phone.statusCode, 302);
    expect(phone.headers.value('location'),
        startsWith('intent://join/${room.code}#Intent;scheme=ultimateracing;'));
    final desk = await get('Mozilla/5.0 (X11; Linux)');
    expect(desk.statusCode, 200);
    expect(await desk.transform(utf8.decoder).join(), contains(room.code));
  });

  test('starts a race for three', () async {
    final phones =
        await Future.wait([for (var i = 0; i < 3; i++) Phone.guest()]);
    final room = await phones[0].backend.createLobby('harbor_loop', 3);
    for (final p in phones.skip(1)) {
      await p.backend.joinLobby(room.code);
    }
    await phones[0].backend.startLobby(room.id);
    for (final (i, p) in phones.indexed) {
      final view = await p.backend.watchLobby(room.id);
      await File('$raceDir/launch$i.json').writeAsString(jsonEncode({
        ...view.launch!,
        'racerName': view.me!.username,
        'refresh': p.client.auth.currentSession!.refreshToken,
      }));
    }
  }, skip: raceDir.isEmpty ? 'needs RACE_DIR' : false);
}

/// Opens the link in the email, as the player would.
Future<void> _confirm(String address) async {
  final http = HttpClient();
  Future<dynamic> read(String path) async => jsonDecode(
      await (await (await http.getUrl(Uri.parse('$mailbox$path'))).close())
          .transform(utf8.decoder)
          .join());
  for (var i = 0; i < 20; i++) {
    final found = await read('/api/v1/search?query=to:$address');
    if ((found['messages'] as List).isNotEmpty) {
      final text =
          (await read('/api/v1/message/${found['messages'][0]['ID']}'))['Text']
              as String;
      final link = Uri.parse(RegExp(r'https?://\S+verify\S+')
          .firstMatch(text)!
          .group(0)!
          .replaceAll(')', ''));
      final r = await http.getUrl(
          link.replace(host: Uri.parse(url).host, port: Uri.parse(url).port));
      r.followRedirects = false;
      expect((await r.close()).headers.value('location'),
          isNot(contains('error=')));
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }
  fail('no email came');
}
