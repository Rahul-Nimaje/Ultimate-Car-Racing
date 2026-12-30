typedef Json = Map<String, dynamic>;

class CarStats {
  const CarStats({
    required this.topSpeedKph,
    required this.acceleration,
    required this.braking,
    required this.grip,
  });

  final double topSpeedKph, acceleration, braking, grip;
}

class Car {
  const Car({
    required this.id,
    required this.name,
    required this.carClass,
    required this.price,
    required this.base,
  });

  Car.fromJson(Json j)
      : id = j['id'] as String,
        name = j['name'] as String,
        carClass = j['class'] as String,
        price = j['price'] as int,
        base = CarStats(
          topSpeedKph: (j['top_speed_kph'] as num).toDouble(),
          acceleration: (j['acceleration_mps2'] as num).toDouble(),
          braking: (j['braking_mps2'] as num).toDouble(),
          grip: (j['grip_g'] as num).toDouble(),
        );

  final String id, name, carClass;
  final int price;
  final CarStats base;
}

class Upgrade {
  const Upgrade({
    required this.id,
    required this.slot,
    required this.level,
    required this.price,
    this.topSpeedPct = 0,
    this.accelerationPct = 0,
    this.brakingPct = 0,
    this.gripPct = 0,
  });

  Upgrade.fromJson(Json j)
      : id = j['id'] as String,
        slot = j['slot'] as String,
        level = j['level'] as int,
        price = j['price'] as int,
        topSpeedPct = (j['top_speed_pct'] as num).toDouble(),
        accelerationPct = (j['acceleration_pct'] as num).toDouble(),
        brakingPct = (j['braking_pct'] as num).toDouble(),
        gripPct = (j['grip_pct'] as num).toDouble();

  final String id, slot;
  final int level, price;
  final double topSpeedPct, accelerationPct, brakingPct, gripPct;
}

class OwnedCar {
  const OwnedCar({
    required this.id,
    required this.carId,
    required this.paintHex,
    required this.upgradeIds,
  });

  OwnedCar.fromJson(Json j)
      : id = j['id'] as String,
        carId = j['car_id'] as String,
        paintHex = j['paint_hex'] as String,
        upgradeIds = {
          for (final u in j['player_upgrades'] as List)
            (u as Json)['upgrade_id'] as String,
        };

  final String id, carId, paintHex;
  final Set<String> upgradeIds;
}

class Player {
  const Player({
    required this.username,
    required this.coins,
    required this.xp,
    required this.level,
    required this.racesFinished,
    required this.selectedCarId,
    required this.achievements,
    this.isGuest = false,
  });

  final String username;

  /// Plays without an account; [username] is then the guest id.
  final bool isGuest;
  final int coins, xp, level, racesFinished;

  /// Id of the selected [OwnedCar].
  final String? selectedCarId;
  final List<String> achievements;

  /// Level n starts at 100 (n - 1)² XP, as computed by the database.
  int get xpToNext => 100 * level * level - xp;

  /// Share of the current level already done, 0..1.
  double get levelProgress =>
      (1 - xpToNext / (100 * (2 * level - 1))).clamp(0.0, 1.0);
}

class RaceInfo {
  const RaceInfo({
    required this.id,
    required this.name,
    required this.laps,
    required this.coins,
    required this.xp,
  });

  RaceInfo.fromJson(Json j)
      : id = j['id'] as String,
        name = j['name'] as String,
        laps = j['laps'] as int,
        coins = j['reward_coins'] as int,
        xp = j['reward_xp'] as int;

  final String id, name;
  final int laps, coins, xp;
}

class PastRace {
  const PastRace({
    required this.raceId,
    required this.totalMs,
    required this.coins,
    required this.at,
  });

  PastRace.fromJson(Json j)
      : raceId = j['race_id'] as String,
        totalMs = j['total_ms'] as int,
        coins = j['coins_awarded'] as int,
        at = DateTime.parse(j['created_at'] as String).toLocal();

  final String raceId;
  final int totalMs, coins;
  final DateTime at;
}

class LeaderboardRow {
  const LeaderboardRow({
    required this.rank,
    required this.username,
    required this.bestMs,
    required this.isMe,
  });

  LeaderboardRow.fromJson(Json j)
      : rank = j['rank'] as int,
        username = j['username'] as String,
        bestMs = j['best_ms'] as int,
        isMe = j['is_me'] as bool;

  final int rank, bestMs;
  final String username;
  final bool isMe;
}

class SubmitOutcome {
  const SubmitOutcome({
    required this.accepted,
    this.reason,
    this.coins = 0,
    this.xp = 0,
    this.achievements = const [],
  });

  SubmitOutcome.fromJson(Json j)
      : accepted = j['accepted'] as bool,
        reason = j['reason'] as String?,
        coins = j['coins'] as int? ?? 0,
        xp = j['xp'] as int? ?? 0,
        achievements = [
          for (final a in j['achievements'] as List? ?? []) a as String,
        ];

  final bool accepted;
  final String? reason;
  final int coins, xp;

  /// Names of those that this race brought.
  final List<String> achievements;
}

/// Someone in a race room.
class LobbyPlayer {
  const LobbyPlayer({
    required this.username,
    required this.slot,
    required this.car,
    this.isHost = false,
    this.isMe = false,
    this.away = false,
    this.gaveUp = false,
    this.totalMs,
  });

  LobbyPlayer.fromJson(Json j)
      : username = j['username'] as String,
        slot = j['slot'] as int,
        car = j['car'] as Json,
        isHost = j['isHost'] as bool,
        isMe = j['isMe'] as bool,
        away = j['away'] as bool,
        gaveUp = j['gaveUp'] as bool? ?? false,
        totalMs = j['totalMs'] as int?;

  final String username;

  /// Place on the starting grid.
  final int slot;

  /// As in the launch payload.
  final Json car;
  final bool isHost, isMe, away, gaveUp;

  /// Finishing time, once the server has accepted it.
  final int? totalMs;
}

enum LobbyStatus { open, racing, closed }

/// A room for a race between friends, as `lobby_view` in the database describes it.
class Lobby {
  const Lobby({
    required this.id,
    required this.code,
    required this.raceId,
    required this.status,
    required this.maxPlayers,
    required this.expiresIn,
    required this.players,
    this.launch,
  });

  Lobby.fromJson(Json j)
      : id = j['lobbyId'] as String,
        code = j['code'] as String,
        raceId = j['raceId'] as String,
        status = LobbyStatus.values.byName(j['status'] as String),
        maxPlayers = j['maxPlayers'] as int,
        expiresIn = Duration(milliseconds: (j['expiresInMs'] as num).toInt()),
        players = [
          for (final p in j['players'] as List? ?? const [])
            LobbyPlayer.fromJson(p as Json),
        ],
        launch = j['launch'] as Json?;

  final String id, code, raceId;
  final LobbyStatus status;
  final int maxPlayers;
  final Duration expiresIn;
  final List<LobbyPlayer> players;

  /// What the game needs, from the start until this player has finished or given up.
  final Json? launch;

  LobbyPlayer? get me => players.where((p) => p.isMe).firstOrNull;
  bool get iAmHost => me?.isHost ?? false;

  /// Everyone has a time or gave up.
  bool get isDecided => players.every((p) => p.totalMs != null || p.gaveUp);

  /// Finishers by time, then those still racing, then those who gave up.
  List<LobbyPlayer> get standings {
    int rank(LobbyPlayer p) => p.totalMs != null
        ? 0
        : p.gaveUp
            ? 2
            : 1;
    return [...players]..sort((a, b) {
        final byRank = rank(a).compareTo(rank(b));
        if (byRank != 0) return byRank;
        final byTime = (a.totalMs ?? 0).compareTo(b.totalMs ?? 0);
        return byTime != 0 ? byTime : a.slot.compareTo(b.slot);
      });
  }
}

/// Everything the garage screens need, loaded together.
class Garage {
  const Garage({
    required this.player,
    required this.cars,
    required this.owned,
    required this.upgrades,
  });

  final Player player;
  final List<Car> cars;
  final List<OwnedCar> owned;
  final List<Upgrade> upgrades;

  Car carOf(OwnedCar o) => cars.firstWhere((c) => c.id == o.carId);

  OwnedCar? ownedById(String? id) => owned.where((o) => o.id == id).firstOrNull;

  OwnedCar? ownedOf(Car car) =>
      owned.where((o) => o.carId == car.id).firstOrNull;

  /// Mirrors `car_loadout` in the database, which decides what is raced.
  CarStats statsOf(Car car, Set<String> upgradeIds) {
    final fitted = upgrades.where((u) => upgradeIds.contains(u.id));
    double boost(double base, double Function(Upgrade) pct) =>
        base * (1 + fitted.fold(0.0, (sum, u) => sum + pct(u)) / 100);
    return CarStats(
      topSpeedKph: boost(car.base.topSpeedKph, (u) => u.topSpeedPct),
      acceleration: boost(car.base.acceleration, (u) => u.accelerationPct),
      braking: boost(car.base.braking, (u) => u.brakingPct),
      grip: boost(car.base.grip, (u) => u.gripPct),
    );
  }
}

/// The part of a launch that names the players; see docs/bridge.md.
Json onlinePlayers(Lobby lobby) => {
      'slot': lobby.me!.slot,
      'players': [
        for (final p in lobby.players)
          {'slot': p.slot, 'username': p.username, 'car': p.car},
      ],
    };
