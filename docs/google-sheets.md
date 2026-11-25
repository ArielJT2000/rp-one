# Google Sheets — comprobantes RP One

## Regla rápida (evitar confusión)

| Lo que ves | Qué es |
|------------|--------|
| Archivo **«Sigua»** / **«Pepsi»** / **«Tortillería»** | El **libro** completo de ese negocio |
| Pestaña `Noviembre 2026 ventas` | Donde caen los **ingresos** de ese mes |
| Pestaña `Noviembre 2026 gastos` | Donde caen los **gastos** de ese mes |
| Pestaña `Inventario` | **Única** pestaña de stock (Pepsi y Tortillería) |
| Movimientos de inventario | Solo en la **app** (Firestore), no en Sheets |

**No busques** una pestaña llamada «Sigua» o «Pepsi» para ver ventas: el nombre del negocio es el **archivo**, no la pestaña.  
Si el panel de la app muestra L 17 250 y Sheets parece vacío, abre **`{Mes} {Año} ventas`** del mes de la factura (ej. `Noviembre 2026 ventas`).

Ordenar / archivar pestañas huérfanas:

```bash
cd firebase/functions && node scripts/normalize-business-sheets.cjs
```

## Estructura recomendada (la que usa la app)

**Un Spreadsheet por negocio** (ya configurado):

| Negocio | Variable |
|---------|----------|
| Pepsi | `SPREADSHEET_ID_PEPSI` |
| Tortillería | `SPREADSHEET_ID_TORTILLERIA` |
| Sigua | `SPREADSHEET_ID_SIGUA` |

**Dentro de cada Spreadsheet (orden canónico):**

| Pestaña | Uso |
|---------|-----|
| `Inventario` | Stock actual (**solo Pepsi / Tortillería**) |
| `Octubre 2026 gastos` | Gastos / comprobantes |
| `Octubre 2026 ventas` | Ventas / ingresos |
| `Noviembre 2026 gastos` | … |
| `Noviembre 2026 ventas` | … |

Ejemplo en Tortillería:

```text
Inventario
Octubre 2026 gastos
Octubre 2026 ventas
Noviembre 2026 gastos
Noviembre 2026 ventas
…
```

Así evitas mezclar columnas distintas (Gastos tiene ISV 15/18, Área, etc.; Ventas tiene Cliente, Descripción, etc.) y sigues el mismo criterio que tu Excel mensual.

**No hace falta** un Spreadsheet aparte solo para ventas: con la pestaña `… ventas` basta.  
**Un solo Inventario por negocio** en Sheets; el historial de movimientos se ve en la app.

**Mes nuevo (ventas / gastos):** se crean solas las pestañas `Mes Año ventas` y `Mes Año gastos` cuando:
1. Registras el primer ingreso o gasto de ese mes en la app, o
2. Corre el job `pullSheetsScheduled` (cada 15 min) / «Actualizar desde Sheets».

**Inventario (stock):** una sola pestaña fija `Inventario` por negocio (Pepsi / Tortillería). Los movimientos se registran solo en la app.

## Columnas — Gastos

| Grupo | Area | Categoria | Proveedor | Producto | Fecha de factura | No. de Factura | Forma de Pago | Valor Exento | Valor Gravado 15% | Valor Gravado 18% | ISV 15% | ISV 18% | Descuento | TOTAL FACTURA | UrlComprobante | Notas | ReceiptId |

ISV y TOTAL usan fórmulas (`*15%`, `*18%`) compatibles con Sheets en español.

## Columnas — Ventas

| Cliente | Fecha Factura | Número de factura | Descripción de factura | Valor Exento | Valor Gravado 15% | Valor Gravado 18% | ISV 15% | ISV 18% | Descuento | Total | UrlComprobante | Notas | ReceiptId |

La app escribe ventas al registrar/editar ingresos (`syncIncomeToSheet`). El Total incluye gravado + ISV (no solo Exento+ISV).

## Sync bidireccional (Sheets → app)

La app también **lee** cambios hechos en Sheets:

| Mecanismo | Qué hace |
|-----------|----------|
| Botón **Actualizar desde Sheets** (Modificar datos / Inventario) | Pull inmediato del mes actual |
| `pullSheetsScheduled` | Automático cada **15 minutos** |

Reglas:

- Filas con `ReceiptId` / `ItemId` / `MovementId` se actualizan en Firestore.
- Filas nuevas **sin ID** reciben UUID, se escriben de vuelta en la columna ID y se crean en la app.
- **No** se borran registros de la app si borras una fila en Sheets.
- El stock de la app lo manda la pestaña fija `Inventario` (no el log de movimientos).
- Callables (solo **admin / superAdmin**): `importFinanceFromSheet`, `importInventoryFromSheet`, `pullSheetsNow`.
- El job programado corre en backend (service account); no depende del rol del cliente.

## Columnas — Inventario (stock)

| Producto | Unidad | Stock | Minimo | Categoria | Activo | ItemId | Actualizado |

Pestaña fija `Inventario`: se crea/actualiza al alta de producto o al mover stock (`syncInventoryToSheet`).

## Movimientos de inventario

Solo en la app (Firestore). Ya no se crean pestañas `Mes Año inventario` en Sheets.

## Setup

```bash
SPREADSHEET_ID_PEPSI=…
SPREADSHEET_ID_TORTILLERIA=…
SPREADSHEET_ID_SIGUA=…
GOOGLE_SERVICE_ACCOUNT_JSON=…
```

Comparte los tres Sheets con el service account como **Editor**.

```bash
cd firebase/functions && npm run build
firebase deploy --only functions:syncReceiptToSheet,functions:formatReceiptSheet,functions:syncInventoryToSheet,functions:importFinanceFromSheet,functions:importInventoryFromSheet,functions:pullSheetsNow,functions:pullSheetsScheduled --project rp-one-7936a
```
