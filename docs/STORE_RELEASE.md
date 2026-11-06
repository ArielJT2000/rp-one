# Publicación en App Store y Google Play — RP One

Checklist operativa antes de enviar a revisión.

## Identidad

| | Valor |
|--|--|
| Nombre | RP ONE |
| Bundle / Application ID | `com.rpone` |
| Versión | ver `pubspec.yaml` (`1.0.0+N`) |
| Privacidad | https://rp-one-7936a.web.app/privacy.html |
| Soporte | rpone@rpone.app |

## Archivos locales (no van a git)

Deben existir en la máquina de build:

- `lib/firebase_options.dart`
- `android/app/google-services.json`
- `ios/Runner/GoogleService-Info.plist`
- `android/key.properties` + keystore `.jks` (solo Android release / Play)

Plantilla: `android/key.properties.example`.

```bash
# Generar keystore de upload (una vez)
keytool -genkey -v -keystore ~/rp-one-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias rpone
cp android/key.properties.example android/key.properties
# Edita rutas y passwords en key.properties
```

## iOS (App Store Connect)

1. En Xcode: Team `X67P9BPNHZ`, Bundle `com.rpone`, Archive → Distribute App.
2. Confirma que `PrivacyInfo.xcprivacy` está en el target Runner (Copy Bundle Resources).
3. App Privacy: correo, fotos/vídeos, contenido de usuario — finalidad «funcionalidad de la app»; sin tracking.
4. Cifrado: usa exención (ITSAppUsesNonExemptEncryption = false).
5. Capturas: iPhone 6.7" y 6.1" (y iPad si aplica).
6. Cuenta Apple Developer activa + app creada con el mismo Bundle ID.

```bash
flutter build ipa --release
# o Archive desde Xcode
```

## Android (Play Console)

1. Crear app con applicationId `com.rpone`.
2. Subir AAB firmado con el keystore de upload.
3. Política de privacidad (URL de arriba).
4. Declarar permisos: cámara, fotos, notificaciones (finalidad financiera / comprobantes).
5. Content rating y audiencia (no niños).

```bash
flutter build appbundle --release
# Salida: build/app/outputs/bundle/release/app-release.aab
```

## Antes de cada envío

```bash
flutter analyze
flutter test
cd firebase/functions && npm run build && cd ../..
# Sembrar negocios/members si es ambiente nuevo (secret BOOTSTRAP_KEY):
# curl ".../seedMembersHttp?key=$BOOTSTRAP_KEY"
flutter build web --release && firebase deploy --only hosting --project rp-one-7936a
```

## Notas

- El login demo solo aparece si Firebase no está configurado.
- No commitear `.env`, keystores ni `firebase_options` / `google-services` si tu política de repo lo prohíbe (hoy están en `.gitignore`).
