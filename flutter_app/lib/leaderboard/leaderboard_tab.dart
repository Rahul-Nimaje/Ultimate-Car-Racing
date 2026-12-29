import 'package:flutter/material.dart';

import '../core/loader.dart';
import '../core/services.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../services/game_backend.dart';
import '../services/models.dart';

/// Best times on the chosen map, with each gap to the fastest drawn to scale.
class LeaderboardTab extends StatelessWidget {
  const LeaderboardTab({super.key});

  @override
  Widget build(BuildContext context) {
    final backend = Services.of(context).backend;
    return ValueListenableBuilder(
      valueListenable: chosenMap,
      builder: (context, map, _) => _board(backend, map),
    );
  }

  Widget _board(GameBackend backend, String map) {
    return Loader<(List<RaceInfo>, RaceInfo?, List<LeaderboardRow>)>(
      key: ValueKey(map),
      load: () async {
        final races = await backend.races();
        final race = chosenOf(races);
        return (
          races,
          race,
          race == null ? <LeaderboardRow>[] : await backend.leaderboard(race.id)
        );
      },
      builder: (context, data, _) {
        final (races, race, rows) = data;
        final worst = rows.isEmpty ? 0 : rows.last.bestMs - rows.first.bestMs;
        return Panes(
          leftShare: 42,
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          left: Column(
            children: [
              Heading(race?.name ?? 'Best times'),
              Padding(
                padding: const EdgeInsets.all(14),
                child: AspectRatio(
                    aspectRatio: 1.35,
                    child: TrackMap(race?.id ?? map, stroke: 6)),
              ),
              if (races.length > 1) MapChoice(races),
            ],
          ),
          right: Column(
            spacing: 10,
            children: [
              if (rows.isEmpty)
                const Glass(
                    child: Text(
                        'No times yet. Finish a race to set the first one.')),
              for (final row in rows)
                Glass(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  lit: row.isMe,
                  child: _Row(
                      row: row,
                      gap: row.bestMs - rows.first.bestMs,
                      worst: worst),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.row, required this.gap, required this.worst});
  final LeaderboardRow row;
  final int gap, worst;

  @override
  Widget build(BuildContext context) => Row(
        spacing: 14,
        children: [
          SizedBox(
            width: 40,
            child: Text('${row.rank}',
                style: speedType(48,
                    color: row.rank == 1 ? Palette.sodium : Palette.line)),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 7,
              children: [
                Text(row.isMe ? '${row.username} (you)' : row.username,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w600)),
                if (gap > 0)
                  FractionallySizedBox(
                    widthFactor: (gap / worst).clamp(0.04, 1.0),
                    child: Container(
                      height: 4,
                      decoration: ShapeDecoration(
                          shape: const Slant(lean: 1),
                          color: Palette.line.withValues(alpha: 0.4)),
                    ),
                  ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(formatRaceTime(row.bestMs), style: speedType(28)),
              Text(
                  gap == 0
                      ? 'Fastest'
                      : '+${(gap / 1000).toStringAsFixed(3)} s',
                  style: const TextStyle(fontSize: 13, color: Palette.muted)),
            ],
          ),
        ],
      );
}
