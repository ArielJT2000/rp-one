# RP One — Sistema financiero

App Flutter (Material 3) + Firebase para **Pepsi**, **Tortillería** y **Sigua**: panel en vivo, ingresos/gastos, créditos/cobros, roles y sync a Google Sheets.

Paquete Dart: `sistema_financiero`.

## Estado actual

- **Producción:** Firebase `rp-one-7936a` (Auth, Firestore, Storage, Functions, Hosting).
- **Web:** https://rp-one-7936a.web.app
- **Roles:** `superAdmin`, `admin`, `cashier` (matriz en `lib/features/users/domain/entities/app_role.dart`).
- **Panel:** totales, saldar crédito/cobro, facturas vencidas, Modificar datos.
- **Sheets:** un spreadsheet por negocio; pestañas `Mes AAAA gastos` / `Mes AAAA ventas` con montos completos.

## Requisitos

- Flutter 3.35+ / Dart 3.9+
- Node 20+ (Cloud Functions)
- Xcode / Android Studio según dispositivo

## Arranque

```bash
cd "RP One"
flutter pub get
flutter run -d chrome          # o un dispositivo iOS/Android
```

Modo demo (sin Firebase configurado): banner amarillo; usuarios locales en `lib/core/services/demo_seed.dart`.

## Firebase / Functions

```bash
# Reglas e índices
firebase deploy --only firestore:rules,firestore:indexes,storage --project rp-one-7936a

# Functions (desde la raíz)
cd firebase/functions && npm install && npm run build && cd ../..
firebase deploy --only functions --project rp-one-7936a

# Web
flutter build web --release
firebase deploy --only hosting --project rp-one-7936a
```

Secretos en `firebase/functions/.env` (no commitear): `GOOGLE_SERVICE_ACCOUNT_JSON`, `SPREADSHEET_ID_PEPSI`, `SPREADSHEET_ID_TORTILLERIA`, `SPREADSHEET_ID_SIGUA`.

Documentación Sheets: `docs/google-sheets.md`. Estructura Firestore: `docs/firebase-estructura.md`.

### Utilidades HTTP (clave `rp-one-seed-2026`)

| Función | Uso |
|---------|-----|
| `seedMembersHttp` | Siembra members para usuarios Auth |
| `wipeFinanceHttp` | Borra incomes/expenses en nube (+ limpia filas de Sheets) |
| `migrateVentasSheetsHttp` | Encabezados Ventas completos + reescribe filas desde Firestore |

## Roles y permisos (resumen)

| | Cajero | Admin | Super admin |
|--|--------|-------|-------------|
| Registrar ingreso/gasto | sí | sí | sí |
| Ver totales del panel | no | sí | sí |
| Modificar/anular facturas | propias, 30 días | todas | todas |
| Usuarios / negocios | no | sí | sí |
| Ajustes de sistema | no | no | sí |

## Arquitectura (`lib/`)

```
lib/
  app/           # App, GoRouter, tema
  core/          # constantes, Firebase bootstrap, widgets
  features/
    authentication/
    businesses/
    dashboard/     # panel, ingreso, gasto, saldar, modificar
    receipts/      # store local + nube + sync Sheets
    users/
    settings/
```

## Pruebas

```bash
flutter analyze
flutter test
```

## Publicación en tiendas

Guía paso a paso: [`docs/STORE_RELEASE.md`](docs/STORE_RELEASE.md)

- Privacidad: https://rp-one-7936a.web.app/privacy.html
- Bundle / Application ID: `com.rpone`

## Licencia

Uso privado del propietario del proyecto.
