# Modo demo

Si `lib/firebase_options.dart` no existe o el bootstrap falla, la app arranca en **modo demo**:

- Auth en memoria (`DemoAuthRepository`)
- Seed: compañía + 2 negocios (comidas, tortillería) + 3 usuarios
- Dashboard con KPIs vacíos (`—`), sin fingir datos de Firestore

Para salir del modo demo: completa los pasos de FlutterFire del README.
