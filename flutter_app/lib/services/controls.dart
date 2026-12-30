import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// Ways to steer, named as the game knows them (see godot_game/view/pads.gd).
enum Steering {
  buttons('Buttons', 'Press the left or right side of the screen.'),
  swipe('Swipe', 'Slide your thumb left or right, as far as you want to turn.'),
  wheel('Wheel', 'Turn a steering wheel on the screen.'),
  tilt('Tilt', 'Turn the phone itself like a steering wheel.');

  const Steering(this.label, this.hint);
  final String label, hint;
}

/// How the introduction before a race and the award ceremony after it are shown. Neither changes the result.
enum Ceremony {
  always('Always show',
      'Before and after every race. The award ceremony can still be left early.'),
  skip('Show with skip button', 'Watch, or go on whenever you like.'),
  never('Skip automatically', 'Straight to the countdown and the results.');

  const Ceremony(this.label, this.hint);
  final String label, hint;
}

/// How the player drives, and what the race looks and sounds like. Kept on this device.
class Controls {
  const Controls({
    this.steering = Steering.wheel,
    this.sensitivity = 1,
    this.autoGas = false,
    this.assist = true,
    this.cheerName = true,
    this.day = true,
    this.ceremony = Ceremony.skip,
  });

  final Steering steering;

  /// 0.6 (calm) to 1.6 (quick).
  final double sensitivity;
  final bool autoGas, assist;

  /// Whether some of the crowd call the racer by name and hold up signs with it.
  final bool cheerName;

  /// Race by day, or on a rainy night.
  final bool day;

  final Ceremony ceremony;

  Controls copyWith(
          {Steering? steering,
          double? sensitivity,
          bool? autoGas,
          bool? assist,
          bool? cheerName,
          bool? day,
          Ceremony? ceremony}) =>
      Controls(
        steering: steering ?? this.steering,
        sensitivity: sensitivity ?? this.sensitivity,
        autoGas: autoGas ?? this.autoGas,
        assist: assist ?? this.assist,
        cheerName: cheerName ?? this.cheerName,
        day: day ?? this.day,
        ceremony: ceremony ?? this.ceremony,
      );

  Json toJson() => {
        'steering': steering.name,
        'sensitivity': sensitivity,
        'autoGas': autoGas,
        'assist': assist,
        'cheerName': cheerName,
        'scene': day ? 'day' : 'night',
        'ceremony': ceremony.name,
      };

  static Future<Controls> load() async {
    final p = await SharedPreferences.getInstance();
    return Controls(
      steering: Steering.values.asNameMap()[p.getString('steering')] ??
          Steering.wheel,
      sensitivity: p.getDouble('steering_sensitivity') ?? 1,
      autoGas: p.getBool('auto_gas') ?? false,
      assist: p.getBool('steering_assist') ?? true,
      cheerName: p.getBool('cheer_name') ?? true,
      day: p.getBool('race_by_day') ?? true,
      ceremony:
          Ceremony.values.asNameMap()[p.getString('ceremony')] ?? Ceremony.skip,
    );
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('steering', steering.name);
    await p.setDouble('steering_sensitivity', sensitivity);
    await p.setBool('auto_gas', autoGas);
    await p.setBool('steering_assist', assist);
    await p.setBool('cheer_name', cheerName);
    await p.setBool('race_by_day', day);
    await p.setString('ceremony', ceremony.name);
  }
}
