import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import '../core/ui.dart';
import '../services/credits.dart';

/// Whom players can write to; from .env. Shown only when it is filled in.
const _supportEmail = String.fromEnvironment('SUPPORT_EMAIL');

Future<void> openLicences(BuildContext context) => Navigator.push(
    context, MaterialPageRoute<void>(builder: (_) => const LicencesScreen()));

Future<void> openPrivacy(BuildContext context) => Navigator.push(
    context, MaterialPageRoute<void>(builder: (_) => const PrivacyScreen()));

/// A page that shows a text from the assets.
class _TextPage extends StatelessWidget {
  const _TextPage(this.title, this.file, this.content);
  final String title, file;
  final List<Widget> Function(String text) content;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Scene(
          'street',
          dim: 0.5,
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 10, 18, 4),
                  child: Heading(title, back: true),
                ),
                Expanded(
                  child: FutureBuilder<String>(
                    future: rootBundle.loadString(file),
                    builder: (context, text) => text.hasData
                        ? ListView(
                            padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
                            children: content(text.data!),
                          )
                        : const SizedBox(),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

/// Who made what in the game, and under which terms.
class LicencesScreen extends StatelessWidget {
  const LicencesScreen({super.key});

  @override
  Widget build(BuildContext context) => _TextPage(
      'Licences',
      'assets/licences/credits.md',
      (text) => [
            const Text(
              'SHIFTLINE is made with the work of these people. Thank you!',
              style: TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                onPressed: () => showLicensePage(
                    context: context, applicationName: 'SHIFTLINE'),
                child: const Text('All licence texts'),
              ),
            ),
            const SizedBox(height: 12),
            for (final credit in parseCredits(text))
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Glass(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Text(credit.name, style: speedType(22)),
                      Text('${credit.author}. ${credit.licence}.'),
                      if (credit.changes != 'None')
                        Text('Changes: ${credit.changes}.',
                            style: const TextStyle(color: Palette.muted)),
                      SelectableText(credit.links.join('\n'),
                          style: const TextStyle(
                              color: Palette.muted, fontSize: 12)),
                    ],
                  ),
                ),
              ),
          ]);
}

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) => _TextPage(
      'Privacy',
      'assets/legal/privacy.txt',
      (text) => [
            Glass(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 14,
                children: [
                  for (final part in text.trim().split('\n\n'))
                    _part(part.split('\n')),
                  if (_supportEmail.isNotEmpty)
                    _part(['Questions', 'Write to $_supportEmail.']),
                ],
              ),
            ),
          ]);

  /// The first line is the heading.
  static Widget _part(List<String> lines) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Text(lines.first, style: speedType(24)),
          for (final line in lines.skip(1)) Text(line),
        ],
      );
}
