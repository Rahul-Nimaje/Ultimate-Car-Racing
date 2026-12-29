import 'package:flutter/material.dart';

import '../core/loader.dart';
import '../core/services.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../customization/car_screen.dart';
import '../services/models.dart';
import 'car_art.dart';

/// The collection and the shop, one car at a time: owned cars open for tuning, others can be bought.
class GarageTab extends StatefulWidget {
  const GarageTab({super.key});

  @override
  State<GarageTab> createState() => _GarageTabState();
}

class _GarageTabState extends State<GarageTab> {
  final _pages = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<Garage> _load() async {
    final garage = await Services.of(context).backend.garage();
    glowLike(garage);
    return garage;
  }

  @override
  Widget build(BuildContext context) => Loader<Garage>(
        load: _load,
        builder: (context, garage, reload) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 4),
              child: Heading(
                'Garage',
                trailing: Row(
                  children: [
                    for (final (i, car) in garage.cars.indexed)
                      IconButton(
                        tooltip: 'Show ${car.name}',
                        onPressed: () => _pages.animateToPage(i,
                            duration: const Duration(milliseconds: 350),
                            curve: Curves.easeOutCubic),
                        icon: AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          width: i == _page ? 34 : 16,
                          height: 6,
                          decoration: ShapeDecoration(
                            shape: const Slant(lean: 0.8),
                            color: i == _page ? Palette.line : Palette.muted,
                          ),
                        ),
                      ),
                    const SizedBox(width: 12),
                    Coins(garage.player.coins),
                  ],
                ),
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pages,
                onPageChanged: (i) => setState(() => _page = i),
                children: [
                  for (final car in garage.cars)
                    _CarPage(garage: garage, car: car, reload: reload),
                ],
              ),
            ),
          ],
        ),
      );
}

class _CarPage extends StatelessWidget {
  const _CarPage(
      {required this.garage, required this.car, required this.reload});
  final Garage garage;
  final Car car;
  final Future<void> Function() reload;

  Future<void> _buy(BuildContext context) async {
    final backend = Services.of(context).backend;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Buy ${car.name}?'),
        content: Text('This costs ${car.price} coins.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Buy')),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
    await attempt(context, () => backend.buyCar(car.id));
    await reload();
  }

  Future<void> _open(BuildContext context, OwnedCar owned) async {
    await Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => CarScreen(ownedCarId: owned.id)));
    await reload();
  }

  @override
  Widget build(BuildContext context) {
    final owned = garage.ownedOf(car);
    final selected = owned != null && owned.id == garage.player.selectedCarId;
    final missing = car.price - garage.player.coins;
    return Panes(
      leftShare: 54,
      left: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          CarOnRoad(paintHex: owned?.paintHex),
          ViewIn3D(car: car, paintHex: owned?.paintHex),
        ],
      ),
      right: Glass(
        lit: selected,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 4,
          children: [
            Heading(
              car.name,
              trailing: Text(
                selected
                    ? 'Your race car'
                    : owned != null
                        ? 'In your garage'
                        : '${car.carClass[0].toUpperCase()}${car.carClass.substring(1)} class',
                style: const TextStyle(color: Palette.muted),
              ),
            ),
            const SizedBox(height: 4),
            CarStatBars(garage: garage, car: car, owned: owned),
            const SizedBox(height: 10),
            if (owned != null)
              FilledButton(
                onPressed: () => _open(context, owned),
                child: const Text('Tune'),
              )
            else ...[
              FilledButton(
                onPressed: missing <= 0 ? () => _buy(context) : null,
                child: Text('Buy for ${car.price}'),
              ),
              if (missing > 0)
                Text('Win $missing more coins to buy this car.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Palette.muted)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Opens the showroom, where the car can be turned round and entered.
class ViewIn3D extends StatefulWidget {
  const ViewIn3D({super.key, required this.car, this.paintHex});
  final Car car;
  final String? paintHex;

  @override
  State<ViewIn3D> createState() => _ViewIn3DState();
}

class _ViewIn3DState extends State<ViewIn3D> {
  bool _busy = false;

  Future<void> _open() async {
    setState(() => _busy = true);
    // Cars not yet owned are shown in gunmetal.
    await attempt(
        context,
        () => Services.of(context)
            .races
            .show(widget.car.name, widget.paintHex ?? '#4B515C'));
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        onPressed: _busy ? null : _open,
        icon: const Icon(Icons.threed_rotation_rounded),
        label: const Text('View in 3D'),
      );
}

/// A car's figures, drawn against the best car in the catalogue.
class CarStatBars extends StatelessWidget {
  const CarStatBars(
      {super.key, required this.garage, required this.car, this.owned});
  final Garage garage;
  final Car car;
  final OwnedCar? owned;

  @override
  Widget build(BuildContext context) {
    final now = garage.statsOf(car, owned?.upgradeIds ?? const {});
    return Column(
      children: [
        for (final (label, unit, digits, read) in [
          ('Top speed', 'km/h', 0, (CarStats s) => s.topSpeedKph),
          ('Acceleration', 'm/s²', 1, (CarStats s) => s.acceleration),
          ('Braking', 'm/s²', 1, (CarStats s) => s.braking),
          ('Grip', 'g', 2, (CarStats s) => s.grip),
        ])
          StatBar(
            label: label,
            unit: unit,
            digits: digits,
            value: read(now),
            stock: read(car.base),
            // Room for the best car with upgrades.
            most: 1.12 *
                garage.cars
                    .map((c) => read(c.base))
                    .reduce((a, b) => a > b ? a : b),
          ),
      ],
    );
  }
}
