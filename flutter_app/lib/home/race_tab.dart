import 'dart:async';

import 'package:flutter/material.dart';

import '../core/loader.dart';
import '../core/services.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../garage/car_art.dart';
import '../friends/friends_screen.dart';
import '../profile/settings_screen.dart';
import '../services/models.dart';
import 'result_screen.dart';

/// The player's car on the street, ready to go.
class RaceTab extends StatefulWidget {
  const RaceTab({super.key});

  @override
  State<RaceTab> createState() => _RaceTabState();
}

class _RaceTabState extends State<RaceTab> {
  bool _busy = false;

  Future<(Garage, List<RaceInfo>)> _load() async {
    final s = Services.of(context);
    // First, so results stored offline are already counted in what loads next.
    await s.races.flush();
    final data = await (s.backend.garage(), s.backend.races()).wait.onError(
          (ParallelWaitError<(Garage?, List<RaceInfo>?),
                          (AsyncError?, AsyncError?)>
                      e,
                  _) =>
              throw (e.errors.$1 ?? e.errors.$2)!.error,
        );
    glowLike(data.$1);
    return data;
  }

  Future<void> _race(
      RaceInfo race, String racer, Future<void> Function() reload) async {
    setState(() => _busy = true);
    final races = Services.of(context).races;
    await attempt(context, () async {
      final report = await races.race(race.id, racer: racer, prize: race);
      if (!mounted) return;
      await Navigator.push(
          context,
          MaterialPageRoute<void>(
              builder: (_) => ResultScreen(report: report, map: race.id)));
    });
    await reload();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Loader<(Garage, List<RaceInfo>)>(
        load: _load,
        builder: (context, data, reload) {
          final (garage, races) = data;
          final owned = garage.ownedById(garage.player.selectedCarId);
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
                child: _PlayerBar(garage.player),
              ),
              Expanded(
                child: Panes(
                  leftShare: 54,
                  left: owned == null
                      ? const SizedBox()
                      : _Hero(
                          name: garage.carOf(owned).name,
                          paintHex: owned.paintHex),
                  right: ValueListenableBuilder(
                    valueListenable: chosenMap,
                    builder: (context, _, __) => switch (chosenOf(races)) {
                      final race? =>
                        _ticket(race, races, garage.player.username, reload),
                      null => const SizedBox(),
                    },
                  ),
                ),
              ),
            ],
          );
        },
      );

  Widget _ticket(RaceInfo race, List<RaceInfo> races, String racer,
          Future<void> Function() reload) =>
      Glass(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Row(
              spacing: 16,
              children: [
                SizedBox(width: 88, height: 72, child: TrackMap(race.id)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Text(race.name, style: speedType(32)),
                      Text('${race.laps} laps, three rivals',
                          style: const TextStyle(color: Palette.muted)),
                      Text('Win ${race.coins} coins, ${race.xp} XP',
                          style: const TextStyle(
                              color: Palette.sodium,
                              fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ],
            ),
            if (races.length > 1) MapChoice(races),
            const LookChoice(),
            Row(
              spacing: 6,
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: _busy ? null : () => _race(race, racer, reload),
                    child: Text(_busy ? 'Starting' : 'Start race'),
                  ),
                ),
                IconButton(
                  tooltip: 'Settings',
                  onPressed: () => openSettings(context),
                  icon: const Icon(Icons.settings_rounded, size: 30),
                ),
              ],
            ),
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () async {
                      await Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                              builder: (_) => FriendsScreen(race: race)));
                      await reload();
                    },
              child: const Text('Race friends'),
            ),
          ],
        ),
      );
}

class _PlayerBar extends StatelessWidget {
  const _PlayerBar(this.player);
  final Player player;

  @override
  Widget build(BuildContext context) => Row(
        spacing: 12,
        children: [
          LevelRing(player.level, player.levelProgress),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(player.username,
                    style: speedType(24),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                Text('${player.xpToNext} XP to level ${player.level + 1}',
                    style: const TextStyle(fontSize: 13, color: Palette.muted)),
              ],
            ),
          ),
          Coins(player.coins),
        ],
      );
}

/// The car's name across the sky, with the car parked in front of it.
class _Hero extends StatelessWidget {
  const _Hero({required this.name, required this.paintHex});
  final String name, paintHex;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final width = box.maxWidth.clamp(0.0, 620.0);
          return Center(
            child: SizedBox(
              width: width,
              height: width * 0.79,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    height: width * 0.25,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child:
                          FittedBox(child: Text(name, style: speedType(120))),
                    ),
                  ),
                  Positioned(
                    left: -width * 0.05,
                    right: -width * 0.05,
                    bottom: 0,
                    child: CarOnRoad(paintHex: paintHex),
                  ),
                ],
              ),
            ),
          );
        },
      );
}
