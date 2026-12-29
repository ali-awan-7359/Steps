import 'package:material_ui/material_ui.dart';

/// A pair of colours that runs through the ring, charts, buttons, widget and
/// notification.
class Accent {
  const Accent(this.name, this.from, this.to);

  final String name;
  final Color from;
  final Color to;

  (int, int) get argb => (from.toARGB32(), to.toARGB32());
}

const accents = [
  Accent('Aurora', Color(0xFF2EE6A8), Color(0xFF1FA2FF)),
  Accent('Ocean', Color(0xFF3FE0FF), Color(0xFF4C6FFF)),
  Accent('Berry', Color(0xFFFF6FB5), Color(0xFF9B6BFF)),
  Accent('Sunset', Color(0xFFFFA64D), Color(0xFFFF4F7B)),
  Accent('Gold', Color(0xFFFFE04D), Color(0xFFFF8A2E)),
  Accent('Volt', Color(0xFFD4FF4A), Color(0xFF22D68C)),
];

Accent accentOf(int i) => accents[i % accents.length];

/// Colours that always mean the same thing.
abstract final class Hue {
  static const distance = Color(0xFF3D9BFF);
  static const energy = Color(0xFFFF7A3D);
  static const time = Color(0xFF1FC98B);
  static const water = Color(0xFF28B8FF);
  static const sleep = Color(0xFF8C7BFF);
  static const heart = Color(0xFFFF5470);
  static const fast = Color(0xFFFFB02E);
  static const mood = Color(0xFFFF7FBF);
}

/// Text and icons on top of an accent gradient; readable on all of them.
const onAccent = Color(0xFF0B0E1A);

class Look extends ThemeExtension<Look> {
  const Look(this.accent, this.line);

  final Accent accent;

  /// Hairline around cards.
  final Color line;

  static Look of(BuildContext context) => Theme.of(context).extension<Look>()!;

  LinearGradient get gradient => LinearGradient(
    colors: [accent.from, accent.to],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  @override
  Look copyWith() => this;

  @override
  Look lerp(Look? other, double t) => t < 0.5 ? this : other ?? this;
}

ThemeData buildTheme(int index, Brightness brightness, {bool black = false}) {
  final accent = accentOf(index);
  final dark = brightness == Brightness.dark;
  final base = ColorScheme.fromSeed(
    seedColor: accent.to,
    brightness: brightness,
  );
  final background = !dark
      ? const Color(0xFFF3F5FB)
      : black
      ? Colors.black
      : const Color(0xFF090C17);
  final card = !dark
      ? Colors.white
      : black
      ? const Color(0xFF0E1019)
      : const Color(0xFF141828);
  final scheme = base.copyWith(
    primary: dark ? accent.from : Color.lerp(accent.to, Colors.black, .42),
    onPrimary: dark ? onAccent : Colors.white,
    surface: background,
    onSurface: dark ? const Color(0xFFF4F6FF) : const Color(0xFF12152A),
    onSurfaceVariant: dark ? const Color(0xFFA4ABC6) : const Color(0xFF565D78),
    surfaceContainerLow: card,
    surfaceContainer: card,
    surfaceContainerHigh: dark ? const Color(0xFF1B2033) : Colors.white,
    surfaceContainerHighest: dark
        ? const Color(0xFF242A40)
        : const Color(0xFFE3E7F3),
    outlineVariant: dark ? const Color(0xFF2A3049) : const Color(0xFFDCE1EF),
    secondaryContainer: dark
        ? Color.lerp(card, accent.from, .22)
        : Color.lerp(Colors.white, accent.to, .2),
    onSecondaryContainer: dark
        ? accent.from
        : Color.lerp(accent.to, Colors.black, .55),
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  const buttonText = TextStyle(
    fontFamily: 'Outfit',
    fontSize: 16,
    fontWeight: FontWeight.w600,
  );
  return ThemeData(
    colorScheme: scheme,
    fontFamily: 'Outfit',
    scaffoldBackgroundColor: background,
    extensions: [Look(accent, scheme.outlineVariant)],
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'Outfit',
        fontSize: 26,
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: shape,
        textStyle: buttonText,
        minimumSize: const Size(48, 48),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: shape,
        textStyle: buttonText,
        minimumSize: const Size(48, 48),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: card,
      height: 72,
      indicatorColor: scheme.secondaryContainer,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
