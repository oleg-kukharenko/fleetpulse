import 'package:material_ui/material_ui.dart';

import '../gen/config.dart';

/// "#2E74B5" -> Color: the palette comes from config/brand.yaml.
Color hex(String s) => Color(int.parse('FF${s.substring(1)}', radix: 16));

/// The brand palette (config/brand.yaml), named as in the CANLOG app.
abstract final class Palette {
  static final background = hex(brand.colors.background);
  static final paleFill = hex(brand.colors.fillPale);
  static final tile = hex(brand.colors.tile);
  static final line = hex(brand.colors.line);
  static final blue = hex(brand.colors.primary);
  static final paleBlue = hex(brand.colors.primaryPale);
  static final alarm = hex(brand.colors.alarm);
  static final warning = hex(brand.colors.warning);
  static final text = hex(brand.colors.text);
  static final text2 = hex(brand.colors.textSecondary);
  static final text3 = hex(brand.colors.textHint);
  static final brandGrey = hex(brand.colors.brandGrey);
  static final onPrimary = hex(brand.colors.onPrimary);
}

ThemeData fleetPulseTheme() {
  final scheme = ColorScheme.light(
    primary: Palette.blue,
    onPrimary: Palette.onPrimary,
    secondary: Palette.alarm,
    onSecondary: Palette.onPrimary,
    secondaryContainer: Palette.paleFill,
    onSecondaryContainer: Palette.blue,
    surface: Palette.background,
    onSurface: Palette.text,
    onSurfaceVariant: Palette.text2,
    surfaceContainerHighest: Palette.tile,
    surfaceContainerLow: Palette.background,
    surfaceContainer: Palette.tile,
    surfaceContainerHigh: Palette.tile,
    outline: Palette.text2,
    outlineVariant: Palette.line,
    error: Palette.alarm,
    onError: Palette.onPrimary,
  );
  final body = TextStyle(fontSize: 18, height: 1.35, color: Palette.text);
  final radius = BorderRadius.circular(brand.shape.buttonRadiusPx.toDouble());
  return ThemeData(
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Palette.tile,
      indicatorColor: Palette.paleFill,
      height: 84,
      labelTextStyle: WidgetStatePropertyAll(TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Palette.text)),
    ),
    colorScheme: scheme,
    useMaterial3: true,
    scaffoldBackgroundColor: Palette.background,
    appBarTheme: AppBarTheme(backgroundColor: Palette.background, surfaceTintColor: Colors.transparent),
    textTheme: TextTheme(
      bodyLarge: body,
      bodyMedium: body,
      bodySmall: TextStyle(fontSize: 15, color: Palette.text3),
      titleLarge: TextStyle(fontSize: 24, fontWeight: FontWeight.w600, color: Palette.text),
      titleMedium: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: Palette.blue),
      labelLarge: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 56),
        textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 52),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        side: BorderSide(color: Palette.line, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      contentTextStyle: TextStyle(fontSize: 17),
      behavior: SnackBarBehavior.floating,
    ),
    inputDecorationTheme: InputDecorationTheme(
      labelStyle: const TextStyle(fontSize: 18),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}
