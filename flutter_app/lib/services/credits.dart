/// Something in the game that somebody else made.
class Credit {
  const Credit(this.name, this.author, this.licence, this.changes, this.links);
  final String name, author, licence, changes;

  /// Where it comes from, and the licence if that has an address.
  final List<String> links;
}

final _link = RegExp(r'\[([^\]]+)\]\(([^)]+)\)');

/// Reads the table in assets/licences/credits.md: asset, author, licence, changes.
List<Credit> parseCredits(String markdown) => [
      for (final line in markdown.split('\n'))
        if (line.startsWith('| ') &&
            !line.startsWith('| ---') &&
            !line.startsWith('| Asset |'))
          _row(line),
    ];

Credit _row(String line) {
  final cells = line.split('|').map((c) => c.trim()).toList();
  final [name, author, licence, changes] = [
    for (final cell in cells.sublist(1, 5))
      cell.replaceAllMapped(_link, (m) => m[1]!).replaceAll('`', ''),
  ];
  return Credit(name, author, licence, changes, [
    for (final m in _link.allMatches(line)) m[2]!,
  ]);
}
