import 'package:flutter/material.dart';

import '../auth/auth_screen.dart';
import '../core/loader.dart';
import '../core/services.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../services/models.dart';
import '../services/tracks.dart';
import 'about_screens.dart';
import 'settings_screen.dart';

class ProfileTab extends StatelessWidget {
  const ProfileTab({super.key});

  @override
  Widget build(BuildContext context) {
    final backend = Services.of(context).backend;
    return Loader<(Player, List<PastRace>)>(
      load: () async => (await backend.player(), await backend.history()),
      builder: (context, data, reload) {
        final (player, history) = data;
        final best = history.isEmpty
            ? null
            : history
                .where((r) => r.raceId == history.first.raceId)
                .map((r) => r.totalMs)
                .reduce((a, b) => a < b ? a : b);
        return Panes(
          leftShare: 46,
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          left: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _NumberPlate(player.username),
              if (player.isGuest) ...[
                const SizedBox(height: 16),
                _GuestCard(reload),
              ],
              const SizedBox(height: 16),
              Glass(
                child: Row(
                  spacing: 18,
                  children: [
                    LevelRing(player.level, player.levelProgress, size: 78),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 8,
                        children: [
                          _fact('Experience', '${player.xp} XP'),
                          _fact('Races finished', '${player.racesFinished}'),
                          if (best != null)
                            _fact(
                                'Best on ${trackNames[history.first.raceId] ?? 'this map'}',
                                formatRaceTime(best)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                spacing: 10,
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => openSettings(context),
                      child: const FittedBox(child: Text('Settings')),
                    ),
                  ),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        if (player.isGuest && !await _leaveGuest(context)) {
                          return;
                        }
                        if (context.mounted) {
                          await attempt(context, backend.signOut);
                        }
                      },
                      child: const FittedBox(child: Text('Sign out')),
                    ),
                  ),
                ],
              ),
            ],
          ),
          right: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (player.achievements.isNotEmpty) ...[
                Text('Achievements', style: speedType(30)),
                const SizedBox(height: 10),
                for (final name in player.achievements)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Glass(
                      child: Row(
                        spacing: 14,
                        children: [
                          const Icon(Icons.emoji_events_rounded,
                              color: Palette.sodium, size: 30),
                          Expanded(child: Text(name, style: speedType(24))),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
              ],
              Text('Race history', style: speedType(30)),
              const SizedBox(height: 10),
              Glass(
                child: history.isEmpty
                    ? const Text('Your finished races will appear here.')
                    : Column(
                        spacing: 12,
                        children: [
                          for (final race in history)
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(formatRaceTime(race.totalMs),
                                          style: speedType(26)),
                                      Text(
                                          '${trackNames[race.raceId] ?? race.raceId}, '
                                          '${MaterialLocalizations.of(context).formatMediumDate(race.at)}',
                                          style: const TextStyle(
                                              fontSize: 13,
                                              color: Palette.muted)),
                                    ],
                                  ),
                                ),
                                Text('+${race.coins} coins',
                                    style: const TextStyle(
                                        color: Palette.sodium,
                                        fontWeight: FontWeight.w600)),
                              ],
                            ),
                        ],
                      ),
              ),
              const SizedBox(height: 20),
              Text('About', style: speedType(30)),
              const SizedBox(height: 10),
              Row(
                spacing: 10,
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => openLicences(context),
                      child: const FittedBox(child: Text('Licences')),
                    ),
                  ),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => openPrivacy(context),
                      child: const FittedBox(child: Text('Privacy')),
                    ),
                  ),
                ],
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => _delete(context),
                  child: const Text('Delete account'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  static Future<void> _delete(BuildContext context) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete your account?', style: speedType(30)),
        content: const Text(
            'Your cars, coins, results and achievements are deleted at once. This cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete everything')),
          FilledButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep it')),
        ],
      ),
    );
    if (sure == true && context.mounted) {
      await attempt(context, Services.of(context).races.deleteAccount);
    }
  }

  /// A guest cannot sign in again, so this is the end of their garage.
  static Future<bool> _leaveGuest(BuildContext context) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Lose your progress?', style: speedType(30)),
          content: const Text(
              'You play as a guest. After signing out nobody can get back to these cars, coins and times. Create an account first to keep them.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Sign out anyway')),
            FilledButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Stay')),
          ],
        ),
      ) ??
      false;

  static Widget _fact(String label, String value) => Row(
        children: [
          Expanded(
              child: Text(label, style: const TextStyle(color: Palette.muted))),
          Text(value, style: speedType(24)),
        ],
      );
}

class _GuestCard extends StatelessWidget {
  const _GuestCard(this.reload);
  final Future<void> Function() reload;

  @override
  Widget build(BuildContext context) => Glass(
        lit: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            const Text(
                'You play as a guest, on this phone only. Create an account to keep your cars, coins and times.'),
            FilledButton(
              onPressed: () async {
                await Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                        builder: (_) => const AuthScreen(keepGuest: true)));
                await reload();
              },
              child: const FittedBox(child: Text('Keep my progress')),
            ),
          ],
        ),
      );
}

/// The racer's name on a plate like the ones the cars carry.
class _NumberPlate extends StatelessWidget {
  const _NumberPlate(this.name);
  final String name;

  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 340),
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: const Color(0xFF14151B),
            borderRadius: BorderRadius.circular(10),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x99000000),
                  blurRadius: 18,
                  offset: Offset(0, 8)),
            ],
          ),
          child: Container(
            height: 74,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFF4F3EE), Color(0xFFC9CAC8)],
              ),
            ),
            child: FittedBox(
              child: Text(name,
                  style: const TextStyle(
                      fontFamily: 'Barlow Condensed',
                      fontWeight: FontWeight.w600,
                      fontSize: 50,
                      letterSpacing: 2,
                      color: Color(0xFF14151B))),
            ),
          ),
        ),
      );
}
