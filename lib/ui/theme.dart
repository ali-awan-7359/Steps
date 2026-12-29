import 'package:material_ui/material_ui.dart';

/// The one colour that runs through the ring, charts, buttons, widget and
/// notification. Always flat: the app uses no gradients.
class Accent {
  const Accent(this.name, this.color);

  final String name;
  final Color color;
}

const accents = [
  Accent('Signal', Color(0xFFFF6B2C)),
  Accent('Sky', Color(0xFF6DB7FF)),
  Accent('Rose', Color(0xFFFF86A8)),
  Accent('Lilac', Color(0xFFB7A2FF)),
  Accent('Sun', Color(0xFFFFC933)),
  Accent('Fern', Color(0xFF63CF8E)),
];

Accent accentOf(int i) => accents[i % accents.length];

/// Colours that always mean the same thing.
abstract final class Hue {
  static const distance = Color(0xFF6FAEFF);
  static const energy = Color(0xFFFF7D6B);
  static const time = Color(0xFF68CC97);
  static const water = Color(0xFF5CC3F2);
  static const sleep = Color(0xFFA594FF);
  static const heart = Color(0xFFF56A93);
  static const fast = Color(0xFFFFC145);
  static const mood = Color(0xFFFFA0C5);
}

/// Text and icons on top of any [Accent] or [Hue]; readable on all of them.
const onAccent = Color(0xFF161412);

/// Wide, heavy lettering for titles and big numbers.
const wide = [FontVariation('wdth', 118), FontVariation('wght', 800)];

class Look extends ThemeExtension<Look> {
  const Look(this.accent, this.line);

  final Accent accent;

  /// Hairline around cards.
  final Color line;

  static Look of(BuildContext context) => Theme.of(context).extension<Look>()!;

  @override
  Look copyWith() => this;

  @override
  Look lerp(Look? other, double t) => t < 0.5 ? this : other ?? this;
}

final _themes = <(int, Brightness, bool), ThemeData>{};

/// The app's theme, built once for each look. Two themes never count as equal,
/// so with a new one at every step the app would fade from one to the other,
/// rebuilding everything on every frame in the middle of a scroll.
ThemeData buildTheme(int index, Brightness brightness, {bool black = false}) =>
    _themes[(index, brightness, black)] ??= _build(index, brightness, black);

ThemeData _build(int index, Brightness brightness, bool black) {
  final accent = accentOf(index);
  final dark = brightness == Brightness.dark;
  final base = ColorScheme.fromSeed(
    seedColor: accent.color,
    brightness: brightness,
  );
  final background = !dark
      ? const Color(0xFFF4F1EA)
      : black
      ? Colors.black
      : const Color(0xFF131211);
  final card = !dark
      ? Colors.white
      : black
      ? const Color(0xFF141312)
      : const Color(0xFF1F1D1B);
  final scheme = base.copyWith(
    primary: dark ? accent.color : Color.lerp(accent.color, Colors.black, .42),
    onPrimary: dark ? onAccent : Colors.white,
    surface: background,
    onSurface: dark ? const Color(0xFFF7F3EC) : const Color(0xFF1B1917),
    onSurfaceVariant: dark ? const Color(0xFFABA59C) : const Color(0xFF635D55),
    surfaceContainerLow: card,
    surfaceContainer: card,
    surfaceContainerHigh: dark ? const Color(0xFF292623) : Colors.white,
    surfaceContainerHighest: dark
        ? const Color(0xFF35312D)
        : const Color(0xFFE4DFD5),
    outlineVariant: dark ? const Color(0xFF35312D) : const Color(0xFFDDD7CB),
    secondaryContainer: dark
        ? const Color(0xFF35312D)
        : const Color(0xFFEAE5DB),
    onSecondaryContainer: dark
        ? const Color(0xFFF7F3EC)
        : const Color(0xFF1B1917),
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  // Fields are soft blocks; only the one in use has a line.
  // An underline border keeps the label inside the block.
  UnderlineInputBorder field(Color? line) => UnderlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: line == null
        ? BorderSide.none
        : BorderSide(color: line, width: 2),
  );
  const buttonText = TextStyle(
    fontFamily: 'Archivo',
    fontSize: 16,
    fontWeight: FontWeight.w600,
  );
  final fields = InputDecorationTheme(
    filled: true,
    fillColor: dark ? const Color(0xFF2C2926) : const Color(0xFFEFEBE2),
    border: field(null),
    enabledBorder: field(null),
    focusedBorder: field(scheme.primary),
    errorBorder: field(scheme.error),
    focusedErrorBorder: field(scheme.error),
    floatingLabelStyle: TextStyle(color: scheme.onSurfaceVariant),
  );
  return ThemeData(
    colorScheme: scheme,
    fontFamily: 'Archivo',
    scaffoldBackgroundColor: background,
    extensions: [Look(accent, scheme.outlineVariant)],
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'Archivo',
        fontSize: 26,
        fontVariations: wide,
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
        foregroundColor: scheme.onSurface,
        side: BorderSide(color: scheme.outlineVariant, width: 1.5),
      ),
    ),
    inputDecorationTheme: fields,
    dropdownMenuTheme: DropdownMenuThemeData(inputDecorationTheme: fields),
    switchTheme: SwitchThemeData(
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? accent.color
            : scheme.surfaceContainerHighest,
      ),
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? onAccent
            : scheme.onSurfaceVariant,
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: scheme.secondaryContainer,
      side: BorderSide.none,
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      labelStyle: TextStyle(
        fontFamily: 'Archivo',
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: scheme.onSecondaryContainer,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      dragHandleColor: scheme.outlineVariant,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xFF35312D) : const Color(0xFF1B1917),
      contentTextStyle: const TextStyle(
        fontFamily: 'Archivo',
        fontSize: 15,
        fontWeight: FontWeight.w500,
        color: Color(0xFFF7F3EC),
      ),
      actionTextColor: accent.color,
      elevation: 0,
      shape: shape,
    ),
  );
}
