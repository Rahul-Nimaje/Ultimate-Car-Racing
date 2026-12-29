import 'package:flutter/widgets.dart';

import '../services/game_backend.dart';
import '../services/race_service.dart';

/// Makes the backend and race flow available to every screen.
class Services extends InheritedWidget {
  const Services({
    super.key,
    required this.backend,
    required this.races,
    required super.child,
  });

  final GameBackend backend;
  final RaceService races;

  static Services of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<Services>()!;

  @override
  bool updateShouldNotify(Services old) => false;
}
