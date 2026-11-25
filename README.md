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

Documentación Sheets: `docs/google-sheets.md`. Estructura Firestore: `docs/firebase-estructura.md`. Costos: `docs/firebase-costos.md`.

**Excel local:** en el panel (admin+) → Descargar Excel. No depende de Google Sheets.

**Inventario:** Pepsi y Tortillería (nav Inventario). Sync a Sheets: una sola pestaña `Inventario` por negocio. Movimientos solo en la app. Sigua no tiene inventario.

### Utilidades HTTP (`BOOTSTRAP_KEY` en `firebase/functions/.env`)

Solo **POST**. La clave va en header o body (**nunca** en la URL/`?key=`):

```bash
# firebase/functions/.env
BOOTSTRAP_KEY=tu_clave_larga_aqui

curl -X POST "https://us-central1-rp-one-7936a.cloudfunctions.net/seedMembersHttp" \
  -H "Authorization: Bearer $BOOTSTRAP_KEY" \
  -H "Content-Type: application/json" \
  -d '{"confirm":true,"adminEmails":["admin@empresa.com"]}'
```

| Función | Uso |
|---------|-----|
| `seedMembersHttp` | Siembra compañía/negocios/members (`confirm:true`; `adminEmails` opcionales; resto = cajero) |
| `wipeFinanceHttp` | Borra incomes/expenses (+ Sheets) — requiere `confirm:true` |
| `migrateVentasSheetsHttp` | Encabezados Ventas + reescribe filas desde Firestore |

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
