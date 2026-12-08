import 'package:flutter/material.dart';

/// 与原 Compose 工程一致的配色。
///
/// 原版只覆盖 primary/secondary/tertiary 三个角色，其余全部取 Material 3 基线；
/// 这里同样只覆盖这三个，深色/浅色分别对应 `Color.kt` 的 Purple80/PurpleGrey80/Pink80
/// 与 Purple40/PurpleGrey40/Pink40。
const ColorScheme _lightScheme = ColorScheme.light(
  primary: Color(0xFF6650a4),
  secondary: Color(0xFF625b71),
  tertiary: Color(0xFF7D5260),
);

const ColorScheme _darkScheme = ColorScheme.dark(
  primary: Color(0xFFD0BCFF),
  secondary: Color(0xFFCCC2DC),
  tertiary: Color(0xFFEFB8C8),
);

/// 原版只显式定义了 bodyLarge，其余是 M3 基线；这里保持一致。
const TextTheme _textTheme = TextTheme(
  bodyLarge: TextStyle(
    fontSize: 16,
    height: 24 / 16,
    letterSpacing: 0.5,
    fontWeight: FontWeight.normal,
  ),
);

ThemeData buildAppTheme({required bool dark, ColorScheme? dynamicScheme}) {
  final scheme = dynamicScheme ?? (dark ? _darkScheme : _lightScheme);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    textTheme: _textTheme,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
  );
}
