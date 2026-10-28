import 'package:flutter/cupertino.dart';
import 'package:go_router/go_router.dart';

/// Push estilo iOS: habilita swipe desde el borde izquierdo para volver.
CupertinoPage<T> cupertinoPushPage<T>({
  required LocalKey key,
  required Widget child,
}) {
  return CupertinoPage<T>(
    key: key,
    child: child,
  );
}

/// Transición suave (fade + slide) para pantallas overlay y detalle.
CustomTransitionPage<T> fadeSlidePage<T>({
  required LocalKey key,
  required Widget child,
  Duration duration = const Duration(milliseconds: 280),
}) {
  return CustomTransitionPage<T>(
    key: key,
    child: child,
    transitionDuration: duration,
    reverseTransitionDuration: duration,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.04, 0.02),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}
