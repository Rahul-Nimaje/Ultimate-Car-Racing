/// The maps this version of the game contains, by race id. Names as in the database.
const trackNames = {
  'harbor_loop': 'Harbor Loop',
  'old_town': 'Old Town',
  'skyline_ring': 'Skyline Ring',
  'riverside': 'Riverside',
};

/// Their shapes, as in godot_game/core/track.gd: straight, then a bend of this radius and this many quarter
/// turns, positive to the right.
const Map<String, List<(double, double, double)>> trackLayouts = {
  'harbor_loop': [
    (320, 50, 1),
    (60, 35, -1),
    (80, 40, 1),
    (140, 60, 1),
    (160, 30, 1),
    (50, 30, -1),
    (320, 70, 1),
    (160, 45, 1),
    (100, 0, 0),
  ],
  'old_town': [
    (190, 28, 1),
    (95, 28, -1),
    (40, 28, 1),
    (70, 26, 1),
    (316.494, 26, -1),
    (50, 26, 1),
    (60, 28, 1),
    (205, 32, 0.5),
    (35, 32, -0.5),
    (43.996, 30, 1),
    (95, 0, 0),
  ],
  'skyline_ring': [
    (330, 90, 1),
    (120, 110, 0.5),
    (150, 110, 0.5),
    (32.157, 80, 0.5),
    (90, 80, -0.5),
    (120, 75, 1),
    (150.563, 90, 1),
    (110, 0, 0),
  ],
  'riverside': [
    (400, 80, 1),
    (90, 45, -1),
    (120, 45, 1),
    (130, 70, 1),
    (150, 35, 1),
    (90, 35, -1),
    (60, 35, -1),
    (90, 35, 1),
    (351.716, 40, 0.5),
    (60, 60, 0.5),
    (303.431, 60, 1),
    (110, 0, 0),
  ],
};
