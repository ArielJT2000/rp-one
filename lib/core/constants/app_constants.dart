/// Constantes de aplicación.
abstract final class AppConstants {
  static const String appName = 'RP One';
  static const String companyDemoId = 'company_demo_hn';
  static const String demoEmail = 'admin@demo.local';
  static const String demoPassword = 'demo1234';
  static const String loginEmail = 'rpone@rpone.app';
  static const String loginPassword = 'rpone2026';

  /// Bandera de entorno: si no hay Firebase configurado, se usa modo demo.
  static const String firebaseOptionsAssetHint =
      'Ejecuta FlutterFire CLI para generar lib/firebase_options.dart';
}
