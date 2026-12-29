/// A place on a journey. Heights are in metres above the sea.
class Stop {
  const Stop(this.name, this.km, this.lat, this.lng, this.height);

  final String name;
  final double km, lat, lng, height;
}

/// A real route walked virtually with everyday steps. Lengths, positions and
/// heights are approximate.
class Journey {
  const Journey(
    this.id,
    this.name,
    this.detail,
    this.km,
    this.about,
    this.stops,
  );

  final String id;
  final String name;
  final String detail;
  final double km;
  final String about;

  /// From the start to the finish.
  final List<Stop> stops;

  bool get onMoon => id == 'moon';

  Stop get highest => stops.reduce((a, b) => b.height > a.height ? b : a);

  /// The first stop still ahead after [done] kilometres, or null at the finish.
  Stop? nextAfter(double done) {
    for (final s in stops) {
      if (s.km > done) return s;
    }
    return null;
  }

  static Journey? byId(String? id) {
    for (final j in all) {
      if (j.id == id) return j;
    }
    return null;
  }

  static const all = [
    Journey(
      'snowdon',
      'Up Snowdon',
      'Llanberis to the top of Wales',
      7.4,
      'The highest mountain in Wales, Yr Wyddfa in Welsh, by the Llanberis '
          'Path. It is the longest and gentlest way up and keeps close to the '
          'mountain railway. From the top you can see Ireland on a clear day.',
      [
        Stop('Llanberis', 0, 53.1165, -4.1195, 110),
        Stop('Halfway', 3.7, 53.0940, -4.0975, 450),
        Stop('Clogwyn', 5.4, 53.0826, -4.0806, 750),
        Stop('Summit of Snowdon', 7.4, 53.0685, -4.0762, 1085),
      ],
    ),
    Journey(
      'tongariro',
      'Tongariro Crossing',
      'Volcanoes, New Zealand',
      20.2,
      'New Zealand’s most famous day walk, over the shoulder of a living '
          'volcano. The path climbs the Devil’s Staircase to Red Crater, runs '
          'down loose ash to the Emerald Lakes, and ends in green forest.',
      [
        Stop('Mangatepopo', 0, -39.1446, 175.5822, 1120),
        Stop('Soda Springs', 4.7, -39.1385, 175.6273, 1400),
        Stop('Red Crater', 9.1, -39.1345, 175.6530, 1886),
        Stop('Blue Lake', 10.3, -39.1268, 175.6601, 1730),
        Stop('Ketetahi Shelter', 13.8, -39.1088, 175.6500, 1450),
        Stop('Ketetahi', 20.2, -39.0826, 175.6680, 760),
      ],
    ),
    Journey(
      'manhattan',
      'Manhattan, end to end',
      'New York on foot',
      21.6,
      'From the harbour at the Battery up the whole length of the island: '
          'Times Square, the edge of Central Park, Harlem, and the hills of '
          'Inwood, where a last piece of the old forest still stands.',
      [
        Stop('The Battery', 0, 40.7040, -74.0137, 2),
        Stop('Times Square', 6.7, 40.7580, -73.9855, 15),
        Stop('Columbus Circle', 7.9, 40.7681, -73.9819, 23),
        Stop('Apollo Theater, Harlem', 13.5, 40.8101, -73.9500, 9),
        Stop('Inwood', 21.6, 40.8730, -73.9180, 8),
      ],
    ),
    Journey(
      'marathon',
      'Marathon to Athens',
      'The original marathon',
      42.2,
      'The route behind every marathon. Legend has a messenger running from the '
          'battlefield at Marathon to Athens with news of victory. It climbs '
          'for most of the middle, then drops into the city and ends in the '
          'marble Panathenaic Stadium.',
      [
        Stop('Marathon', 0, 38.153, 23.963, 30),
        Stop('Nea Makri', 9, 38.087, 23.976, 25),
        Stop('Rafina', 18, 38.022, 23.990, 50),
        Stop('Pallini', 27, 38.003, 23.880, 150),
        Stop('Stavros', 31, 38.013, 23.835, 240),
        Stop('Panathenaic Stadium', 42.2, 37.968, 23.741, 80),
      ],
    ),
    Journey(
      'everest',
      'Everest Base Camp',
      'Lukla to the foot of Everest',
      59,
      'The classic trek through Sherpa country in Nepal: over swaying bridges '
          'to Namche Bazaar, past the monastery at Tengboche, then up beside '
          'the Khumbu Glacier to the camp where climbers begin.',
      [
        Stop('Lukla', 0, 27.6878, 86.7314, 2850),
        Stop('Namche Bazaar', 18.9, 27.8042, 86.7098, 3440),
        Stop('Tengboche', 28.6, 27.8358, 86.7646, 3870),
        Stop('Dingboche', 41.7, 27.8935, 86.8309, 4410),
        Stop('Lobuche', 50.5, 27.9481, 86.8101, 4940),
        Stop('Gorak Shep', 55, 27.9807, 86.8289, 5160),
        Stop('Everest Base Camp', 59, 27.9997, 86.8488, 5360),
      ],
    ),
    Journey(
      'k2',
      'K2 Base Camp',
      'The Baltoro Glacier, Pakistan',
      89,
      'From Askole, the last village, up the Baltoro Glacier in the Karakoram. '
          'The granite Trango Towers line the way to Concordia, where four of '
          'the world’s fourteen highest peaks stand around you.',
      [
        Stop('Askole', 0, 35.6819, 75.8179, 3040),
        Stop('Paiju', 38.8, 35.6795, 76.1250, 3450),
        Stop('Urdukas', 55.9, 35.7275, 76.2870, 4050),
        Stop('Concordia', 78, 35.7416, 76.5119, 4600),
        Stop('K2 Base Camp', 89, 35.8345, 76.5093, 5000),
      ],
    ),
    Journey(
      'hadrian',
      'Hadrian’s Wall Path',
      'Coast to coast, England',
      135,
      'Follow the edge of the Roman Empire across the north of England. '
          'Building began in the year 122. The middle section rides the crags '
          'of the Whin Sill, where the wall still stands beside the path.',
      [
        Stop('Wallsend', 0, 54.988, -1.532, 10),
        Stop('Newcastle', 8, 54.968, -1.608, 10),
        Stop('Heddon-on-the-Wall', 24, 54.996, -1.792, 140),
        Stop('Chollerford', 49, 55.030, -2.127, 60),
        Stop('Housesteads', 63, 55.013, -2.331, 250),
        Stop('Winshield Crags', 71, 55.003, -2.405, 345),
        Stop('Birdoswald', 87, 54.990, -2.602, 160),
        Stop('Carlisle', 112, 54.895, -2.935, 20),
        Stop('Bowness-on-Solway', 135, 54.953, -3.213, 10),
      ],
    ),
    Journey(
      'camino',
      'Camino Francés',
      'The Pyrenees to Santiago',
      780,
      'Pilgrims have walked to Santiago de Compostela for over a thousand '
          'years. You cross the Pyrenees on the first day, then vineyards, the '
          'open plain of the Meseta and the green hills of Galicia. At the '
          'Cruz de Ferro, walkers leave a stone they brought from home.',
      [
        Stop('Saint-Jean-Pied-de-Port', 0, 43.163, -1.238, 170),
        Stop('Col de Lepoeder', 21, 43.020, -1.295, 1430),
        Stop('Pamplona', 68, 42.818, -1.644, 450),
        Stop('Logroño', 162, 42.467, -2.445, 385),
        Stop('Burgos', 285, 42.341, -3.704, 860),
        Stop('León', 465, 42.599, -5.571, 840),
        Stop('Cruz de Ferro', 540, 42.489, -6.361, 1500),
        Stop('O Cebreiro', 620, 42.708, -7.043, 1300),
        Stop('Sarria', 665, 42.781, -7.414, 450),
        Stop('Santiago de Compostela', 780, 42.881, -8.544, 260),
      ],
    ),
    Journey(
      'britain',
      'Land’s End to John o’ Groats',
      'Britain, end to end',
      1407,
      'The full length of mainland Britain, from the Cornish cliffs to the far '
          'north-east of Scotland. On the way: the Welsh borders, the fells at '
          'Shap, Glen Coe and the shore of Loch Ness.',
      [
        Stop('Land’s End', 0, 50.066, -5.715, 60),
        Stop('Exeter', 200, 50.722, -3.533, 40),
        Stop('Bristol', 325, 51.454, -2.588, 10),
        Stop('Shrewsbury', 490, 52.708, -2.754, 60),
        Stop('Preston', 615, 53.763, -2.703, 30),
        Stop('Shap', 735, 54.490, -2.680, 420),
        Stop('Carlisle', 790, 54.895, -2.935, 20),
        Stop('Glasgow', 945, 55.861, -4.250, 10),
        Stop('Glen Coe', 1080, 56.660, -4.950, 300),
        Stop('Fort William', 1115, 56.817, -5.106, 10),
        Stop('Inverness', 1220, 57.478, -4.225, 10),
        Stop('John o’ Groats', 1407, 58.644, -3.070, 10),
      ],
    ),
    Journey(
      'pct',
      'Pacific Crest Trail',
      'Mexico to Canada',
      4270,
      'Desert, the Sierra Nevada and the volcanoes of the Cascades, through '
          'California, Oregon and Washington. Most hikers need about five '
          'months. Forester Pass, near 4,000 metres, is the highest point.',
      [
        Stop('Campo, Mexican border', 0, 32.590, -116.467, 890),
        Stop('Big Bear', 428, 34.260, -116.900, 2100),
        Stop('Kennedy Meadows', 1130, 36.020, -118.130, 1860),
        Stop('Forester Pass', 1255, 36.694, -118.372, 4009),
        Stop('Tuolumne Meadows', 1516, 37.873, -119.359, 2620),
        Stop('Echo Lake', 1757, 38.835, -120.044, 2260),
        Stop('Halfway, near Chester', 2130, 40.300, -121.300, 1500),
        Stop('Crater Lake', 2930, 42.930, -122.100, 2200),
        Stop('Bridge of the Gods', 3455, 45.662, -121.900, 40),
        Stop('Snoqualmie Pass', 3850, 47.420, -121.413, 920),
        Stop('Canadian border', 4270, 49.000, -120.800, 1300),
      ],
    ),
    Journey(
      'moon',
      'Around the Moon',
      'One lunar equator',
      10921,
      'Once around the lunar equator, eastwards from the middle of the side we '
          'see. You pass close to where Apollo 11 landed, then cross the far '
          'side, which no one on Earth can see from the ground.',
      [
        Stop('Central Bay', 0, 0, 0, 0),
        Stop('Sea of Tranquillity', 713, 0, 23.5, 0),
        Stop('Smyth’s Sea', 2640, 0, 87, 0),
        Stop('Middle of the far side', 5460, 0, 180, 0),
        Stop('Korolev crater', 6158, 0, 203, 0),
        Stop('Hertzsprung crater', 7007, 0, 231, 0),
        Stop('Grimaldi crater', 8850, 0, 291.7, 0),
        Stop('Back at Central Bay', 10921, 0, 360, 0),
      ],
    ),
  ];
}
