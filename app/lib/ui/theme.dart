import 'package:material_ui/material_ui.dart';

import '../gen/config.dart';

/// "#2E74B5" -> Color: the palette comes from config/brand.yaml.
Color hex(String s) => Color(int.parse('FF${s.substring(1)}', radix: 16));

final palette = (
  primary: hex(brand.colors.primary),
  alarm: hex(brand.colors.alarm),
  warning: hex(brand.colors.warning),
  text: hex(brand.colors.text),
  textSecondary: hex(brand.colors.textSecondary),
  tile: hex(brand.surface.card),
  border: hex(brand.surface.cardBorder),
  pale: hex(brand.colors.fillPale),
  background: hex(brand.colors.background),
  onPrimary: hex(brand.colors.onPrimary),
);

ThemeData fleetPulseTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: palette.primary,
  ).copyWith(primary: palette.primary, onPrimary: palette.onPrimary, error: palette.alarm, surface: palette.background);
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: palette.background,
    cardTheme: CardThemeData(
      color: palette.tile,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(brand.shape.cardRadiusPx.toDouble()),
        side: BorderSide(color: palette.border),
      ),
    ),
  );
}
