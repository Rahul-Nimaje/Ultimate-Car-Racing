import 'models.dart';

/// A rule the server enforced, such as `INSUFFICIENT_COINS`.
class GameRuleException implements Exception {
  const GameRuleException(this.code);
  final String code;

  String get message => switch (code) {
        'INSUFFICIENT_COINS' => 'Not enough coins.',
        'ALREADY_OWNED' => 'You already own this.',
        'PREVIOUS_LEVEL_REQUIRED' => 'Buy the previous level first.',
        'RATE_LIMITED' => 'Too many races started. Wait a minute.',
        'NO_CAR_SELECTED' => 'Select a car in the garage first.',
        'UNAUTHORIZED' => 'Your session has expired. Sign in again.',
        'NAME_TAKEN' => 'Someone already uses this racer name.',
        'INVITE_INVALID' => 'This invitation does not exist. Check the link.',
        'INVITE_EXPIRED' =>
          'This invitation has expired. Ask your friend for a new link.',
        'LOBBY_FULL' => 'This race is full.',
        'RACE_STARTED' => 'This race has already started.',
        'LOBBY_NOT_FOUND' => 'You are no longer in this race.',
        'NEED_MORE_PLAYERS' => 'Wait until at least one friend has joined.',
        'NOT_HOST' => 'Only the host can start the race.',
        'TOO_MANY_ROOMS' =>
          'You created many races. Wait a few minutes and try again.',
        'SERVER_ERROR' => 'The server had a problem. Try again shortly.',
        _ => 'That is not possible right now ($code).',
      };
}

/// The server could not be reached. Safe to retry later.
class OfflineException implements Exception {
  const OfflineException();
}

/// Sign-in or registration was refused; [message] is fit to show.
class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;
}

abstract interface class GameBackend {
  /// Id of the signed-in user, or null.
  String? get userId;
  Stream<String?> get userChanges;

  Future<void> signIn(String email, String password);

  /// Returns false when the email address must be confirmed first.
  Future<bool> signUp(String email, String password, String username);

  /// Plays without an account, under a new guest id.
  Future<void> signInAsGuest();

  /// Turns the guest into an account that keeps the same cars, coins and results. Returns false when
  /// the email address must be confirmed first; until then the player stays a guest.
  Future<bool> registerGuest(String email, String password, String username);
  Future<void> signOut();

  /// Removes the account with everything in it, for good, and signs out.
  Future<void> deleteAccount();

  Future<Player> player();
  Future<Garage> garage();
  Future<void> selectCar(String ownedCarId);
  Future<void> setPaint(String ownedCarId, String paintHex);
  Future<void> buyCar(String carId);
  Future<void> buyUpgrade(String ownedCarId, String upgradeId);

  Future<List<RaceInfo>> races();

  /// Opens a race session and returns the launch payload for the 3D engine.
  Future<Json> startRace(String raceId);
  Future<SubmitOutcome> submitRace(String sessionId, List<int> splitsMs);

  /// Opens a room for [maxPlayers] and joins it as the host.
  Future<Lobby> createLobby(String raceId, int maxPlayers);

  /// Safe to repeat: a player who is already in the room gets it back.
  Future<Lobby> joinLobby(String code);

  /// The room as it is now. Called again and again, which also tells the others this player is here.
  Future<Lobby> watchLobby(String lobbyId);
  Future<Lobby> startLobby(String lobbyId);

  /// Frees the place, or gives up a race that has started.
  Future<void> leaveLobby(String lobbyId);

  /// The link to share, or null when there is no server that friends could reach.
  String? inviteLink(String code);

  Future<List<PastRace>> history();
  Future<List<LeaderboardRow>> leaderboard(String raceId);
}
