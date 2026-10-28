import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_colors.dart';

/// Vuelve atrás o cae al [fallback] si no hay stack (p. ej. deep link).
void panelPopOr(BuildContext context, {String fallback = '/dashboard'}) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go(fallback);
  }
}

/// Botón de retorno unificado (blanco sobre el panel oscuro).
class PanelBackButton extends StatelessWidget {
  const PanelBackButton({
    super.key,
    this.fallback = '/dashboard',
    this.onPressed,
  });

  final String fallback;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Volver',
      onPressed: onPressed ?? () => panelPopOr(context, fallback: fallback),
      icon: const Icon(Icons.arrow_back_ios_new, size: 18, color: AppColors.white),
    );
  }
}
