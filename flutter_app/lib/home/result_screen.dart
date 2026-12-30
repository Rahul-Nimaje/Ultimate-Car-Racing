import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/ui.dart';
import '../services/race_service.dart';

/// Title, time and explanation of a race.
(String, int?, String) describeReport(RaceReport report) => switch (report) {
      RaceAbandoned() => (
          'Race abandoned',
          null,
          'Finish every lap to earn a reward.'
        ),
      RaceQueued(:final totalMs) => (
          'Finished',
          totalMs,
          'We could not reach the server. Your result is saved on this device and will be sent when you are back online.',
        ),
      RaceScored(:final totalMs, :final outcome) when outcome.accepted => (
          'Finished',
          totalMs,
          [
            'You earned ${outcome.coins} coins and ${outcome.xp} XP.',
            for (final name in outcome.achievements) 'New achievement: $name.',
          ].join('\n'),
        ),
      RaceScored(:final totalMs, :final outcome) => (
          'Result not counted',
          totalMs,
          'The server could not verify this race (${outcome.reason}).',
        ),
    };

class ResultScreen extends StatelessWidget {
  const ResultScreen({super.key, required this.report, required this.map});
  final RaceReport report;

  /// Race id.
  final String map;

  @override
  Widget build(BuildContext context) {
    final (title, time, detail) = describeReport(report);
    return Scaffold(
      body: Scene(
        'finish',
        child: SafeArea(
          child: Panes(
            leftShare: 56,
            padding: const EdgeInsets.all(24),
            left: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: speedType(44)),
                if (time != null)
                  // The clock runs up to the final time once.
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 1100),
                    curve: Curves.easeOutCubic,
                    builder: (context, t, _) => FittedBox(
                      child: Text(formatRaceTime((time * t).round()),
                          style: speedType(150, color: Palette.sodium)),
                    ),
                  ),
              ],
            ),
            right: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 18,
              children: [
                Glass(
                  lit: true,
                  child: Row(
                    spacing: 16,
                    children: [
                      SizedBox(width: 84, height: 62, child: TrackMap(map)),
                      Expanded(
                          child: Text(detail,
                              style: const TextStyle(fontSize: 17))),
                    ],
                  ),
                ),
                FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Continue')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
