import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';

/// Fondo degradado oscuro compartido por toda la app.
abstract final class PanelBackground {
  static const decoration = BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: AppColors.panelGradient,
      stops: [0.0, 0.35, 0.7, 1.0],
    ),
  );

  static const scaffoldFallback = AppColors.surfaceDark;
}
