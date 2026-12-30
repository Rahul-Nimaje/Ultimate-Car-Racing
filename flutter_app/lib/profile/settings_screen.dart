import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/ui.dart';
import '../services/controls.dart';

Future<void> openSettings(BuildContext context) => Navigator.push(
    context, MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));

/// How the car is driven, and how the race looks and sounds. Every change is kept at once.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Controls? _now;

  @override
  void initState() {
    super.initState();
    Controls.load().then((c) {
      if (mounted) setState(() => _now = c);
    });
  }

  void _set(Controls next) {
    setState(() => _now = next);
    daytime.value = next.day;
    next.save();
  }

  @override
  Widget build(BuildContext context) {
    final now = _now;
    return Scaffold(
      body: Scene(
        'street',
        dim: 0.5,
        child: SafeArea(
          child: now == null
              ? const SizedBox()
              : Column(
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(8, 10, 18, 4),
                      child: Heading('Settings', back: true),
                    ),
                    Expanded(
                      child: Panes(
                        left: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 10,
                          children: [
                            Text('Steering', style: speedType(28)),
                            for (final way in Steering.values)
                              _choice(way, now),
                            const Text(
                              'You can also change this during a race, from the pause menu.',
                              style: TextStyle(color: Palette.muted),
                            ),
                          ],
                        ),
                        right: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 10,
                          children: [
                            Text('Race by', style: speedType(28)),
                            LookChoice(
                                onChanged: (day) =>
                                    _set(now.copyWith(day: day))),
                            const Text(
                              'Day is bright and nearly dry. Night has rain, neon signs and a wet road.',
                              style: TextStyle(color: Palette.muted),
                            ),
                            Glass(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Column(
                                children: [
                                  SwitchListTile(
                                    title: Text('Crowd cheers your name',
                                        style: speedType(24)),
                                    subtitle: const Text(
                                        'Some fans call you by name and hold up signs with it.'),
                                    value: now.cheerName,
                                    onChanged: (v) =>
                                        _set(now.copyWith(cheerName: v)),
                                  ),
                                  SwitchListTile(
                                    title: Text('Steering help',
                                        style: speedType(24)),
                                    subtitle: const Text(
                                        'Slows down for bends and keeps the car on the road.'),
                                    value: now.assist,
                                    onChanged: (v) =>
                                        _set(now.copyWith(assist: v)),
                                  ),
                                  SwitchListTile(
                                    title: Text('Automatic gas',
                                        style: speedType(24)),
                                    subtitle: const Text(
                                        'The car speeds up by itself. You steer and brake.'),
                                    value: now.autoGas,
                                    onChanged: (v) =>
                                        _set(now.copyWith(autoGas: v)),
                                  ),
                                ],
                              ),
                            ),
                            Glass(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: RadioGroup<Ceremony>(
                                groupValue: now.ceremony,
                                onChanged: (v) =>
                                    _set(now.copyWith(ceremony: v)),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                          16, 8, 16, 4),
                                      child: Text('Ceremonies',
                                          style: speedType(24)),
                                    ),
                                    for (final way in Ceremony.values)
                                      RadioListTile<Ceremony>(
                                        value: way,
                                        title: Text(way.label),
                                        subtitle: Text(way.hint),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            Glass(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Sensitivity', style: speedType(24)),
                                  Slider(
                                    value: now.sensitivity.clamp(0.6, 1.6),
                                    min: 0.6,
                                    max: 1.6,
                                    divisions: 10,
                                    semanticFormatterCallback: (v) =>
                                        '${(v * 100).round()} percent',
                                    onChanged: (v) =>
                                        _set(now.copyWith(sensitivity: v)),
                                  ),
                                  const Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text('Calm',
                                          style:
                                              TextStyle(color: Palette.muted)),
                                      Text('Quick',
                                          style:
                                              TextStyle(color: Palette.muted)),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _choice(Steering way, Controls now) {
    final chosen = way == now.steering;
    return Semantics(
      selected: chosen,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _set(now.copyWith(steering: way)),
        child: Glass(
          lit: chosen,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            spacing: 16,
            children: [
              ValueListenableBuilder(
                valueListenable: glow,
                builder: (context, color, _) => way == Steering.wheel
                    ? Image.asset('assets/ui/wheel.webp',
                        width: 40, height: 40, excludeFromSemantics: true)
                    : SizedBox(
                        width: 40,
                        child: Icon(
                          switch (way) {
                            Steering.buttons => Icons.gamepad_rounded,
                            Steering.swipe => Icons.swipe_rounded,
                            _ => Icons.screen_rotation_rounded,
                          },
                          size: 32,
                          color: chosen ? color : Palette.muted,
                        ),
                      ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text(way.label, style: speedType(26)),
                    Text(way.hint,
                        style: const TextStyle(color: Palette.muted)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
