import 'package:flutter/material.dart';

import '../core/services.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../friends/lobby_screen.dart';
import '../garage/garage_tab.dart';
import '../leaderboard/leaderboard_tab.dart';
import '../profile/profile_tab.dart';
import '../services/invites.dart';
import 'race_tab.dart';

/// The four main places, each in front of its own part of the city.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  /// Counts races opened from an invitation, after which the tab has to load again.
  int _invited = 0;

  @override
  void initState() {
    super.initState();
    Invites.pending.addListener(_accept);
    // One may have been opened before signing in.
    WidgetsBinding.instance.addPostFrameCallback((_) => _accept());
  }

  @override
  void dispose() {
    Invites.pending.removeListener(_accept);
    super.dispose();
  }

  /// Goes to the room of an invitation that was just opened.
  Future<void> _accept() async {
    final code = Invites.pending.value;
    if (code == null || !mounted) return;
    Invites.pending.value = null;
    // Already there: the host may well open their own link.
    if (LobbyScreen.here?.code == code) return;
    if (LobbyScreen.here?.racing ?? false) return;
    final backend = Services.of(context).backend;
    final navigator = Navigator.of(context)..popUntil((route) => route.isFirst);
    await navigator.push(MaterialPageRoute<void>(
        builder: (_) => LobbyScreen(enter: () => backend.joinLobby(code))));
    if (mounted) setState(() => _invited++);
  }

  static const _places = [
    (Icons.flag_rounded, 'Race', 'street', 0.0, RaceTab()),
    (Icons.garage_rounded, 'Garage', 'mall', 0.0, GarageTab()),
    (Icons.leaderboard_rounded, 'Times', 'city', 0.2, LeaderboardTab()),
    (Icons.person_rounded, 'Profile', 'homes', 0.5, ProfileTab()),
  ];

  @override
  Widget build(BuildContext context) {
    final (_, _, scene, dim, screen) = _places[_tab];
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 450),
            child: Scene(scene, key: ValueKey(scene), dim: dim),
          ),
          SafeArea(
            child: Row(
              children: [
                _rail(),
                // Rebuilt on every visit, so each tab shows current data.
                Expanded(
                    child: KeyedSubtree(
                        key: ValueKey((_tab, _invited)), child: screen)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _rail() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 0, 12),
        child: Glass(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 5),
          child: ValueListenableBuilder(
            valueListenable: glow,
            builder: (context, color, _) => SizedBox(
              width: 68,
              child: Column(
                children: [
                  for (final (i, (icon, label, _, _, _)) in _places.indexed)
                    Expanded(child: _stop(i, icon, label, color)),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _stop(int i, IconData icon, String label, Color color) => Semantics(
        selected: i == _tab,
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() => _tab = i),
          child: SizedBox.expand(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                spacing: 4,
                children: [
                  Icon(icon, color: i == _tab ? color : Palette.muted),
                  Text(label,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: i == _tab ? Palette.line : Palette.muted)),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    width: i == _tab ? 26 : 0,
                    height: 3,
                    decoration: ShapeDecoration(
                        shape: const Slant(lean: 1),
                        color: i == _tab ? color : Colors.transparent),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}
