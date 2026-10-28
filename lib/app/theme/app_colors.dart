import 'package:flutter/material.dart';

/// Paleta unificada RP One (panel oscuro + marca).
abstract final class AppColors {
  static const Color brandDeep = Color(0xFF24143F);
  static const Color brandPrimary = Color(0xFF6744C1);
  static const Color surfaceLight = Color(0xFFF6F7FB);
  static const Color surfaceDark = Color(0xFF0D0D0F);
  static const Color onLight = Color(0xFF111111);
  static const Color onDark = Color(0xFFFFFFFF);
  static const Color white = Color(0xFFFFFFFF);

  /// Tokens del panel (misma línea gráfica en toda la app).
  static const Color panelCard = Color(0xFF1C1C1E);
  static const Color panelChip = Color(0xFF3A3A3C);
  static const Color panelMuted = Color(0xFF8E8E93);
  static const Color panelTrack = Color(0xFF2C2C2E);
  static const Color panelField = Color(0xFF1C1C1E);

  static const Color income = Color(0xFF3DDC97);
  static const Color expense = Color(0xFFFF5A5F);
  static const Color incomeBar = Color(0xFF2EC4B6);
  static const Color expenseBar = Color(0xFFE7A28A);
  static const Color pending = Color(0xFFF4A340);
  /// Azul de acción (botones Cámara / Galería / Guardar).
  static const Color actionBlue = Color(0xFF0A84FF);

  static const Color outlineLight = Color(0xFFD8DCE8);
  static const Color outlineDark = Color(0xFF3A3550);
  static const Color mutedTextLight = Color(0xFF5C6070);
  static const Color mutedTextDark = Color(0xFFB0B4C4);

  /// Gradiente canónico (panel, login y overlays).
  static const List<Color> panelGradient = [
    Color(0xFF0D0D0F),
    Color(0xFF121018),
    Color(0xFF1A1228),
    Color(0xFF0A0A0C),
  ];
}
