import 'package:material_ui/material_ui.dart';

/// Photo effects supported both for live preview (ColorFilter matrix)
/// and final pixel-level JPEG export.
enum PhotoEffect {
  original(
    id: 'original',
    label: 'Original',
    icon: Icons.photo_outlined,
    hasVignette: false,
    matrix: <double>[
      1, 0, 0, 0, 0,
      0, 1, 0, 0, 0,
      0, 0, 1, 0, 0,
      0, 0, 0, 1, 0,
    ],
  ),
  bw(
    id: 'bw',
    label: 'B y N',
    icon: Icons.contrast,
    hasVignette: false,
    matrix: <double>[
      0.33, 0.59, 0.11, 0, -5,
      0.33, 0.59, 0.11, 0, -5,
      0.33, 0.59, 0.11, 0, -5,
      0, 0, 0, 1, 0,
    ],
  ),
  sepia(
    id: 'sepia',
    label: 'Sepia',
    icon: Icons.filter_vintage_outlined,
    hasVignette: false,
    matrix: <double>[
      0.393, 0.769, 0.189, 0, 0,
      0.349, 0.686, 0.168, 0, 0,
      0.272, 0.534, 0.131, 0, 0,
      0, 0, 0, 1, 0,
    ],
  ),
  vivid(
    id: 'vivid',
    label: 'Vívido',
    icon: Icons.auto_awesome_outlined,
    hasVignette: false,
    matrix: <double>[
      1.32, -0.16, -0.16, 0, 6,
      -0.16, 1.32, -0.16, 0, 6,
      -0.16, -0.16, 1.32, 0, 6,
      0, 0, 0, 1, 0,
    ],
  ),
  warm(
    id: 'warm',
    label: 'Cálido',
    icon: Icons.wb_sunny_outlined,
    hasVignette: false,
    matrix: <double>[
      1.15, 0.05, 0.0, 0, 10,
      0.02, 1.05, 0.0, 0, 4,
      0.0, 0.0, 0.88, 0, -6,
      0, 0, 0, 1, 0,
    ],
  ),
  cool(
    id: 'cool',
    label: 'Frío',
    icon: Icons.ac_unit_outlined,
    hasVignette: false,
    matrix: <double>[
      0.88, 0.0, 0.0, 0, -6,
      0.0, 1.02, 0.04, 0, 2,
      0.0, 0.06, 1.18, 0, 12,
      0, 0, 0, 1, 0,
    ],
  ),
  dramatic(
    id: 'dramatic',
    label: 'Dramático',
    icon: Icons.tonality_outlined,
    hasVignette: true,
    matrix: <double>[
      1.35, -0.1, -0.1, 0, -24,
      -0.1, 1.35, -0.1, 0, -24,
      -0.1, -0.1, 1.35, 0, -24,
      0, 0, 0, 1, 0,
    ],
  ),
  retro(
    id: 'retro',
    label: 'Retro',
    icon: Icons.camera_roll_outlined,
    hasVignette: true,
    matrix: <double>[
      0.92, 0.12, 0.05, 0, 14,
      0.06, 0.88, 0.08, 0, 10,
      0.04, 0.10, 0.72, 0, 18,
      0, 0, 0, 1, 0,
    ],
  ),
  invert(
    id: 'invert',
    label: 'Negativo',
    icon: Icons.invert_colors_outlined,
    hasVignette: false,
    matrix: <double>[
      -1, 0, 0, 0, 255,
      0, -1, 0, 0, 255,
      0, 0, -1, 0, 255,
      0, 0, 0, 1, 0,
    ],
  );

  const PhotoEffect({
    required this.id,
    required this.label,
    required this.icon,
    required this.hasVignette,
    required this.matrix,
  });

  final String id;
  final String label;
  final IconData icon;
  final bool hasVignette;

  /// Standard 4x5 RGBA color matrix (values 0..255 in the 5th column).
  final List<double> matrix;

  ColorFilter get colorFilter => ColorFilter.matrix(matrix);

  static PhotoEffect fromId(String? id) {
    if (id == null) return PhotoEffect.original;
    return PhotoEffect.values.firstWhere(
      (e) => e.id == id,
      orElse: () => PhotoEffect.original,
    );
  }
}
