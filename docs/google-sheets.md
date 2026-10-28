# Google Sheets — comprobantes RP One

## Estructura recomendada (la que usa la app)

**Un Spreadsheet por negocio** (ya configurado):

| Negocio | Variable |
|---------|----------|
| Pepsi | `SPREADSHEET_ID_PEPSI` |
| Tortillería | `SPREADSHEET_ID_TORTILLERIA` |
| Sigua | `SPREADSHEET_ID_SIGUA` |

**Dentro de cada Spreadsheet, dos pestañas por mes** (no se mezclan):

| Pestaña | Uso |
|---------|-----|
| `Octubre 2026 gastos` | Gastos / comprobantes |
| `Octubre 2026 ventas` | Ventas / ingresos |

Ejemplo en Tortillería:

```text
Octubre 2026 gastos
Octubre 2026 ventas
Noviembre 2026 gastos
Noviembre 2026 ventas
…
```

Así evitas mezclar columnas distintas (Gastos tiene ISV 15/18, Área, etc.; Ventas tiene Cliente, Descripción, etc.) y sigues el mismo criterio que tu Excel mensual.

**No hace falta** un Spreadsheet aparte solo para ventas: con la pestaña `… ventas` basta.

Al registrar el **primer gasto** de un mes, la app crea sola ambas pestañas del mes (gastos con datos + ventas vacía con encabezados, lista para ingresos).

## Columnas — Gastos

| Grupo | Area | Categoria | Proveedor | Producto | Fecha de factura | No. de Factura | Forma de Pago | Valor Exento | Valor Gravado 15% | Valor Gravado 18% | ISV 15% | ISV 18% | Descuento | TOTAL FACTURA | UrlComprobante | Notas | ReceiptId |

ISV y TOTAL usan fórmulas (`*15%`, `*18%`) compatibles con Sheets en español.

## Columnas — Ventas

| Cliente | Fecha Factura | Número de factura | Descripción de factura | Valor Exento | Valor Gravado 15% | Valor Gravado 18% | ISV 15% | ISV 18% | Descuento | Total | UrlComprobante | Notas | ReceiptId |

La app escribe ventas al registrar/editar ingresos (`syncIncomeToSheet`). El Total incluye gravado + ISV (no solo Exento+ISV).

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
firebase deploy --only functions:syncReceiptToSheet,functions:formatReceiptSheet --project rp-one-7936a
```
