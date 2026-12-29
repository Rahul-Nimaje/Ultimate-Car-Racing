import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/loader.dart';
import '../core/services.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../home/result_screen.dart';
import '../services/game_backend.dart';
import '../services/invites.dart';
import '../services/models.dart';
import '../services/race_service.dart';
import '../services/tracks.dart';

/// The room of a race between friends: waiting, then racing, then the standings.
class LobbyScreen extends StatefulWidget {
  const LobbyScreen({super.key, required this.enter});

  /// Creates or joins the room.
  final Future<Lobby> Function() enter;

  /// The room on screen now, if any.
  static ({String code, bool racing})? here;

  @override
  State<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends State<LobbyScreen> {
  static const _every = Duration(milliseconds: 1500);

  late final GameBackend _backend;
  late final RaceService _races;
  Timer? _timer;
  Lobby? _lobby;
  Object? _error;
  RaceReport? _report;
  bool _busy = false, _offline = false, _raced = false;

  @override
  void initState() {
    super.initState();
    final services = Services.of(context);
    _backend = services.backend;
    _races = services.races;
    _enter();
  }

  @override
  void dispose() {
    _timer?.cancel();
    LobbyScreen.here = null;
    if (_lobby case final lobby? when lobby.status == LobbyStatus.open) {
      // If this gets lost, the server frees the place after a few minutes.
      _backend.leaveLobby(lobby.id).catchError((_) {});
    }
    super.dispose();
  }

  Future<void> _enter() async {
    setState(() => _error = null);
    try {
      final lobby = await widget.enter();
      if (!mounted) {
        if (lobby.status == LobbyStatus.open) {
          await _backend.leaveLobby(lobby.id).catchError((_) {});
        }
        return;
      }
      _show(lobby);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _show(Lobby lobby) {
    setState(() {
      _lobby = lobby;
      _offline = false;
    });
    LobbyScreen.here = (code: lobby.code, racing: _busy && _raced);
    if (lobby.launch != null && !_raced) {
      _race(lobby);
    } else {
      _watchSoon();
    }
  }

  /// One request at a time, so an old answer never replaces a newer one.
  void _watchSoon([Duration wait = _every]) {
    _timer?.cancel();
    if (_lobby!.status == LobbyStatus.racing && _lobby!.isDecided) return;
    _timer = Timer(wait, () async {
      try {
        final lobby = await _backend.watchLobby(_lobby!.id);
        if (mounted && !_busy) _show(lobby);
      } on OfflineException {
        if (!mounted) return;
        setState(() => _offline = true);
        _watchSoon();
      } catch (e) {
        if (!mounted) return;
        if (e case GameRuleException(code: 'LOBBY_NOT_FOUND')) {
          setState(() {
            _error = e;
            _lobby = null;
          });
        } else {
          _watchSoon();
        }
      }
    });
  }

  Future<void> _start() async {
    _timer?.cancel();
    setState(() => _busy = true);
    Lobby? lobby;
    await attempt(
        context, () async => lobby = await _backend.startLobby(_lobby!.id));
    if (!mounted) return;
    setState(() => _busy = false);
    lobby == null ? _watchSoon() : _show(lobby!);
  }

  Future<void> _race(Lobby lobby) async {
    _timer?.cancel();
    _raced = true;
    setState(() => _busy = true);
    LobbyScreen.here = (code: lobby.code, racing: true);
    RaceReport? report;
    await attempt(
        context, () async => report = await _races.raceFriends(lobby));
    if (!mounted) return;
    LobbyScreen.here = (code: lobby.code, racing: false);
    setState(() {
      _busy = false;
      _report = report ?? const RaceAbandoned();
    });
    _watchSoon(Duration.zero);
  }

  @override
  Widget build(BuildContext context) {
    final lobby = _lobby;
    return Scaffold(
      body: Scene(
        lobby?.status == LobbyStatus.racing ? 'finish' : 'street',
        dim: 0.5,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 10, 18, 4),
                child: Heading(
                    _report == null ? 'Race friends' : 'Race results',
                    back: true),
              ),
              Expanded(
                child: lobby == null
                    ? _entering()
                    : Panes(
                        left: _players(lobby),
                        right: lobby.status == LobbyStatus.racing
                            ? _result(lobby)
                            : _invitation(lobby),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _entering() => Center(
        child: _error == null
            ? const CircularProgressIndicator()
            : SingleChildScrollView(
                padding: const EdgeInsets.all(18),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Glass(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 16,
                      children: [
                        Text(describeError(_error!),
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 18)),
                        if (_error is OfflineException)
                          FilledButton(
                              onPressed: _enter,
                              child: const Text('Try again')),
                        OutlinedButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('Back')),
                      ],
                    ),
                  ),
                ),
              ),
      );

  Widget _players(Lobby lobby) {
    final racing = lobby.status == LobbyStatus.racing;
    return Glass(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(
              racing
                  ? 'Standings'
                  : '${lobby.players.length} of ${lobby.maxPlayers} players',
              style: speedType(30)),
          for (final (i, p)
              in (racing ? lobby.standings : lobby.players).indexed)
            Row(
              spacing: 12,
              children: [
                SizedBox(
                  width: 26,
                  child: racing
                      ? Text(p.totalMs == null ? '' : '${i + 1}',
                          style: speedType(26, color: Palette.sodium))
                      : Icon(Icons.directions_car_filled_rounded,
                          color: _paint(p)),
                ),
                Expanded(
                  child: Text(p.isMe ? '${p.username} (you)' : p.username,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: speedType(24)),
                ),
                Text(
                  racing
                      ? p.totalMs != null
                          ? formatRaceTime(p.totalMs!)
                          : p.gaveUp
                              ? 'Gave up'
                              : 'Racing'
                      : p.isHost
                          ? 'Host'
                          : p.away
                              ? 'Away'
                              : 'Ready',
                  style: const TextStyle(
                      color: Palette.muted, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          if (_offline)
            const Text('Connection lost. Trying again.',
                style: TextStyle(color: Palette.sodium)),
        ],
      ),
    );
  }

  static Color _paint(LobbyPlayer p) => Color(0xFF000000 |
      int.parse((p.car['paintHex'] as String).substring(1), radix: 16));

  Widget _invitation(Lobby lobby) {
    final link = _backend.inviteLink(lobby.code);
    final enough = lobby.players.length > 1;
    return Glass(
      lit: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          if (trackNames[lobby.raceId] case final name?)
            Text(name, style: speedType(30)),
          const Text('Race code', style: TextStyle(color: Palette.muted)),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: SelectableText(lobby.code,
                style: speedType(52).copyWith(letterSpacing: 4)),
          ),
          if (link == null)
            const Text(
                'This demo has no server, so friends on other phones cannot join.',
                style: TextStyle(color: Palette.sodium))
          else
            Row(
              spacing: 10,
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        _send('Race me in Ultimate Street Racing! $link', link),
                    icon: const Icon(Icons.share_rounded),
                    label: const FittedBox(child: Text('Share link')),
                  ),
                ),
                IconButton(
                  tooltip: 'Copy link',
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: link));
                    _say('Link copied');
                  },
                  icon: const Icon(Icons.copy_rounded),
                ),
              ],
            ),
          Text(
              lobby.expiresIn == Duration.zero
                  ? 'This invitation has expired. Create a new race.'
                  : 'The link works for ${(lobby.expiresIn.inSeconds / 60).ceil()} more minutes.',
              style: const TextStyle(color: Palette.muted)),
          if (lobby.iAmHost)
            FilledButton(
              onPressed: enough && !_busy && lobby.expiresIn > Duration.zero
                  ? _start
                  : null,
              child: FittedBox(
                  child: Text(_busy
                      ? 'Starting'
                      : enough
                          ? 'Start race'
                          : 'Waiting for friends')),
            )
          else
            Text('Waiting for the host to start.', style: speedType(24)),
        ],
      ),
    );
  }

  Future<void> _send(String text, String link) async {
    if (!await Invites.share(text)) _say('Link copied');
  }

  void _say(String what) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(what)));
  }

  Widget _result(Lobby lobby) {
    final report = _report;
    final (title, _, detail) = report == null
        ? (_raced ? 'Racing' : 'This race is over', null, '')
        : describeReport(report);
    return Glass(
      lit: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Text(title, style: speedType(34)),
          if (detail.isNotEmpty) Text(detail),
          if (report != null && !lobby.isDecided)
            const Text('Waiting for the others to finish.',
                style: TextStyle(color: Palette.muted)),
          FilledButton(
              onPressed: _busy
                  ? null
                  : () => Navigator.popUntil(context, (r) => r.isFirst),
              child: const Text('Continue')),
        ],
      ),
    );
  }
}
