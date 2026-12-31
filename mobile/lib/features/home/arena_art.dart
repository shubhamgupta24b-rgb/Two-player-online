/// The drawings of the Arena home: the toy rivals and the thick-outlined icons.
/// Every one is a few flat vector shapes painted in code, so there are no image files.
library;

import 'package:flutter/material.dart';

import '../../core/ui/flat_art.dart';

/// One of the drawings above as a square icon.
class ArenaIcon extends StatelessWidget {
  final List<FlatShape> art;
  final double size;
  const ArenaIcon(this.art, {super.key, this.size = 28});
  @override
  Widget build(BuildContext context) => CustomPaint(
      size: Size.square(size), painter: _IconPainter(art));
}

class _IconPainter extends CustomPainter {
  final List<FlatShape> art;
  const _IconPainter(this.art);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 32);
    paintFlatShapes(canvas, art);
  }

  @override
  bool shouldRepaint(_IconPainter old) => old.art != art;
}

const artCoin = <FlatShape>[
  FlatShape('M4 17a12 12 0 1 1 24 0a12 12 0 1 1 -24 0z', fill: 0xFFD58428, stroke: 0xFF101B29, width: 2.7),
  FlatShape('M4.5 14.8a11.5 11.5 0 1 1 23 0a11.5 11.5 0 1 1 -23 0z', fill: 0xFFFFCA53, stroke: 0xFF101B29, width: 2.7),
  FlatShape('M9 14.5a7 7 0 0 1 7-7', stroke: 0xFFFFEDAC, width: 2.5),
  FlatShape('M15 11h3v8h-3z', fill: 0xFFAD5B24),
];

const artCup = <FlatShape>[
  FlatShape('M9 8H4v3a6 6 0 0 0 7 6m12-9h5v3a6 6 0 0 1-7 6', fill: 0xFFFFAF44, stroke: 0xFF101B29, width: 2.6),
  FlatShape('M14 19h4v6h5v4H9v-4h5z', fill: 0xFFE99A3B, stroke: 0xFF101B29, width: 2.6),
  FlatShape('M8.5 4h15v8c0 5-3 8-7.5 8s-7.5-3-7.5-8z', fill: 0xFFFFDC6C, stroke: 0xFF101B29, width: 2.6),
  FlatShape('M12 8v4', stroke: 0xFFFFF7D6, width: 2.5),
];

const artPerson = <FlatShape>[
  FlatShape('M4.5 27v-2c0-5 4.5-8 11.5-8s11.5 3 11.5 8v2Q16 31 4.5 27Z', fill: 0xFF79C7C0, stroke: 0xFF101B29, width: 2.6),
  FlatShape('M9.6 9.8a6.4 6.4 0 1 1 12.8 0a6.4 6.4 0 1 1 -12.8 0z', fill: 0xFFFFF2CE, stroke: 0xFF101B29, width: 2.6),
  FlatShape('M9 24c1.4-2 3.4-2.6 5.3-2.7', stroke: 0xFFCFEFE7, width: 2.3),
];

const artGlobe = <FlatShape>[
  FlatShape('M3.6 16a12.4 12.4 0 1 1 24.8 0a12.4 12.4 0 1 1 -24.8 0z', fill: 0xFFE0FCF3, stroke: 0xFF101B29, width: 2.7),
  FlatShape('M4.5 16h23M16 4c6 6 6 18 0 24m0-24c-6 6-6 18 0 24', stroke: 0xFF101B29, width: 2.4),
];

const artWifi = <FlatShape>[
  FlatShape('M3.8 11a19 19 0 0 1 24.4 0M8 16.4a12.6 12.6 0 0 1 16 0m-11.9 5a6.1 6.1 0 0 1 7.8 0', stroke: 0xFF101B29, width: 3.5),
  FlatShape('M13.6 26a2.4 2.4 0 1 1 4.8 0a2.4 2.4 0 1 1 -4.8 0z', fill: 0xFF101B29),
];

const artMedal = <FlatShape>[
  FlatShape('m7 3 4 13h10l4-13H18l-2 8-2-8z', fill: 0xFFF7866C, stroke: 0xFF101B29, width: 2.5),
  FlatShape('M7.5 21a8.5 8.5 0 1 1 17 0a8.5 8.5 0 1 1 -17 0z', fill: 0xFFFFDA74, stroke: 0xFF101B29, width: 2.5),
  FlatShape('M13.5 21.5 15 23l3.5-4', stroke: 0xFF8C5228, width: 2),
];

const artPodium = <FlatShape>[
  FlatShape('M3 28V15h8V8h10v10h8v10z', fill: 0xFFFFDA74, stroke: 0xFF101B29, width: 2.5),
  FlatShape('M11 15v13m10-10v10', stroke: 0xFF101B29, width: 2.5),
];

const artSettings = <FlatShape>[
  FlatShape('m13 3-1 4-3 2-4-1-2 5 3 3v3l-2 3 3 4 4-1 3 1 1 3h5l1-4 3-2 4 1 2-5-3-3v-3l2-3-3-4-4 1-3-1-1-3z', fill: 0xFF9CDED8, stroke: 0xFF101B29, width: 2.4),
  FlatShape('M12 16a4 4 0 1 1 8 0a4 4 0 1 1 -8 0z', fill: 0xFFFFF2CE, stroke: 0xFF101B29, width: 2.4),
];

const artPrivacy = <FlatShape>[
  FlatShape('M9 14v-4a7 7 0 0 1 14 0v4', stroke: 0xFF101B29, width: 3.5),
  FlatShape('M9 13h14a4 4 0 0 1 4 4v7a4 4 0 0 1 -4 4h-14a4 4 0 0 1 -4 -4v-7a4 4 0 0 1 4 -4z', fill: 0xFFFFDA74, stroke: 0xFF101B29, width: 2.5),
  FlatShape('M16 18v4', stroke: 0xFF101B29, width: 3.6),
];

const artToyBody = <FlatShape>[
  FlatShape('M21 66h13l2 8c0 3-2 5-5 5H19c-4 0-5-4-3-7zm19 0h13l6 6c2 3 1 7-3 7H44c-3 0-5-2-5-5z', fill: 0xFF253448, stroke: 0xFF101B29, width: 3.8),
  FlatShape('M24 45h26l5 21q-3 8-18 8-15 0-19-8z', fill: flatTint, stroke: 0xFF101B29, width: 3.8),
  FlatShape('M40 52h11l3 13q-3 7-14 7c4-6 3-14 0-20z', fill: 0x3D101B29),
  FlatShape('M23 60v4m-4 10h7m17 0h7', stroke: 0x61FFFFFF, width: 2.2),
  FlatShape('M18 16c4-6 12-9 21-9 11 0 19 5 21 13l3 15c2 10-5 17-16 20H28c-11-1-18-7-17-17l1-10c1-5 3-9 6-12z', fill: flatTint, stroke: 0xFF101B29, width: 3.8),
  FlatShape('M51 12c5 3 8 6 9 11l2 13c1 8-5 15-15 17H32c18-5 22-12 19-41Z', fill: 0x2E101B29),
  FlatShape('M20 23q4-7 12-8', stroke: 0xA1FFFFFF, width: 3.4),
];

const artToyArm = <FlatShape>[
  FlatShape('M19 52q-7 2-9 11c-1 4 1 6 4 5 4-1 6-3 7-8', fill: flatTint, stroke: 0xFF101B29, width: 3.6),
];

const artToyWave = <FlatShape>[
  FlatShape('M21 58Q9 55 7 45c-2-5 2-8 5-7 3 0 3 3 5 6l5 4', fill: flatTint, stroke: 0xFF101B29, width: 3.6),
  FlatShape('m3 36-2-4m7 1-1-5', stroke: 0xFFFFF2CE, width: 2),
];

const artToyFist = <FlatShape>[
  FlatShape('M52 52q4 2 7-1c3-4 6-5 9-3 4 3 3 7-1 11q-7 6-14 3', fill: flatTint, stroke: 0xFF101B29, width: 3.6),
];

const artToyEyes = <FlatShape>[
  FlatShape('M32.5 26h0a5.5 5.5 0 0 1 5.5 5.5v3a5.5 5.5 0 0 1 -5.5 5.5h-0a5.5 5.5 0 0 1 -5.5 -5.5v-3a5.5 5.5 0 0 1 5.5 -5.5z', fill: 0xFFFFF7DF, stroke: 0xFF101B29, width: 2.3),
  FlatShape('M49 26h0a5 5 0 0 1 5 5v4a5 5 0 0 1 -5 5h-0a5 5 0 0 1 -5 -5v-4a5 5 0 0 1 5 -5z', fill: 0xFFFFF7DF, stroke: 0xFF101B29, width: 2.3),
  FlatShape('M35 32v3m16-3v3', fill: 0xFFFFF7DF, stroke: 0xFF101B29, width: 3.7),
];

const artToyGrin = <FlatShape>[
  FlatShape('M34 43q9 3 17-1c-1 8-13 11-17 1Z', fill: 0xFF101B29),
  FlatShape('M38 45q5 .8 9-.5l-2 2h-5z', fill: 0xFFFFF7DF),
];

const artToyFringe = <FlatShape>[
  FlatShape('M22 13q-2-6 4-8l7 1 5-4q5 0 6 6l4 2c-4 3-9 5-18 4', fill: flatTint, stroke: 0xFF101B29, width: 3.1),
];

const artToySmirk = <FlatShape>[
  FlatShape('M37 45q8 2 12-3', stroke: 0xFF101B29, width: 2.8),
  FlatShape('M29 43h3m21-1h2', stroke: 0xFFB14D47, width: 2.5),
];

const artToyGame = <FlatShape>[
  FlatShape('m29 22 9 1m7 0 7-3m-15 25h9', stroke: 0xFF101B29, width: 2.5),
];
