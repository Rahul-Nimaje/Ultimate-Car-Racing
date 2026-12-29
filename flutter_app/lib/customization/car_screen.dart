import 'package:flutter/material.dart';

import '../core/loader.dart';
import '../core/services.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../garage/car_art.dart';
import '../garage/garage_tab.dart';
import '../services/models.dart';

const paints = {
  'Signal red': '#D7263D',
  'Sodium amber': '#FFB020',
  'Harbor blue': '#1C6DD0',
  'Pine green': '#1E7A4C',
  'Chalk white': '#E9E7E1',
  'Gunmetal': '#4B515C',
};

class CarScreen extends StatelessWidget {
  const CarScreen({super.key, required this.ownedCarId});
  final String ownedCarId;

  @override
  Widget build(BuildContext context) {
    final backend = Services.of(context).backend;
    return Scaffold(
      body: Scene(
        'mall',
        dim: 0.12,
        child: SafeArea(
          child: Loader<Garage>(
            load: backend.garage,
            builder: (context, garage, reload) {
              final owned = garage.ownedById(ownedCarId)!;
              final car = garage.carOf(owned);
              final selected = garage.player.selectedCarId == owned.id;
              Future<void> act(Future<void> Function() run) async {
                await attempt(context, run);
                await reload();
              }

              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 10, 18, 4),
                    child: Heading(car.name,
                        back: true, trailing: Coins(garage.player.coins)),
                  ),
                  Expanded(
                    child: Panes(
                      left: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 12,
                        children: [
                          Stack(
                            alignment: Alignment.bottomCenter,
                            children: [
                              CarOnRoad(paintHex: owned.paintHex),
                              ViewIn3D(car: car, paintHex: owned.paintHex),
                            ],
                          ),
                          _Paints(
                            current: owned.paintHex,
                            onPick: (hex) {
                              if (selected) glow.value = lightOf(hex);
                              act(() => backend.setPaint(owned.id, hex));
                            },
                          ),
                          FilledButton(
                            onPressed: selected
                                ? null
                                : () => act(() => backend.selectCar(owned.id)),
                            child: Text(selected
                                ? 'Selected for racing'
                                : 'Race this car'),
                          ),
                        ],
                      ),
                      right: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Glass(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 18, vertical: 12),
                            child: CarStatBars(
                                garage: garage, car: car, owned: owned),
                          ),
                          const SizedBox(height: 18),
                          Text('Upgrades', style: speedType(30)),
                          const SizedBox(height: 10),
                          Glass(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 18, vertical: 8),
                            child: Column(
                              children: [
                                for (final slot in {
                                  for (final u in garage.upgrades) u.slot
                                })
                                  _UpgradeRow(
                                    slot: slot,
                                    levels: garage.upgrades
                                        .where((u) => u.slot == slot)
                                        .toList(),
                                    fitted: owned.upgradeIds,
                                    coins: garage.player.coins,
                                    onBuy: (u) => act(() =>
                                        backend.buyUpgrade(owned.id, u.id)),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Lacquered sample chips, as on a paint maker's fan.
class _Paints extends StatelessWidget {
  const _Paints({required this.current, required this.onPick});
  final String current;
  final void Function(String hex) onPick;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          for (final MapEntry(key: name, value: hex) in paints.entries)
            Expanded(
              child: Tooltip(
                message: name,
                child: Semantics(
                  button: true,
                  selected: hex == current,
                  child: InkWell(
                    customBorder: const Slant(),
                    onTap: () => onPick(hex),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      height: 54,
                      margin: EdgeInsets.only(
                          top: hex == current ? 0 : 8,
                          bottom: hex == current ? 8 : 0),
                      decoration: ShapeDecoration(
                        shape: Slant(
                          side: hex == current
                              ? const BorderSide(color: Palette.line, width: 3)
                              : BorderSide.none,
                        ),
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          stops: const [0, 0.42, 0.44, 1],
                          colors: [
                            Color.lerp(paintColor(hex), Colors.white, 0.55)!,
                            Color.lerp(paintColor(hex), Colors.white, 0.16)!,
                            paintColor(hex),
                            Color.lerp(paintColor(hex), Colors.black, 0.45)!,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
}

class _UpgradeRow extends StatelessWidget {
  const _UpgradeRow({
    required this.slot,
    required this.levels,
    required this.fitted,
    required this.coins,
    required this.onBuy,
  });
  final String slot;
  final List<Upgrade> levels;
  final Set<String> fitted;
  final int coins;
  final void Function(Upgrade) onBuy;

  static const _icons = {
    'engine': Icons.bolt_rounded,
    'brakes': Icons.album_rounded,
    'suspension': Icons.height_rounded,
    'tyres': Icons.trip_origin_rounded,
    'tires': Icons.trip_origin_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final next = levels.where((u) => !fitted.contains(u.id)).firstOrNull;
    final level = levels.where((u) => fitted.contains(u.id)).length;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        spacing: 14,
        children: [
          Icon(_icons[slot] ?? Icons.build_rounded, color: Palette.muted),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 5,
              children: [
                Text('${slot[0].toUpperCase()}${slot.substring(1)}',
                    style: speedType(22)),
                Text(level == 0 ? 'Stock' : 'Level $level of ${levels.length}',
                    style: const TextStyle(fontSize: 13, color: Palette.muted)),
                Row(
                  spacing: 2,
                  children: [
                    for (var i = 0; i < levels.length; i++)
                      Container(
                        width: 26,
                        height: 6,
                        decoration: ShapeDecoration(
                          shape: const Slant(lean: 0.8),
                          color: i < level
                              ? Palette.sodium
                              : Palette.line.withValues(alpha: 0.18),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (next == null)
            const Text('Fully upgraded',
                style: TextStyle(color: Palette.sodium))
          else
            OutlinedButton(
              onPressed: coins >= next.price ? () => onBuy(next) : null,
              child: Text('Fit for ${next.price}'),
            ),
        ],
      ),
    );
  }
}
