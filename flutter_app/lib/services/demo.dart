import 'dart:async';
import 'dart:math';

import 'game_backend.dart';
import 'models.dart';
import 'race_engine.dart';

/// In-memory stand-ins for Supabase and the 3D game: `--dart-define=DEMO=true`, and tests.
class DemoBackend implements GameBackend {
  final _users = StreamController<String?>.broadcast();
  String? _user;
  String _username = 'demo_racer';
  bool _guest = false;
  int coins = 1000, xp = 0;
  bool offline = false;
  String _selected = 'own_vento_s';
  int _sessions = 0;
  final _paint = {'own_vento_s': '#D7263D'};
  final _upgrades = <String, Set<String>>{'own_vento_s': {}};
  final _history = <PastRace>[];
  final _paid = <String, SubmitOutcome>{};

  static const _cars = [
    Car(
        id: 'vento_s',
        name: 'Vento S',
        carClass: 'street',
        price: 0,
        base:
            CarStats(topSpeedKph: 215, acceleration: 6, braking: 9.5, grip: 1)),
    Car(
        id: 'kaido_rs',
        name: 'Kaido RS',
        carClass: 'street',
        price: 2500,
        base: CarStats(
            topSpeedKph: 240, acceleration: 6.8, braking: 10, grip: 1.08)),
    Car(
        id: 'apex_v12',
        name: 'Apex V12',
        carClass: 'super',
        price: 25000,
        base: CarStats(
            topSpeedKph: 330, acceleration: 10, braking: 12.5, grip: 1.32)),
  ];
  static const _catalogue = [
    Upgrade(
        id: 'engine_1',
        slot: 'engine',
        level: 1,
        price: 400,
        topSpeedPct: 2,
        accelerationPct: 4),
    Upgrade(
        id: 'engine_2',
        slot: 'engine',
        level: 2,
        price: 900,
        topSpeedPct: 2,
        accelerationPct: 4),
    Upgrade(
        id: 'brakes_1', slot: 'brakes', level: 1, price: 250, brakingPct: 5),
    Upgrade(
        id: 'suspension_1',
        slot: 'suspension',
        level: 1,
        price: 300,
        gripPct: 3),
  ];
  static const _races = [
    RaceInfo(
        id: 'harbor_loop', name: 'Harbor Loop', laps: 2, coins: 250, xp: 60),
    RaceInfo(id: 'old_town', name: 'Old Town', laps: 2, coins: 275, xp: 65),
    RaceInfo(
        id: 'skyline_ring', name: 'Skyline Ring', laps: 3, coins: 300, xp: 70),
    RaceInfo(id: 'riverside', name: 'Riverside', laps: 2, coins: 350, xp: 85),
  ];
  static RaceInfo _raceOf(String id) => _races.firstWhere((r) => r.id == id);

  /// Race id by session.
  final _raced = <String, String>{};

  void _online() {
    if (offline) throw const OfflineException();
  }

  void _spend(int price) {
    if (coins < price) throw const GameRuleException('INSUFFICIENT_COINS');
    coins -= price;
  }

  @override
  String? get userId => _user;
  @override
  Stream<String?> get userChanges => _users.stream;

  @override
  Future<void> signIn(String email, String password) async {
    _online();
    _users.add(_user = 'demo');
  }

  @override
  Future<bool> signUp(String email, String password, String username) async {
    _username = username;
    await signIn(email, password);
    return true;
  }

  @override
  Future<void> signInAsGuest() async {
    _online();
    final id = Random().nextInt(1 << 32).toRadixString(16).padLeft(8, '0');
    _guest = true;
    _username = 'guest_$id';
    _users.add(_user = _username);
  }

  @override
  Future<bool> registerGuest(
      String email, String password, String username) async {
    _online();
    _guest = false;
    _username = username;
    return true;
  }

  @override
  Future<void> signOut() async {
    // Nobody can get back into a guest's garage.
    if (_guest) _forget();
    _users.add(_user = null);
  }

  @override
  Future<void> deleteAccount() async {
    _online();
    _forget();
    _users.add(_user = null);
  }

  void _forget() {
    _guest = false;
    _username = 'demo_racer';
    coins = 1000;
    xp = 0;
    _history.clear();
    _selected = 'own_vento_s';
    _paint
      ..clear()
      ..['own_vento_s'] = '#D7263D';
    _upgrades
      ..clear()
      ..['own_vento_s'] = {};
  }

  @override
  Future<Player> player() async {
    _online();
    return Player(
      username: _username,
      isGuest: _guest,
      coins: coins,
      xp: xp,
      level: 1 + sqrt(xp / 100).floor(),
      racesFinished: _history.length,
      selectedCarId: _selected,
      achievements: [if (_history.isNotEmpty) 'First Finish'],
    );
  }

  @override
  Future<Garage> garage() async => Garage(
        player: await player(),
        cars: _cars,
        upgrades: _catalogue,
        owned: [
          for (final MapEntry(:key, :value) in _paint.entries)
            OwnedCar(
              id: key,
              carId: key.substring(4),
              paintHex: value,
              upgradeIds: {..._upgrades[key]!},
            ),
        ],
      );

  @override
  Future<void> selectCar(String ownedCarId) async => _selected = ownedCarId;

  @override
  Future<void> setPaint(String ownedCarId, String paintHex) async =>
      _paint[ownedCarId] = paintHex;

  @override
  Future<void> buyCar(String carId) async {
    _online();
    _spend(_cars.firstWhere((c) => c.id == carId).price);
    _paint['own_$carId'] = '#D7263D';
    _upgrades['own_$carId'] = {};
  }

  @override
  Future<void> buyUpgrade(String ownedCarId, String upgradeId) async {
    _online();
    _spend(_catalogue.firstWhere((u) => u.id == upgradeId).price);
    _upgrades[ownedCarId]!.add(upgradeId);
  }

  @override
  Future<List<RaceInfo>> races() async => _races;

  @override
  Future<Json> startRace(String raceId) async {
    _online();
    final session = 's${++_sessions}';
    _raced[session] = raceId;
    return {
      'protocol': 1,
      'sessionId': session,
      'raceId': raceId,
      'laps': _raceOf(raceId).laps,
      'checkpointsPerLap': 8,
      'car': await _loadout(),
    };
  }

  Future<Json> _loadout() async {
    final g = await garage();
    final owned = g.ownedById(_selected)!;
    final stats = g.statsOf(g.carOf(owned), owned.upgradeIds);
    return {
      'carId': owned.carId,
      'paintHex': owned.paintHex,
      'topSpeedKph': stats.topSpeedKph,
      'accelerationMps2': stats.acceleration,
      'brakingMps2': stats.braking,
      'gripG': stats.grip,
    };
  }

  @override
  Future<SubmitOutcome> submitRace(String sessionId, List<int> splitsMs) async {
    _online();
    for (final room in rooms.values) {
      room.players[this]?.time(sessionId, splitsMs.last);
    }
    return _paid.putIfAbsent(sessionId, () {
      final race = _raceOf(_raced[sessionId] ??
          rooms[sessionId.split('-').first]?.raceId ??
          _races.first.id);
      coins += race.coins;
      xp += race.xp;
      _history.insert(
          0,
          PastRace(
              raceId: race.id,
              totalMs: splitsMs.last,
              coins: race.coins,
              at: DateTime.now()));
      return SubmitOutcome(
          accepted: true,
          coins: race.coins,
          xp: race.xp,
          achievements: [if (_history.length == 1) 'First Finish']);
    });
  }

  /// Rooms by code, shared by all demo backends that are given the same map.
  Map<String, DemoRoom> rooms = {};

  @override
  String? inviteLink(String code) => null;

  @override
  Future<Lobby> createLobby(String raceId, int maxPlayers) async {
    _online();
    const letters = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
    final random = Random();
    final code = [
      for (var i = 0; i < 8; i++) letters[random.nextInt(letters.length)]
    ].join();
    rooms[code] = DemoRoom(code, raceId, maxPlayers);
    return joinLobby(code);
  }

  @override
  Future<Lobby> joinLobby(String code) async {
    _online();
    final room = rooms[code.toUpperCase()];
    if (room == null) throw const GameRuleException('INVITE_INVALID');
    if (!room.players.containsKey(this)) {
      if (room.started) throw const GameRuleException('RACE_STARTED');
      if (room.expired) throw const GameRuleException('INVITE_EXPIRED');
      if (room.players.length >= room.maxPlayers) {
        throw const GameRuleException('LOBBY_FULL');
      }
      room.players[this] = DemoSeat(_username, await _loadout());
    }
    return room.seenBy(this);
  }

  DemoRoom _room(String id) =>
      rooms.values
          .where((r) => r.code == id && r.players.containsKey(this))
          .firstOrNull ??
      (throw const GameRuleException('LOBBY_NOT_FOUND'));

  @override
  Future<Lobby> watchLobby(String lobbyId) async {
    _online();
    return _room(lobbyId).seenBy(this);
  }

  @override
  Future<Lobby> startLobby(String lobbyId) async {
    _online();
    final room = _room(lobbyId);
    if (room.players.length < 2) {
      throw const GameRuleException('NEED_MORE_PLAYERS');
    }
    for (final seat in room.players.values) {
      seat.session ??= '${room.code}-${seat.username}';
    }
    return room.seenBy(this);
  }

  @override
  Future<void> leaveLobby(String lobbyId) async {
    final room = _room(lobbyId);
    if (room.started) {
      room.players[this]!.gaveUp = true;
    } else {
      room.players.remove(this);
    }
  }

  @override
  Future<List<PastRace>> history() async => [..._history];

  @override
  Future<List<LeaderboardRow>> leaderboard(String raceId) async {
    final times = [
      ('nightshift', 139214, false),
      ('kerb_hopper', 151730, false),
      for (final h in _history.where((h) => h.raceId == raceId).take(1))
        (_username, h.totalMs, true),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    return [
      for (final (i, t) in times.indexed)
        LeaderboardRow(rank: i + 1, username: t.$1, bestMs: t.$2, isMe: t.$3),
    ];
  }
}

class DemoSeat {
  DemoSeat(this.username, this.car);
  final String username;
  final Json car;
  String? session;
  int? totalMs;
  bool gaveUp = false;

  void time(String session, int ms) {
    if (session == this.session) totalMs = ms;
  }
}

/// A race room in memory. The first player is the host.
class DemoRoom {
  DemoRoom(this.code, this.raceId, this.maxPlayers);
  final String code, raceId;
  final int maxPlayers;
  final players = <DemoBackend, DemoSeat>{};
  bool expired = false;

  bool get started => players.values.any((s) => s.session != null);

  Lobby seenBy(DemoBackend me) {
    final seat = players[me]!;
    return Lobby(
      id: code,
      code: code,
      raceId: raceId,
      status: started ? LobbyStatus.racing : LobbyStatus.open,
      maxPlayers: maxPlayers,
      expiresIn: const Duration(hours: 1),
      players: [
        for (final (i, MapEntry(:key, :value)) in players.entries.indexed)
          LobbyPlayer(
            username: value.username,
            slot: i,
            car: value.car,
            isHost: i == 0,
            isMe: key == me,
            gaveUp: value.gaveUp,
            totalMs: value.totalMs,
          ),
      ],
      launch: seat.session == null || seat.totalMs != null || seat.gaveUp
          ? null
          : {
              'protocol': 1,
              'sessionId': seat.session,
              'raceId': raceId,
              'laps': DemoBackend._raceOf(raceId).laps,
              'checkpointsPerLap': 8,
              'car': seat.car,
            },
    );
  }
}

/// Pretends the player drove a fixed race.
class DemoRaceEngine implements RaceEngine {
  @override
  Future<void> ensureAvailable() async {}

  @override
  Future<RaceOutcome?> run(Json launch) async => RaceOutcome(
        sessionId: launch['sessionId'] as String,
        splitsMs: [
          for (var i = 1; i <= (launch['laps'] as int) * 8; i++) i * 9350
        ],
      );

  @override
  Future<void> show(String name, String paintHex) async =>
      throw const EngineUnavailable();

  @override
  Future<RaceOutcome?> takeUndelivered() async => null;
}
