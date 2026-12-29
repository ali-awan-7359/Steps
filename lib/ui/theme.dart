import 'package:material_ui/material_ui.dart';

const accents = [
  ('Meadow', Color(0xFF12805C)),
  ('Ocean', Color(0xFF1F6FEB)),
  ('Violet', Color(0xFF7A4FD0)),
  ('Coral', Color(0xFFD9483B)),
  ('Amber', Color(0xFFB26A00)),
  ('Slate', Color(0xFF546173)),
];

ThemeData buildTheme(int accent, Brightness brightness, {bool black = false}) {
  final dark = brightness == Brightness.dark;
  var scheme = ColorScheme.fromSeed(
    seedColor: accents[accent % accents.length].$2,
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
  );
  if (dark && black) {
    scheme = scheme.copyWith(
      surface: Colors.black,
      surfaceContainerLow: const Color(0xFF0E0E0E),
      surfaceContainer: const Color(0xFF121212),
    );
  }
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
  );
}
