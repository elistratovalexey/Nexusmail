import 'package:flutter/material.dart';

const senderPalette = <Color>[
  Color(0xFF0060DF), Color(0xFF058B00), Color(0xFFD70022), Color(0xFFFFA436),
  Color(0xFF9059FF), Color(0xFF0090ED), Color(0xFFB833E1), Color(0xFF008787),
];

Color senderColor(String seed) {
  var h = 0;
  for (final c in seed.codeUnits) { h = (h * 31 + c) & 0x7fffffff; }
  return senderPalette[h % senderPalette.length];
}
