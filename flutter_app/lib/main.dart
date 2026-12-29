import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/ui.dart';
import 'services/controls.dart';
import 'services/demo.dart';
import 'services/invites.dart';
import 'services/race_engine.dart';
import 'services/supabase_backend.dart';

/// The settings come from .env in the project folder, through `--dart-define-from-file`.
const _demo = bool.fromEnvironment('DEMO');
const _url = String.fromEnvironment('SUPABASE_URL');

/// Optional: an own web address for invitation links, without the code at the end.
const _inviteUrl = String.fromEnvironment('INVITE_URL');
const _key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(
      [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  daytime.value = (await Controls.load()).day;
  LicenseRegistry.addLicense(() async* {
    for (final (name, file) in [
      ('Godot Engine', 'godot'),
      ('Microsoft Rocketbox', 'rocketbox'),
      ('Barlow typeface', 'barlow'),
    ]) {
      yield LicenseEntryWithLineBreaks(
          [name], await rootBundle.loadString('assets/licences/$file.txt'));
    }
  });
  Invites.listen();
  if (_demo) {
    return runApp(RacingApp(
        backend:
            DemoBackend(), // Only Android contains the 3D game so far; elsewhere the race is simulated.
        engine: !kIsWeb && defaultTargetPlatform == TargetPlatform.android
            ? GodotRaceEngine()
            : DemoRaceEngine(),
        demo: true));
  }
  if (_url.isEmpty || _key.isEmpty) {
    return runApp(const MaterialApp(
      home: Scaffold(
        body: Center(
            child: Text(
                'Fill in SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY in .env, then build with tools/build_apk.sh.')),
      ),
    ));
  }
  // The publishable (anon) key is meant for clients; never put the service-role key here.
  await Supabase.initialize(url: _url, publishableKey: _key);
  runApp(RacingApp(
    backend: SupabaseBackend(Supabase.instance.client,
        url: _url, key: _key, inviteUrl: _inviteUrl),
    engine: GodotRaceEngine(),
  ));
}
