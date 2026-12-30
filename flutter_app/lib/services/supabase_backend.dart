import 'dart:async';
import 'dart:io' show IOException;

import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'game_backend.dart';
import 'models.dart';
import 'tracks.dart';

class SupabaseBackend implements GameBackend {
  SupabaseBackend(this._db,
      {required this.url, required this.key, this.inviteUrl = ''});
  final SupabaseClient _db;

  /// The project's address and its publishable key, which the game needs to reach the race channel.
  final String url, key;

  /// Start of the invitation links, when they do not go through the project's own address.
  final String inviteUrl;

  @override
  String? get userId => _db.auth.currentUser?.id;

  @override
  Stream<String?> get userChanges =>
      _db.auth.onAuthStateChange.map((s) => s.session?.user.id).distinct();

  @override
  Future<void> signIn(String email, String password) => _guard(
        () => _db.auth.signInWithPassword(email: email, password: password),
      );

  @override
  Future<bool> signUp(String email, String password, String username) =>
      _guard(() async {
        final r = await _db.auth.signUp(
          email: email,
          password: password,
          data: {'username': username},
        );
        return r.session != null;
      });

  @override
  Future<void> signInAsGuest() => _guard(() => _db.auth.signInAnonymously());

  @override
  Future<bool> registerGuest(String email, String password, String username) =>
      _guard(() async {
        // The name first: it can be taken, and then nothing else has changed yet.
        await _db
            .from('profiles')
            .update({'username': username}).eq('id', userId!);
        final r = await _db.auth.updateUser(
          UserAttributes(
              email: email, password: password, data: {'username': username}),
          emailRedirectTo: 'ultimateracing://auth',
        );
        if (r.user?.isAnonymous ?? true) return false;
        // The token still says guest.
        await _db.auth.refreshSession();
        return true;
      });

  @override
  Future<void> signOut() => _guard(() => _db.auth.signOut());

  @override
  Future<void> deleteAccount() async {
    await _call('account-delete', {'confirm': 'DELETE'});
    // The server does not know this session any more; only this device has to forget it.
    await _db.auth
        .signOut(scope: SignOutScope.local)
        .catchError((_) {}, test: (e) => e is AuthException);
  }

  // Row level security limits every query below to the signed-in player.

  @override
  Future<Player> player() => _guard(() async {
        final (profile, stats, wallet, unlocked) = await (
          _db.from('profiles').select().single(),
          _db.from('player_stats').select().single(),
          _db.from('currencies').select().single(),
          _db.from('player_achievements').select('achievements(name)'),
        ).wait;
        return Player(
          username: profile['username'] as String,
          isGuest: profile['is_guest'] as bool,
          selectedCarId: profile['selected_player_car_id'] as String?,
          coins: wallet['coins'] as int,
          xp: stats['xp'] as int,
          level: stats['level'] as int,
          racesFinished: stats['races_finished'] as int,
          achievements: [
            for (final a in unlocked)
              (a['achievements'] as Json)['name'] as String,
          ],
        );
      });

  @override
  Future<Garage> garage() => _guard(() async {
        final (me, cars, owned, upgrades) = await (
          player(),
          _db.from('cars').select().order('sort_order', ascending: true),
          _db.from('player_cars').select('*, player_upgrades(upgrade_id)'),
          _db.from('car_upgrades').select().order('level', ascending: true),
        ).wait;
        return Garage(
          player: me,
          cars: cars.map(Car.fromJson).toList(),
          owned: owned.map(OwnedCar.fromJson).toList(),
          upgrades: upgrades.map(Upgrade.fromJson).toList(),
        );
      });

  @override
  Future<void> selectCar(String ownedCarId) => _guard(
        () => _db
            .from('profiles')
            .update({'selected_player_car_id': ownedCarId}).eq('id', userId!),
      );

  @override
  Future<void> setPaint(String ownedCarId, String paintHex) => _guard(
        () => _db
            .from('player_cars')
            .update({'paint_hex': paintHex}).eq('id', ownedCarId),
      );

  @override
  Future<void> buyCar(String carId) =>
      _call('purchase', {'kind': 'car', 'carId': carId});

  @override
  Future<void> buyUpgrade(String ownedCarId, String upgradeId) => _call(
        'purchase',
        {'kind': 'upgrade', 'playerCarId': ownedCarId, 'upgradeId': upgradeId},
      );

  @override
  Future<List<RaceInfo>> races() => _guard(() async {
        final rows = await _db
            .from('races')
            .select()
            .eq('is_active', true)
            .order('reward_coins', ascending: true)
            .order('id', ascending: true);
        // A newer server may offer maps that this version does not contain.
        return rows
            .map(RaceInfo.fromJson)
            .where((r) => trackLayouts.containsKey(r.id))
            .toList();
      });

  @override
  Future<Json> startRace(String raceId) =>
      _call('race-start', {'raceId': raceId});

  @override
  Future<SubmitOutcome> submitRace(
          String sessionId, List<int> splitsMs) async =>
      SubmitOutcome.fromJson(
        await _call('race-submit', {
          'sessionId': sessionId,
          'splitsMs': splitsMs,
        }),
      );

  @override
  Future<Lobby> createLobby(String raceId, int maxPlayers) async =>
      _lobby(await _call('race-lobby',
          {'action': 'create', 'raceId': raceId, 'maxPlayers': maxPlayers}));

  @override
  Future<Lobby> joinLobby(String code) async =>
      _lobby(await _call('race-lobby', {'action': 'join', 'code': code}));

  @override
  Future<Lobby> startLobby(String lobbyId) async => _lobby(
      await _call('race-lobby', {'action': 'start', 'lobbyId': lobbyId}));

  @override
  Future<void> leaveLobby(String lobbyId) =>
      _call('race-lobby', {'action': 'leave', 'lobbyId': lobbyId});

  @override
  Future<Lobby> watchLobby(String lobbyId) => _guard(() async => _lobby(
      await _db.rpc('watch_lobby', params: {'p_lobby': lobbyId}) as Json));

  @override
  String inviteLink(String code) =>
      '${inviteUrl.isEmpty ? '$url/functions/v1/race-invite' : inviteUrl}/$code';

  /// Adds to the launch what the game needs to find the other players.
  Future<Lobby> _lobby(Json view) async {
    if (view['launch'] case final Json launch) {
      final session = _db.auth.currentSession;
      final left =
          DateTime.fromMillisecondsSinceEpoch((session?.expiresAt ?? 0) * 1000)
              .difference(DateTime.now());
      // It has to last for the whole race.
      final token = left > const Duration(minutes: 15)
          ? session!.accessToken
          : (await _guard(() => _db.auth.refreshSession()))
              .session!
              .accessToken;
      launch['online'] = {
        'lobbyId': view['lobbyId'],
        'url': url,
        'key': key,
        'token': token,
        ...onlinePlayers(Lobby.fromJson(view)),
      };
    }
    return Lobby.fromJson(view);
  }

  @override
  Future<List<PastRace>> history() => _guard(() async {
        final rows = await _db
            .from('race_results')
            .select()
            .order('created_at')
            .limit(50);
        return rows.map(PastRace.fromJson).toList();
      });

  @override
  Future<List<LeaderboardRow>> leaderboard(String raceId) => _guard(() async {
        final rows = await _db
            .rpc('get_leaderboard', params: {'p_race': raceId}) as List;
        return rows.map((r) => LeaderboardRow.fromJson(r as Json)).toList();
      });

  Future<Json> _call(String function, Json body) => _guard(
        () async =>
            (await _db.functions.invoke(function, body: body)).data as Json,
      );

  /// Reduces every failure to the exceptions the UI knows.
  static Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run().timeout(const Duration(seconds: 20));
    } on ParallelWaitError<Object?, Object?> catch (e) {
      final errors = e.errors as (Object?, Object?, Object?, Object?);
      throw _translate(errors.$1 ?? errors.$2 ?? errors.$3 ?? errors.$4!);
    } catch (e) {
      throw _translate(e);
    }
  }

  static Object _translate(Object e) => switch (e) {
        AsyncError(:final error) => _translate(error),
        GameRuleException() || OfflineException() => e,
        AuthRetryableFetchException() ||
        IOException() ||
        ClientException() ||
        TimeoutException() =>
          const OfflineException(),
        AuthException(:final message) => AuthFailure(message),
        // A rule the database raised on purpose; see 0300 in supabase/migrations.
        PostgrestException(code: 'P0001', :final message) =>
          GameRuleException(message),
        PostgrestException(code: '23505') =>
          const GameRuleException('NAME_TAKEN'),
        FunctionException(:final status, :final details) => GameRuleException(
            status < 500 && details is Map && details['error'] is String
                ? details['error'] as String
                : 'SERVER_ERROR',
          ),
        _ => const GameRuleException('SERVER_ERROR'),
      };
}
