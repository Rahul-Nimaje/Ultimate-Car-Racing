import 'package:flutter/material.dart';

import 'auth/auth_screen.dart';
import 'core/services.dart';
import 'core/theme.dart';
import 'home/home_screen.dart';
import 'services/game_backend.dart';
import 'services/race_engine.dart';
import 'services/race_service.dart';

class RacingApp extends StatelessWidget {
  const RacingApp(
      {super.key,
      required this.backend,
      required this.engine,
      this.demo = false});
  final GameBackend backend;
  final RaceEngine engine;
  final bool demo;

  @override
  Widget build(BuildContext context) => Services(
        backend: backend,
        races: RaceService(backend, engine),
        child: MaterialApp(
          title: 'Ultimate Street Racing',
          theme: buildTheme(),
          debugShowCheckedModeBanner: false,
          builder: (context, child) => demo
              ? Banner(
                  message: 'DEMO',
                  location: BannerLocation.bottomEnd,
                  child: child)
              : child!,
          home: StreamBuilder<String?>(
            stream: backend.userChanges,
            initialData: backend.userId,
            builder: (context, user) => user.data == null
                ? const AuthScreen()
                : HomeScreen(key: ValueKey(user.data)),
          ),
        ),
      );
}
