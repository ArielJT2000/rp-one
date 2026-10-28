/// Constantes de aplicación.
abstract final class AppConstants {
  static const String appName = 'RP One';
  static const String companyDemoId = 'company_demo_hn';

  /// Solo modo demo local (sin Firebase).
  static const String demoEmail = 'admin@demo.local';
  static const String demoPassword = 'demo1234';

  /// Bandera de entorno: si no hay Firebase configurado, se usa modo demo.
  static const String firebaseOptionsAssetHint =
      'Ejecuta FlutterFire CLI para generar lib/firebase_options.dart';

  /// URL de privacidad (App Store / Play Console). Actualiza si publicas otra.
  static const String privacyPolicyUrl =
      'https://rp-one-7936a.web.app/privacy.html';

  /// Soporte / contacto listado en tiendas.
  static const String supportEmail = 'rpone@rpone.app';
}
