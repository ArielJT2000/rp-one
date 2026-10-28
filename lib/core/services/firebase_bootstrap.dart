import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../../firebase_options.dart';

/// Resultado del arranque de Firebase (sin inventar credenciales).
class FirebaseBootstrapResult {
  const FirebaseBootstrapResult({
    required this.isConfigured,
    required this.demoMode,
    this.message,
  });

  final bool isConfigured;
  final bool demoMode;
  final String? message;
}

/// Intenta inicializar Firebase si existe `firebase_options.dart` generado
/// por FlutterFire. Si no, activa modo demo documentado.
class FirebaseBootstrap {
  FirebaseBootstrap._();

  static FirebaseBootstrapResult? _cached;

  static FirebaseBootstrapResult get current =>
      _cached ??
      const FirebaseBootstrapResult(
        isConfigured: false,
        demoMode: true,
        message: 'Bootstrap no ejecutado',
      );

  static Future<FirebaseBootstrapResult> initialize() async {
    if (_cached != null) return _cached!;

    try {
      final options = await _tryLoadFirebaseOptions();
      if (options == null) {
        _cached = const FirebaseBootstrapResult(
          isConfigured: false,
          demoMode: true,
          message:
              'Sin conexión remota. Modo demo activo. '
              'Ejecuta: dart pub global activate flutterfire_cli && '
              'flutterfire configure',
        );
        debugPrint(_cached!.message);
        return _cached!;
      }

      await Firebase.initializeApp(options: options);
      _cached = const FirebaseBootstrapResult(
        isConfigured: true,
        demoMode: false,
        message: 'Conexión remota lista',
      );
      return _cached!;
    } catch (error, stack) {
      debugPrint('Firebase bootstrap falló: $error\n$stack');
      _cached = FirebaseBootstrapResult(
        isConfigured: false,
        demoMode: true,
        message:
            'No se pudo conectar ($error). Modo demo activo.',
      );
      return _cached!;
    }
  }

  static Future<FirebaseOptions?> _tryLoadFirebaseOptions() async {
    return DefaultFirebaseOptions.currentPlatform;
  }
}
