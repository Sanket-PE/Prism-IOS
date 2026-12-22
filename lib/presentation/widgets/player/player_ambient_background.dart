import 'package:flutter/material.dart';

import 'mesh_backdrop.dart';

/// Dynamic ambient gradient background derived from dominant artwork color.
class PlayerAmbientBackground extends StatelessWidget {
  const PlayerAmbientBackground({
    super.key,
    required this.dominantColor,
    this.isPlaying = false,
  });

  final Color? dominantColor;
  final bool isPlaying;

  @override
  Widget build(BuildContext context) {
    return MeshBackdrop(
      dominantColor: dominantColor,
      isPlaying: isPlaying,
    );
  }
}
