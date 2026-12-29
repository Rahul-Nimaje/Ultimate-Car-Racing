import 'package:flutter/material.dart';

import '../core/services.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../services/invites.dart';
import '../services/models.dart';
import 'lobby_screen.dart';

/// Create a race for friends, or join one.
class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key, required this.race});
  final RaceInfo race;

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  int _players = 4;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _enter(Future<Lobby> Function() enter) => Navigator.push(context,
      MaterialPageRoute<void>(builder: (_) => LobbyScreen(enter: enter)));

  void _join() {
    if (!_form.currentState!.validate()) return;
    final code = Invites.codeIn(_code.text)!;
    final backend = Services.of(context).backend;
    _enter(() => backend.joinLobby(code));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Scene(
          'street',
          dim: 0.5,
          child: SafeArea(
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(8, 10, 18, 4),
                  child: Heading('Race friends', back: true),
                ),
                Expanded(child: Panes(left: _create(), right: _joinOne())),
              ],
            ),
          ),
        ),
      );

  Widget _create() => Glass(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            Text('Invite friends', style: speedType(30)),
            Text(
                'You get a link to send. Everyone who opens it joins ${widget.race.name}.',
                style: const TextStyle(color: Palette.muted)),
            const Text('Players at most'),
            SegmentedButton<int>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                selectedBackgroundColor: Palette.sodium,
                selectedForegroundColor: Colors.black,
              ),
              segments: [
                for (final n in const [2, 3, 4])
                  ButtonSegment(value: n, label: Text('$n')),
              ],
              selected: {_players},
              onSelectionChanged: (s) => setState(() => _players = s.single),
            ),
            FilledButton(
              onPressed: () {
                final backend = Services.of(context).backend;
                _enter(() => backend.createLobby(widget.race.id, _players));
              },
              child: const Text('Create race'),
            ),
          ],
        ),
      );

  Widget _joinOne() => Glass(
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              Text('Join a friend', style: speedType(30)),
              const Text('Open their link, or paste it here.',
                  style: TextStyle(color: Palette.muted)),
              TextFormField(
                controller: _code,
                autocorrect: false,
                decoration: const InputDecoration(labelText: 'Link or code'),
                validator: (v) => Invites.codeIn(v ?? '') == null
                    ? 'This is not a race link or code'
                    : null,
                onFieldSubmitted: (_) => _join(),
              ),
              FilledButton(onPressed: _join, child: const Text('Join race')),
            ],
          ),
        ),
      );
}
