import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/controls.dart';
import '../services/models.dart';
import '../services/tracks.dart';
import 'theme.dart';

/// The selected car's paint, bright enough to use as light. Colours the whole interface.
final glow = ValueNotifier<Color>(const Color(0xFFFF4A5F));

void glowLike(Garage garage) {
  final hex = garage.ownedById(garage.player.selectedCarId)?.paintHex;
  if (hex != null) glow.value = lightOf(hex);
}

Color lightOf(String paintHex) {
  final c = HSLColor.fromColor(paintColor(paintHex));
  return c.withLightness(math.max(c.lightness, 0.62)).toColor();
}

/// Whether races are held by day. The pictures behind the screens follow it.
final daytime = ValueNotifier<bool>(true);

/// The map to race on and to show times of.
final chosenMap = ValueNotifier<String>(trackNames.keys.first);

/// The chosen one of [races], or the first when that is not on offer.
RaceInfo? chosenOf(List<RaceInfo> races) =>
    races.where((r) => r.id == chosenMap.value).firstOrNull ??
    races.firstOrNull;

/// A picture of the game world behind a screen, darkened where text sits.
class Scene extends StatelessWidget {
  const Scene(this.name,
      {super.key, this.child, this.focus = Alignment.center, this.dim = 0});
  final String name;
  final Widget? child;
  final Alignment focus;

  /// Extra darkness, 0..1, for screens that are mostly text.
  final double dim;

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(child: _picture()),
          if (child != null) child!,
        ],
      );

  Widget _picture() => Stack(
        fit: StackFit.expand,
        children: [
          ValueListenableBuilder(
            valueListenable: daytime,
            builder: (context, day, _) => AnimatedSwitcher(
              duration: const Duration(milliseconds: 500),
              child: Stack(
                key: ValueKey(day),
                fit: StackFit.expand,
                children: [
                  Image.asset(
                      'assets/scenes/${day ? 'day' : 'night'}/$name.webp',
                      fit: BoxFit.cover,
                      alignment: focus,
                      gaplessPlayback: true,
                      excludeFromSemantics: true),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0, 0.3, 0.6, 1],
                        colors: [
                          // A bright sky needs more shade behind white lettering.
                          for (final a in day
                              ? const [0.62, 0.20, 0.08, 0.60]
                              : const [0.55, 0.10, 0.08, 0.78])
                            Palette.night.withValues(alpha: math.max(a, dim)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
}

/// Two columns side by side, each scrolling by itself when it does not fit.
class Panes extends StatelessWidget {
  const Panes(
      {super.key,
      required this.left,
      required this.right,
      this.leftShare = 50,
      this.padding = const EdgeInsets.fromLTRB(18, 0, 18, 14)});
  final Widget left, right;

  /// Percentage of the width.
  final int leftShare;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
              flex: leftShare,
              child: _side(left, padding.copyWith(right: padding.right / 2))),
          Expanded(
              flex: 100 - leftShare,
              child: _side(right, padding.copyWith(left: padding.left / 2))),
        ],
      );

  static Widget _side(Widget child, EdgeInsets padding) => LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: padding,
          child: ConstrainedBox(
            constraints: BoxConstraints(
                minHeight: math.max(0, box.maxHeight - padding.vertical)),
            child: Center(child: child),
          ),
        ),
      );
}

/// Day or night, for the next race. Kept on this device.
class LookChoice extends StatelessWidget {
  const LookChoice({super.key, this.onChanged});

  /// Called instead of saving the choice.
  final void Function(bool day)? onChanged;

  Future<void> _pick(bool day) async {
    if (onChanged != null) return onChanged!(day);
    daytime.value = day;
    await (await Controls.load()).copyWith(day: day).save();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: daytime,
        builder: (context, now, _) => Row(
          children: [
            for (final (day, label, icon) in const [
              (true, 'Day', Icons.wb_sunny_rounded),
              (false, 'Night', Icons.nightlight_round),
            ])
              Expanded(
                child: Semantics(
                  button: true,
                  selected: day == now,
                  child: InkWell(
                    customBorder: const Slant(),
                    onTap: () => _pick(day),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      constraints: const BoxConstraints(minHeight: 48),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: ShapeDecoration(
                        color: day == now
                            ? Palette.line
                            : Palette.night.withValues(alpha: 0.6),
                        shape: const Slant(),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          spacing: 8,
                          children: [
                            Icon(icon,
                                size: 20,
                                color:
                                    day == now ? Palette.night : Palette.muted),
                            Text(label,
                                style: speedType(22,
                                    color: day == now
                                        ? Palette.night
                                        : Palette.muted)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
}

/// Smoked glass, like a car's side window. Tinted rather than blurred: blurring what is behind it on
/// every frame made the app stutter on phones.
class Glass extends StatelessWidget {
  const Glass(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(18),
      this.lit = false});
  final Widget child;
  final EdgeInsets padding;

  /// Outlines the panel in the car's colour.
  final bool lit;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(14);
    return ValueListenableBuilder(
      valueListenable: glow,
      builder: (context, color, child) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(
              color: lit ? color : Palette.line.withValues(alpha: 0.12),
              width: lit ? 1.5 : 1),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Palette.steel.withValues(alpha: 0.86),
              Palette.night.withValues(alpha: 0.88),
            ],
          ),
        ),
        child: child,
      ),
      child: Material(
          type: MaterialType.transparency,
          child: Padding(padding: padding, child: child)),
    );
  }
}

class Coins extends StatelessWidget {
  const Coins(this.amount, {super.key});
  final int amount;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 7,
        children: [
          Container(
            width: 15,
            height: 15,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: SweepGradient(colors: [
                Color(0xFFFFD98A),
                Palette.sodium,
                Color(0xFFB36B00),
                Color(0xFFFFD98A),
              ]),
            ),
          ),
          Text('$amount coins',
              style: speedType(22, color: Palette.sodium)
                  .copyWith(fontStyle: FontStyle.italic)),
        ],
      );
}

/// A measured value as a bar on a common scale. The part won by upgrades is amber.
class StatBar extends StatelessWidget {
  const StatBar(
      {super.key,
      required this.label,
      required this.value,
      required this.stock,
      required this.most,
      required this.unit,
      this.digits = 0});
  final String label, unit;
  final double value, stock, most;
  final int digits;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          spacing: 5,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                    child: Text(label,
                        style: const TextStyle(color: Palette.muted))),
                if (value > stock)
                  Text('+${((value / stock - 1) * 100).toStringAsFixed(0)}%   ',
                      style: const TextStyle(color: Palette.sodium)),
                Text('${value.toStringAsFixed(digits)} $unit',
                    style: speedType(20)),
              ],
            ),
            ValueListenableBuilder(
              valueListenable: glow,
              builder: (context, color, _) => TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: value / most),
                duration: const Duration(milliseconds: 700),
                curve: Curves.easeOutCubic,
                builder: (context, now, _) => CustomPaint(
                  size: const Size(double.infinity, 9),
                  painter: _Segments(now, stock / most, color),
                ),
              ),
            ),
          ],
        ),
      );
}

/// Leaning segments, like the shift lights on the dashboard.
class _Segments extends CustomPainter {
  _Segments(this.now, this.stock, this.color);
  final double now, stock;
  final Color color;
  static const count = 28;

  @override
  void paint(Canvas canvas, Size size) {
    final step = size.width / count;
    for (var i = 0; i < count; i++) {
      final share = (i + 0.5) / count;
      final x = i * step;
      canvas.drawPath(
        Path()
          ..moveTo(x + 3, 0)
          ..lineTo(x + step, 0)
          ..lineTo(x + step - 3, size.height)
          ..lineTo(x, size.height)
          ..close(),
        Paint()
          ..color = share > now
              ? Palette.line.withValues(alpha: 0.13)
              : share > stock
                  ? Palette.sodium
                  : Color.lerp(color.withValues(alpha: 0.55), color,
                      share / math.max(now, 0.01))!,
      );
    }
  }

  @override
  bool shouldRepaint(_Segments old) =>
      old.now != now || old.stock != stock || old.color != color;
}

/// Outline of the circuit with a light lapping it. The shape is LAYOUT in
/// godot_game/core/track.gd: straights in metres, and 90 degree corners as (radius, side).
class TrackMap extends StatefulWidget {
  const TrackMap(this.map, {super.key, this.stroke = 4});

  /// Race id.
  final String map;
  final double stroke;

  @override
  State<TrackMap> createState() => _TrackMapState();
}

class _TrackMapState extends State<TrackMap>
    with SingleTickerProviderStateMixin {
  late final _lap =
      AnimationController(vsync: this, duration: const Duration(seconds: 9));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Stands still for people who turned animations off.
    if (MediaQuery.disableAnimationsOf(context)) {
      _lap.value = 0.12;
    } else if (!_lap.isAnimating) {
      _lap.repeat();
    }
  }

  @override
  void dispose() {
    _lap.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: ValueListenableBuilder(
          valueListenable: glow,
          builder: (context, color, _) => CustomPaint(
              painter: _TrackPainter(widget.map, _lap, color, widget.stroke),
              size: Size.infinite),
        ),
      );
}

class _TrackPainter extends CustomPainter {
  _TrackPainter(this.map, this.lap, this.color, this.stroke)
      : super(repaint: lap);
  final String map;

  /// Where the light is, or null for the shape alone.
  final Animation<double>? lap;
  final Color color;
  final double stroke;

  static final _shapes = <String, Path>{};

  static Path _shapeOf(List<(double, double, double)> layout) {
    final path = Path()..moveTo(0, 0);
    var at = Offset.zero;
    var heading = 0.0;
    for (final (straight, radius, turn) in layout) {
      at += Offset.fromDirection(heading, straight);
      path.lineTo(at.dx, at.dy);
      if (turn == 0) continue;
      final inwards = turn.sign * math.pi / 2;
      final middle = at + Offset.fromDirection(heading + inwards, radius);
      heading += turn * math.pi / 2;
      at = middle - Offset.fromDirection(heading + inwards, radius);
      path.arcToPoint(at, radius: Radius.circular(radius), clockwise: turn > 0);
    }
    return path..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final shape = _shapes[map] ??=
        _shapeOf(trackLayouts[map] ?? trackLayouts.values.first);
    final bounds = shape.getBounds();
    final zoom = math.min((size.width - stroke * 3) / bounds.width,
        (size.height - stroke * 3) / bounds.height);
    final fit = Matrix4.identity()
      ..setEntry(0, 0, zoom)
      ..setEntry(1, 1, zoom)
      ..setEntry(0, 3, size.width / 2 - bounds.center.dx * zoom)
      ..setEntry(1, 3, size.height / 2 - bounds.center.dy * zoom);
    final path = shape.transform(fit.storage);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke;
    canvas.drawPath(
        path,
        pen
          ..color = lap == null ? color : Palette.line.withValues(alpha: 0.30));
    final lit = lap;
    if (lit == null) return;

    final metric = path.computeMetrics().first;
    final head = lit.value * metric.length;
    const pieces = 14;
    final tail = metric.length * 0.22 / pieces;
    for (var i = 0; i < pieces; i++) {
      final from = (head - (pieces - i) * tail) % metric.length;
      canvas.drawPath(
          metric.extractPath(from, from + tail + 0.5),
          pen
            ..strokeWidth = stroke * 1.25
            ..color = color.withValues(alpha: (i + 1) / pieces));
    }
    final spot = metric.getTangentForOffset(head)!.position;
    canvas.drawCircle(
        spot,
        stroke * 2.4,
        Paint()
          ..color = color.withValues(alpha: 0.55)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, stroke * 1.4));
    canvas.drawCircle(spot, stroke * 0.9, Paint()..color = Palette.line);
  }

  @override
  bool shouldRepaint(_TrackPainter old) =>
      old.map != map || old.color != color || old.stroke != stroke;
}

/// All maps as small shapes to choose from.
class MapChoice extends StatelessWidget {
  const MapChoice(this.races, {super.key});
  final List<RaceInfo> races;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: chosenMap,
        builder: (context, _, __) {
          final now = chosenOf(races)?.id;
          return Row(
            children: [
              for (final race in races)
                Expanded(
                  child: Tooltip(
                    message: race.name,
                    child: Semantics(
                      button: true,
                      selected: race.id == now,
                      child: InkWell(
                        customBorder: const Slant(),
                        onTap: () => chosenMap.value = race.id,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          height: 48,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 5),
                          decoration: ShapeDecoration(
                            color: race.id == now
                                ? Palette.line
                                : Palette.night.withValues(alpha: 0.6),
                            shape: const Slant(),
                          ),
                          child: CustomPaint(
                            size: Size.infinite,
                            painter: _TrackPainter(
                                race.id,
                                null,
                                race.id == now ? Palette.night : Palette.muted,
                                2.5),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      );
}

/// Level number inside a ring that fills towards the next level.
class LevelRing extends StatelessWidget {
  const LevelRing(this.level, this.progress, {super.key, this.size = 46});
  final int level;
  final double progress, size;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Level $level',
        excludeSemantics: true,
        child: SizedBox.square(
          dimension: size,
          child: Stack(
            fit: StackFit.expand,
            alignment: Alignment.center,
            children: [
              ValueListenableBuilder(
                valueListenable: glow,
                builder: (context, color, _) => CircularProgressIndicator(
                  value: progress,
                  strokeWidth: size * 0.075,
                  color: color,
                  backgroundColor: Palette.line.withValues(alpha: 0.18),
                ),
              ),
              Center(child: Text('$level', style: speedType(size * 0.5))),
            ],
          ),
        ),
      );
}

/// Screen heading on tabs and pushed pages.
class Heading extends StatelessWidget {
  const Heading(this.text, {super.key, this.trailing, this.back = false});
  final String text;

  /// Starts with a button that closes the screen.
  final bool back;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          if (back) const BackButton(),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(text, style: speedType(40)),
            ),
          ),
          const SizedBox(width: 12),
          if (trailing != null) trailing!,
        ],
      );
}
