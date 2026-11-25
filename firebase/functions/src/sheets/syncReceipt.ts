import {google, sheets_v4} from "googleapis";
import {HttpsError, onCall} from "firebase-functions/v2/https";
import {defineString} from "firebase-functions/params";
import type {Firestore} from "firebase-admin/firestore";

import {assertActiveMember} from "../auth/member";

const DEFAULT_COMPANY = "company_demo_hn";

function clampStr(value: string, max: number): string {
  return value.length <= max ? value : value.slice(0, max);
}

/** Fallback único (legacy). Preferir IDs por negocio. */
const spreadsheetIdParam = defineString("SPREADSHEET_ID", {
  default: "",
  description: "ID Sheet genérico (fallback si no hay ID por negocio)",
});

const spreadsheetIdPepsiParam = defineString("SPREADSHEET_ID_PEPSI", {
  default: "",
  description: "Spreadsheet solo para negocio Pepsi (biz_comidas)",
});

const spreadsheetIdTortilleriaParam = defineString(
  "SPREADSHEET_ID_TORTILLERIA",
  {
    default: "",
    description: "Spreadsheet solo para Tortillería (biz_tortilleria)",
  },
);

const spreadsheetIdSiguaParam = defineString("SPREADSHEET_ID_SIGUA", {
  default: "",
  description: "Spreadsheet solo para negocio Sigua (biz_sigua)",
});

/** JSON del service account (desde firebase/functions/.env, no commitear). */
const serviceAccountJsonParam = defineString("GOOGLE_SERVICE_ACCOUNT_JSON", {
  default: "",
  description: "JSON string del service account con acceso al Sheet",
});

/** Clave lógica del destino Sheets. */
export type SheetBusinessKey = "pepsi" | "tortilleria" | "sigua";

/**
 * Resuelve el Spreadsheet según el negocio elegido en la app.
 * IDs: biz_comidas (Pepsi), biz_tortilleria, biz_sigua.
 */
export function resolveSpreadsheetTarget(input: {
  businessId?: string;
  businessName?: string;
}): {key: SheetBusinessKey; spreadsheetId: string} {
  const id = (input.businessId ?? "").trim().toLowerCase();
  const name = (input.businessName ?? "").trim().toLowerCase();

  let key: SheetBusinessKey;
  if (
    id === "biz_comidas" ||
    id === "biz_pepsi" ||
    name.includes("pepsi") ||
    name.includes("comida")
  ) {
    key = "pepsi";
  } else if (
    id === "biz_tortilleria" ||
    name.includes("tortill")
  ) {
    key = "tortilleria";
  } else if (id === "biz_sigua" || name.includes("sigua")) {
    key = "sigua";
  } else {
    throw new HttpsError(
      "invalid-argument",
      "No se pudo mapear el negocio a un Sheet. "
        + "Usa Pepsi, Tortillería o Sigua.",
    );
  }

  const pepsi = spreadsheetIdPepsiParam.value().trim();
  const tortilleria = spreadsheetIdTortilleriaParam.value().trim();
  const sigua = spreadsheetIdSiguaParam.value().trim();
  const fallback = spreadsheetIdParam.value().trim();

  const spreadsheetId =
    key === "pepsi"
      ? (pepsi || fallback)
      : key === "tortilleria"
        ? (tortilleria || fallback)
        : (sigua || fallback);

  if (!spreadsheetId) {
    const missing =
      key === "pepsi"
        ? "SPREADSHEET_ID_PEPSI"
        : key === "tortilleria"
          ? "SPREADSHEET_ID_TORTILLERIA"
          : "SPREADSHEET_ID_SIGUA";
    throw new HttpsError(
      "failed-precondition",
      `${missing} no está configurado. Ver docs/google-sheets.md`,
    );
  }

  return {key, spreadsheetId};
}

/**
 * Encabezados alineados al Excel «Gastos» (Tortillería),
 * más UrlComprobante / Notas / ReceiptId para la app.
 */
export const RECEIPT_HEADERS = [
  "Grupo",
  "Area",
  "Categoria",
  "Proveedor",
  "Producto",
  "Fecha de factura",
  "No. de Factura",
  "Forma de Pago",
  "Valor Exento",
  "Valor Gravado 15%",
  "Valor Gravado 18%",
  "ISV 15%",
  "ISV 18%",
  "Descuento",
  "TOTAL FACTURA",
  "UrlComprobante",
  "Notas",
  "ReceiptId",
] as const;

const COL_COUNT = RECEIPT_HEADERS.length;

export type SyncReceiptPayload = {
  receiptId: string;
  invoiceDate: string; // YYYY-MM-DD
  businessId?: string;
  businessName: string;
  grupo?: string;
  area: string;
  categoria: string;
  proveedor: string;
  producto: string;
  numeroFactura: string;
  formaPago: string;
  valorExento: number;
  valorGravado15: number;
  valorGravado18: number;
  descuento: number;
  attachmentUrl?: string;
  notes?: string;
};

const MONTH_NAMES_ES = [
  "Enero",
  "Febrero",
  "Marzo",
  "Abril",
  "Mayo",
  "Junio",
  "Julio",
  "Agosto",
  "Septiembre",
  "Octubre",
  "Noviembre",
  "Diciembre",
] as const;

export type MonthSheetKind = "gastos" | "ventas" | "inventario";

/**
 * Pestaña mensual legible, ej. "Octubre 2026 gastos" / "Octubre 2026 ventas".
 * Un Spreadsheet por negocio; dos pestañas por mes (no se mezclan).
 */
export function sheetTitleFromDate(
  isoDate: string,
  kind: MonthSheetKind = "gastos",
): string {
  const d = new Date(`${isoDate}T12:00:00.000Z`);
  if (Number.isNaN(d.getTime())) {
    throw new HttpsError("invalid-argument", "invoiceDate inválida (usa YYYY-MM-DD).");
  }
  const month = MONTH_NAMES_ES[d.getUTCMonth()];
  const year = d.getUTCFullYear();
  return `${month} ${year} ${kind}`;
}

/** Encabezados de Ventas (montos completos como en la app). */
export const VENTAS_HEADERS = [
  "Cliente",
  "Fecha Factura",
  "Número de factura",
  "Descripción de factura",
  "Valor Exento",
  "Valor Gravado 15%",
  "Valor Gravado 18%",
  "ISV 15%",
  "ISV 18%",
  "Descuento",
  "Total",
  "UrlComprobante",
  "Notas",
  "ReceiptId",
] as const;

/** Columna ReceiptId / Total / Notas (1-based letter) tras VENTAS_HEADERS. */
const VENTAS_RECEIPT_ID_COL = "N";
const VENTAS_TOTAL_COL = "K";
/** Notas Ventas = M (índice 12); Notas Gastos = Q (16). */
const VENTAS_NOTAS_COL = 12;

function num(v: unknown, fallback = 0): number {
  if (typeof v === "number" && Number.isFinite(v)) return v;
  if (typeof v === "string" && v.trim() !== "") {
    const n = Number(v.replace(/,/g, ""));
    if (Number.isFinite(n)) return n;
  }
  return fallback;
}

/**
 * Una fila por gasto.
 * ISV/TOTAL como valores (más rápido y sin #ERROR! de locale);
 * se calculan igual que el Excel (*15% / *18%).
 */
function buildRow(payload: SyncReceiptPayload): (string | number)[] {
  const exento = payload.valorExento || 0;
  const g15 = payload.valorGravado15 || 0;
  const g18 = payload.valorGravado18 || 0;
  const desc = payload.descuento || 0;
  const isv15 = Math.round(g15 * 15) / 100;
  const isv18 = Math.round(g18 * 18) / 100;
  const total = exento + g15 + isv15 + g18 + isv18 - desc;
  return [
    payload.grupo?.trim() || "Gastos",
    payload.area,
    payload.categoria,
    payload.proveedor,
    payload.producto,
    isoDateToSheetSerial(payload.invoiceDate),
    payload.numeroFactura,
    payload.formaPago,
    exento,
    g15,
    g18,
    isv15,
    isv18,
    desc,
    total,
    payload.attachmentUrl ?? "",
    payload.notes ?? "",
    payload.receiptId,
  ];
}

function parseServiceAccount(raw: string): {
  client_email: string;
  private_key: string;
} {
  let parsed: unknown;
  try {
    parsed = JSON.parse(raw);
  } catch {
    throw new HttpsError(
      "failed-precondition",
      "GOOGLE_SERVICE_ACCOUNT no es un JSON válido.",
    );
  }
  const obj = parsed as {client_email?: string; private_key?: string};
  if (!obj.client_email || !obj.private_key) {
    throw new HttpsError(
      "failed-precondition",
      "GOOGLE_SERVICE_ACCOUNT debe incluir client_email y private_key.",
    );
  }
  return {
    client_email: obj.client_email,
    private_key: obj.private_key.replace(/\\n/g, "\n"),
  };
}

function sheetsErrMessage(err: unknown): string {
  if (err instanceof HttpsError) return err.message;
  const e = err as {
    message?: string;
    errors?: Array<{message?: string}>;
    response?: {data?: {error?: {message?: string}}};
  };
  return (
    e.errors?.[0]?.message ||
    e.response?.data?.error?.message ||
    e.message ||
    String(err)
  );
}

export function readServiceAccountJson(): string {
  return (
    serviceAccountJsonParam.value().trim() ||
    (process.env.GOOGLE_SERVICE_ACCOUNT_JSON ?? "").trim()
  );
}

export async function getSheetsClient(
  serviceAccountJson: string,
): Promise<sheets_v4.Sheets> {
  const credentials = parseServiceAccount(serviceAccountJson);
  const auth = new google.auth.JWT({
    email: credentials.client_email,
    key: credentials.private_key,
    scopes: ["https://www.googleapis.com/auth/spreadsheets"],
  });
  try {
    await auth.authorize();
  } catch (err) {
    throw new HttpsError(
      "failed-precondition",
      `Sheets auth falló: ${sheetsErrMessage(err)}`,
    );
  }
  return google.sheets({version: "v4", auth});
}

async function getSheetMeta(
  sheets: sheets_v4.Sheets,
  spreadsheetId: string,
  title: string,
): Promise<{sheetId: number; rowCount: number} | null> {
  const meta = await sheets.spreadsheets.get({
    spreadsheetId,
    fields: "sheets.properties,sheets.tables",
  });
  for (const sheet of meta.data.sheets ?? []) {
    if (sheet.properties?.title === title) {
      const sheetId = sheet.properties.sheetId;
      if (sheetId === undefined || sheetId === null) return null;
      // Contar filas con datos leyendo columna A.
      const values = await sheets.spreadsheets.values.get({
        spreadsheetId,
        range: `'${title}'!A:A`,
      });
      const rowCount = values.data.values?.length ?? 0;
      return {sheetId, rowCount};
    }
  }
  return null;
}

type SheetTheme = "gastos" | "ventas";

/** Gastos = rojo, Ventas = verde. */
const THEME_COLORS: Record<
  SheetTheme,
  {
    header: {red: number; green: number; blue: number};
    band: {red: number; green: number; blue: number};
  }
> = {
  gastos: {
    header: {red: 0.75, green: 0.16, blue: 0.16},
    band: {red: 1, green: 0.92, blue: 0.92},
  },
  ventas: {
    header: {red: 0.1, green: 0.5, blue: 0.28},
    band: {red: 0.9, green: 0.97, blue: 0.92},
  },
};

/** Formato Lempiras Honduras en columnas de montos. */
const LEMPIRA_PATTERN = '"L"#,##0.00';

function moneyColumnRange(
  theme: SheetTheme,
): {start: number; end: number} {
  // índices 0-based, end exclusivo
  return theme === "gastos"
    ? {start: 8, end: 15} // I–O: Exento…TOTAL FACTURA
    : {start: 4, end: 11}; // E–K: Exento…Total
}

/** Columna de fecha (0-based): F=5 gastos, B=1 ventas. */
function dateColumnIndex(theme: SheetTheme): number {
  return theme === "gastos" ? 5 : 1;
}

/**
 * YYYY-MM-DD → serial de Sheets (días desde 1899-12-30).
 * No usar =DATE()/FECHA: falla según locale; el serial + numberFormat DATE sí.
 */
function isoDateToSheetSerial(iso: string): number | string {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(iso.trim());
  if (!m) return iso;
  const y = Number(m[1]);
  const month = Number(m[2]);
  const d = Number(m[3]);
  const utc = Date.UTC(y, month - 1, d);
  const epoch = Date.UTC(1899, 11, 30);
  return (utc - epoch) / 86400000;
}

/** Estilo: encabezado rojo/verde + Lempiras + filtro + banding (+ tabla). */
async function applyTableFormatting(
  sheets: sheets_v4.Sheets,
  spreadsheetId: string,
  sheetId: number,
  title: string,
  dataRowCount: number,
  theme: SheetTheme = "gastos",
  colCount: number = COL_COUNT,
): Promise<void> {
  // Incluye fila Total debajo de los datos para formato de moneda.
  const endRowIndex = Math.max(dataRowCount + 1, 3);
  const filterEnd = Math.max(dataRowCount, 2);
  const colors = THEME_COLORS[theme];
  const money = moneyColumnRange(theme);

  const meta = await sheets.spreadsheets.get({
    spreadsheetId,
    fields: "sheets.properties,sheets.bandedRanges,sheets.tables",
  });
  const sheetMeta = (meta.data.sheets ?? []).find(
    (s) => s.properties?.sheetId === sheetId,
  ) as sheets_v4.Schema$Sheet & {
    tables?: Array<{tableId?: string | null; name?: string | null}>;
  };
  const deleteTables: sheets_v4.Schema$Request[] = (sheetMeta?.tables ?? [])
    .filter((t) => !!t.tableId)
    .map((t) => ({
      deleteTable: {tableId: t.tableId!},
    })) as sheets_v4.Schema$Request[];

  const coreRequests: sheets_v4.Schema$Request[] = [
    {
      updateSheetProperties: {
        properties: {
          sheetId,
          gridProperties: {
            frozenRowCount: 1,
            columnCount: Math.max(colCount, 10),
          },
        },
        fields: "gridProperties.frozenRowCount,gridProperties.columnCount",
      },
    },
    // Cuerpo: texto negro (append hereda blanco del encabezado).
    // backgroundColor en fields sin valor → limpia rojo heredado; banding pinta filas.
    {
      repeatCell: {
        range: {
          sheetId,
          startRowIndex: 1,
          endRowIndex,
          startColumnIndex: 0,
          endColumnIndex: colCount,
        },
        cell: {
          userEnteredFormat: {
            textFormat: {
              foregroundColor: {red: 0.12, green: 0.12, blue: 0.12},
              bold: false,
              fontSize: 10,
            },
            horizontalAlignment: "LEFT",
            verticalAlignment: "MIDDLE",
          },
        },
        fields:
          "userEnteredFormat.backgroundColor,"
          + "userEnteredFormat.textFormat,"
          + "userEnteredFormat.horizontalAlignment,"
          + "userEnteredFormat.verticalAlignment",
      },
    },
    {
      repeatCell: {
        range: {
          sheetId,
          startRowIndex: 0,
          endRowIndex: 1,
          startColumnIndex: 0,
          endColumnIndex: colCount,
        },
        cell: {
          userEnteredFormat: {
            backgroundColor: colors.header,
            textFormat: {
              foregroundColor: {red: 1, green: 1, blue: 1},
              bold: true,
              fontSize: 11,
            },
            horizontalAlignment: "CENTER",
            verticalAlignment: "MIDDLE",
          },
        },
        fields:
          "userEnteredFormat(backgroundColor,textFormat,horizontalAlignment,verticalAlignment)",
      },
    },
    {
      repeatCell: {
        range: {
          sheetId,
          startRowIndex: 1,
          endRowIndex,
          startColumnIndex: money.start,
          endColumnIndex: money.end,
        },
        cell: {
          userEnteredFormat: {
            numberFormat: {
              type: "CURRENCY",
              pattern: LEMPIRA_PATTERN,
            },
          },
        },
        fields: "userEnteredFormat.numberFormat",
      },
    },
    {
      repeatCell: {
        range: {
          sheetId,
          startRowIndex: 1,
          endRowIndex,
          startColumnIndex: dateColumnIndex(theme),
          endColumnIndex: dateColumnIndex(theme) + 1,
        },
        cell: {
          userEnteredFormat: {
            numberFormat: {
              type: "DATE",
              pattern: "dd/mm/yyyy",
            },
          },
        },
        fields: "userEnteredFormat.numberFormat",
      },
    },
    {
      autoResizeDimensions: {
        dimensions: {
          sheetId,
          dimension: "COLUMNS",
          startIndex: 0,
          endIndex: colCount,
        },
      },
    },
  ];

  // Solo banding (sin addTable / sin recrear filtro cada vez): evita INTERNAL.
  try {
    await sheets.spreadsheets.batchUpdate({
      spreadsheetId,
      requestBody: {
        requests: [...deleteTables, ...coreRequests],
      },
    });
  } catch (formatError) {
    console.warn("applyTableFormatting core skipped:", sheetsErrMessage(formatError));
  }

  const hasBanding = (sheetMeta?.bandedRanges ?? []).length > 0;
  if (!hasBanding) {
    try {
      await sheets.spreadsheets.batchUpdate({
        spreadsheetId,
        requestBody: {
          requests: [
            {
              addBanding: {
                bandedRange: {
                  range: {
                    sheetId,
                    startRowIndex: 0,
                    endRowIndex: filterEnd,
                    startColumnIndex: 0,
                    endColumnIndex: colCount,
                  },
                  rowProperties: {
                    headerColor: colors.header,
                    firstBandColor: {red: 1, green: 1, blue: 1},
                    secondBandColor: colors.band,
                  },
                },
              },
            },
          ],
        },
      });
    } catch (bandingError) {
      console.warn(
        "applyTableFormatting banding skipped:",
        sheetsErrMessage(bandingError),
      );
    }
  }
}

async function removeTotalRowIfPresent(
  sheets: sheets_v4.Sheets,
  spreadsheetId: string,
  title: string,
): Promise<void> {
  const colA = await sheets.spreadsheets.values.get({
    spreadsheetId,
    range: `'${title}'!A:A`,
  });
  const rows = colA.data.values ?? [];
  const last = rows.length;
  if (last < 2) return;
  const label = String(rows[last - 1]?.[0] ?? "")
    .trim()
    .toLowerCase();
  if (label === "total" || label.startsWith("total")) {
    await sheets.spreadsheets.values.clear({
      spreadsheetId,
      range: `'${title}'!${last}:${last}`,
    });
  }
}

/**
 * Escribe fila Total + SUM al final.
 * sumColLetter: "O" gastos (TOTAL FACTURA), "K" ventas (Total).
 * @returns última fila de datos (con encabezado).
 */
async function writeTotalRow(
  sheets: sheets_v4.Sheets,
  spreadsheetId: string,
  title: string,
  sumColLetter: string,
): Promise<number> {
  const colA = await sheets.spreadsheets.values.get({
    spreadsheetId,
    range: `'${title}'!A:A`,
  });
  const rows = colA.data.values ?? [];
  let last = rows.length;
  // Quitar filas Total / vacías al final (evita Total en medio y #REF! circular).
  while (last >= 2) {
    const label = String(rows[last - 1]?.[0] ?? "")
      .trim()
      .toLowerCase();
    if (label === "" || label === "total" || label.startsWith("total")) {
      last -= 1;
      continue;
    }
    break;
  }
  const dataEnd = Math.max(last, 1);
  const totalRow = dataEnd + 1;
  const colIndex = sumColLetter.toUpperCase().charCodeAt(0) - 65;
  const wide = Array(colIndex + 1).fill("");
  wide[0] = "Total";
  // Nunca =SUM(G2:G2) en la misma celda Total → #REF! circular.
  wide[colIndex] =
    dataEnd < 2
      ? "0"
      : `=SUM(${sumColLetter}2:${sumColLetter}${dataEnd})`;

  // Limpia filas basura debajo de los datos antes de escribir Total.
  if (rows.length > totalRow) {
    await sheets.spreadsheets.values.clear({
      spreadsheetId,
      range: `'${title}'!${totalRow}:${Math.max(rows.length, totalRow + 5)}`,
    });
  }

  await sheets.spreadsheets.values.update({
    spreadsheetId,
    range: `'${title}'!A${totalRow}`,
    valueInputOption: "USER_ENTERED",
    requestBody: {values: [wide]},
  });
  return dataEnd;
}

/** Inserta fila de datos en la primera fila libre de la col. A (más fiable que append). */
async function insertDataRow(
  sheets: sheets_v4.Sheets,
  spreadsheetId: string,
  title: string,
  row: (string | number)[],
  colRange: string,
): Promise<number> {
  await removeTotalRowIfPresent(sheets, spreadsheetId, title);
  const colA = await sheets.spreadsheets.values.get({
    spreadsheetId,
    range: `'${title}'!A:A`,
  });
  const rows = colA.data.values ?? [];
  let next = rows.length + 1;
  // Si hay huecos vacíos tras el encabezado, reutilizar la primera fila vacía.
  for (let i = 1; i < rows.length; i++) {
    const v = String(rows[i]?.[0] ?? "").trim();
    if (v === "" || v.toLowerCase() === "total" || v.toLowerCase().startsWith("total")) {
      next = i + 1;
      break;
    }
  }
  if (next < 2) next = 2;
  await sheets.spreadsheets.values.update({
    spreadsheetId,
    range: `'${title}'!A${next}:${colRange}${next}`,
    valueInputOption: "USER_ENTERED",
    requestBody: {values: [row]},
  });
  return next;
}

/**
 * Actualiza la fila con el mismo ReceiptId, o inserta si no existe.
 * Así las correcciones desde la app se reflejan en Sheets (no duplican).
 */
async function upsertDataRow(
  sheets: sheets_v4.Sheets,
  spreadsheetId: string,
  title: string,
  row: (string | number)[],
  colRange: "J" | "N" | "R",
  receiptId: string,
): Promise<{rowNumber: number; updated: boolean}> {
  await removeTotalRowIfPresent(sheets, spreadsheetId, title);
  const existingIndex = await findRowByReceiptIdCol(
    sheets,
    spreadsheetId,
    title,
    colRange,
    receiptId,
  );
  if (existingIndex != null && existingIndex >= 1) {
    const rowNumber = existingIndex + 1; // 1-based
    await sheets.spreadsheets.values.update({
      spreadsheetId,
      range: `'${title}'!A${rowNumber}:${colRange}${rowNumber}`,
      valueInputOption: "USER_ENTERED",
      requestBody: {values: [row]},
    });
    return {rowNumber, updated: true};
  }
  const rowNumber = await insertDataRow(
    sheets,
    spreadsheetId,
    title,
    row,
    colRange,
  );
  return {rowNumber, updated: false};
}

async function writeHeaders(
  sheets: sheets_v4.Sheets,
  spreadsheetId: string,
  title: string,
  headers: readonly string[],
): Promise<void> {
  await sheets.spreadsheets.values.update({
    spreadsheetId,
    range: `'${title}'!A1`,
    valueInputOption: "USER_ENTERED",
    requestBody: {values: [Array.from(headers)]},
  });
}

/**
 * Si la fila 1 no es el encabezado (p. ej. un gasto quedó en A1),
 * inserta una fila arriba y escribe los headers. Evita pintar datos en rojo.
 */
async function ensureHeaderRow(
  sheets: sheets_v4.Sheets,
  spreadsheetId: string,
  sheetId: number,
  title: string,
  headers: readonly string[],
): Promise<void> {
  const first = await sheets.spreadsheets.values.get({
    spreadsheetId,
    range: `'${title}'!A1:Z1`,
  });
  const row = first.data.values?.[0] ?? [];
  const expected = headers[0];
  const actual = String(row[0] ?? "").trim();
  const headersMatch =
    row.length >= headers.length &&
    headers.every((h, i) => String(row[i] ?? "").trim() === h);
  if (headersMatch) return;

  // Encabezado viejo (mismo título en A1) → reescribir fila 1 con columnas nuevas.
  if (actual === expected) {
    await writeHeaders(sheets, spreadsheetId, title, headers);
    return;
  }

  // Fila 1 vacía o es datos → empujar todo hacia abajo y poner encabezados.
  await sheets.spreadsheets.batchUpdate({
    spreadsheetId,
    requestBody: {
      requests: [
        {
          insertDimension: {
            range: {
              sheetId,
              dimension: "ROWS",
              startIndex: 0,
              endIndex: 1,
            },
            inheritFromBefore: false,
          },
        },
      ],
    },
  });
  await writeHeaders(sheets, spreadsheetId, title, headers);
}

/** Una sola lectura ligera de títulos → sheetId (evita A:A en cada sync). */
export async function listSheetIds(
  sheets: sheets_v4.Sheets,
  spreadsheetId: string,
): Promise<Map<string, number>> {
  const meta = await sheets.spreadsheets.get({
    spreadsheetId,
    fields: "sheets.properties(sheetId,title)",
  });
  const map = new Map<string, number>();
  for (const sheet of meta.data.sheets ?? []) {
    const title = sheet.properties?.title;
    const id = sheet.properties?.sheetId;
    if (title != null && id != null) map.set(title, id);
  }
  return map;
}

async function createSheetWithHeaders(
  sheets: sheets_v4.Sheets,
  spreadsheetId: string,
  title: string,
  kind: MonthSheetKind,
): Promise<number> {
  const headers = kind === "gastos" ? RECEIPT_HEADERS : VENTAS_HEADERS;
  const addResp = await sheets.spreadsheets.batchUpdate({
    spreadsheetId,
    requestBody: {
      requests: [{addSheet: {properties: {title}}}],
    },
  });
  const sheetId =
    addResp.data.replies?.[0]?.addSheet?.properties?.sheetId ?? 0;
  await writeHeaders(sheets, spreadsheetId, title, headers);
  return sheetId;
}

/**
 * Ruta rápida: 1 listado de pestañas + append.
 * Solo crea/formatea si el mes (según fecha de factura) aún no existe.
 */
async function ensureGastosForInvoiceDate(
  sheets: sheets_v4.Sheets,
  spreadsheetId: string,
  isoDate: string,
): Promise<{
  gastosTitle: string;
  ventasTitle: string;
  gastosSheetId: number;
  createdGastos: boolean;
  createVentasIfNeeded: () => Promise<boolean>;
}> {
  // isoDate = fecha de la FACTURA → Septiembre si la factura es de septiembre.
  const gastosTitle = sheetTitleFromDate(isoDate, "gastos");
  const ventasTitle = sheetTitleFromDate(isoDate, "ventas");
  const ids = await listSheetIds(sheets, spreadsheetId);

  let gastosSheetId = ids.get(gastosTitle);
  let createdGastos = false;
  if (gastosSheetId === undefined) {
    gastosSheetId = await createSheetWithHeaders(
      sheets,
      spreadsheetId,
      gastosTitle,
      "gastos",
    );
    createdGastos = true;
  }

  const createVentasIfNeeded = async (): Promise<boolean> => {
    if (ids.has(ventasTitle)) return false;
    const again = await listSheetIds(sheets, spreadsheetId);
    if (again.has(ventasTitle)) return false;
    await createSheetWithHeaders(
      sheets,
      spreadsheetId,
      ventasTitle,
      "ventas",
    );
    return true;
  };

  return {
    gastosTitle,
    ventasTitle,
    gastosSheetId,
    createdGastos,
    createVentasIfNeeded,
  };
}

/**
 * Garantiza pestañas del mes (ventas + gastos) con encabezados.
 * El stock de inventario NO se toca: sigue en la pestaña fija `Inventario`.
 * Usado al entrar un mes nuevo (job programado / pull) y al sincronizar.
 */
export async function ensureMonthFinanceTabs(
  sheets: sheets_v4.Sheets,
  spreadsheetId: string,
  isoDate: string,
): Promise<{
  gastosTitle: string;
  ventasTitle: string;
  created: string[];
}> {
  const {
    gastosTitle,
    ventasTitle,
    gastosSheetId,
    createdGastos,
    createVentasIfNeeded,
  } = await ensureGastosForInvoiceDate(sheets, spreadsheetId, isoDate);

  const created: string[] = [];

  if (createdGastos) {
    await applyTableFormatting(
      sheets,
      spreadsheetId,
      gastosSheetId,
      gastosTitle,
      2,
      "gastos",
      COL_COUNT,
    );
    created.push(gastosTitle);
  }

  const createdVentas = await createVentasIfNeeded();
  if (createdVentas) {
    const ids = await listSheetIds(sheets, spreadsheetId);
    const ventasId = ids.get(ventasTitle);
    if (ventasId !== undefined) {
      await applyTableFormatting(
        sheets,
        spreadsheetId,
        ventasId,
        ventasTitle,
        2,
        "ventas",
        VENTAS_HEADERS.length,
      );
    }
    created.push(ventasTitle);
  }

  return {gastosTitle, ventasTitle, created};
}

function validatePayload(data: unknown): SyncReceiptPayload {
  const raw = (data ?? {}) as Record<string, unknown>;
  const receiptId = clampStr(
    typeof raw.receiptId === "string" ? raw.receiptId.trim() : "",
    128,
  );
  const invoiceDate =
    typeof raw.invoiceDate === "string" ? raw.invoiceDate.trim().slice(0, 32) : "";
  const businessName = clampStr(
    typeof raw.businessName === "string" ? raw.businessName.trim() : "",
    120,
  );
  const area = clampStr(
    typeof raw.area === "string" ? raw.area.trim() : "",
    64,
  );
  const categoria = clampStr(
    (typeof raw.categoria === "string" && raw.categoria.trim()) ||
      (typeof raw.category === "string" ? raw.category.trim() : ""),
    64,
  );
  const proveedor = clampStr(
    (typeof raw.proveedor === "string" && raw.proveedor.trim()) ||
      (typeof raw.supplierName === "string" ? raw.supplierName.trim() : ""),
    200,
  );
  const producto = clampStr(
    typeof raw.producto === "string" ? raw.producto.trim() : "",
    500,
  );
  const numeroFactura = clampStr(
    (typeof raw.numeroFactura === "string" && raw.numeroFactura.trim()) ||
      (typeof raw.invoiceNumber === "string" ? raw.invoiceNumber.trim() : ""),
    120,
  );
  const formaPago = clampStr(
    typeof raw.formaPago === "string" ? raw.formaPago.trim() : "Efectivo",
    64,
  );

  if (!receiptId) {
    throw new HttpsError("invalid-argument", "receiptId es obligatorio.");
  }
  if (!invoiceDate) {
    throw new HttpsError("invalid-argument", "invoiceDate es obligatorio.");
  }
  if (!businessName) {
    throw new HttpsError("invalid-argument", "businessName es obligatorio.");
  }
  if (!area || !categoria || !proveedor || !numeroFactura) {
    throw new HttpsError(
      "invalid-argument",
      "area, categoria, proveedor y numeroFactura son obligatorios.",
    );
  }

  return {
    receiptId,
    invoiceDate,
    businessId:
      typeof raw.businessId === "string"
        ? clampStr(raw.businessId.trim(), 64)
        : undefined,
    businessName,
    grupo: clampStr(
      typeof raw.grupo === "string" ? raw.grupo : "Gastos",
      64,
    ),
    area,
    categoria,
    proveedor,
    producto,
    numeroFactura,
    formaPago: formaPago || "Efectivo",
    valorExento: num(raw.valorExento),
    valorGravado15: num(raw.valorGravado15),
    valorGravado18: num(raw.valorGravado18),
    descuento: num(raw.descuento),
    attachmentUrl:
      typeof raw.attachmentUrl === "string"
        ? clampStr(raw.attachmentUrl, 2000)
        : undefined,
    notes:
      typeof raw.notes === "string" ? clampStr(raw.notes, 2000) : undefined,
  };
}

/**
 * Escribe un gasto en Google Sheets.
 * Crea pestañas "Mes Año gastos" y "Mes Año ventas" (independientes) si no existen.
 */
export const syncReceiptToSheet = onCall(
  {
    region: "us-central1",
  },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Se requiere autenticación.");
    }

    const companyId =
      typeof (request.data as {companyId?: string})?.companyId === "string" &&
      (request.data as {companyId: string}).companyId.trim()
        ? (request.data as {companyId: string}).companyId.trim()
        : DEFAULT_COMPANY;
    await assertActiveMember(request.auth.uid, companyId);

    try {
    const saJson =
      serviceAccountJsonParam.value().trim() ||
      (process.env.GOOGLE_SERVICE_ACCOUNT_JSON ?? "").trim();
    if (!saJson) {
      throw new HttpsError(
        "failed-precondition",
        "GOOGLE_SERVICE_ACCOUNT_JSON no está configurado en functions/.env. "
          + "Ver docs/google-sheets.md",
      );
    }

    const payload = validatePayload(request.data);
    const {key: businessKey, spreadsheetId} = resolveSpreadsheetTarget({
      businessId: payload.businessId,
      businessName: payload.businessName,
    });

    const sheets = await getSheetsClient(saJson);
    // Destino = mes/año de la FECHA DE FACTURA (no el mes calendario actual).
    const {
      gastosTitle: sheetTitle,
      gastosSheetId: sheetId,
      createdGastos,
      createVentasIfNeeded,
    } = await ensureGastosForInvoiceDate(
      sheets,
      spreadsheetId,
      payload.invoiceDate,
    );

    await removeTotalRowIfPresent(sheets, spreadsheetId, sheetTitle);
    await ensureHeaderRow(
      sheets,
      spreadsheetId,
      sheetId,
      sheetTitle,
      RECEIPT_HEADERS,
    );

    const row = buildRow(payload);

    const ventasTask = createVentasIfNeeded().then(async (created) => {
      if (!created) return;
      const ventasTitle = sheetTitleFromDate(payload.invoiceDate, "ventas");
      const ids = await listSheetIds(sheets, spreadsheetId);
      const ventasId = ids.get(ventasTitle);
      if (ventasId === undefined) return;
      await applyTableFormatting(
        sheets,
        spreadsheetId,
        ventasId,
        ventasTitle,
        2,
        "ventas",
        VENTAS_HEADERS.length,
      );
    });

    await upsertDataRow(
      sheets,
      spreadsheetId,
      sheetTitle,
      row,
      "R",
      payload.receiptId,
    );

    const dataEnd = await writeTotalRow(
      sheets,
      spreadsheetId,
      sheetTitle,
      "O",
    );

    // Formato completo solo al crear la pestaña (acelera syncs siguientes).
    if (createdGastos) {
      await applyTableFormatting(
        sheets,
        spreadsheetId,
        sheetId,
        sheetTitle,
        Math.max(dataEnd, 2),
        "gastos",
        COL_COUNT,
      );
    }

    // «Crédito» en naranja en Notas (compras a fiado).
    const forma = payload.formaPago.toLowerCase();
    const notas = (payload.notes ?? "").toLowerCase();
    const isPorPagar =
      forma.includes("por pagar") ||
      forma.includes("crédit") ||
      forma.includes("credit") ||
      notas.includes("por pagar") ||
      notas.includes("crédito") ||
      notas.includes("credito");
    if (isPorPagar) {
      const rowIndex = await findRowByReceiptIdCol(
        sheets,
        spreadsheetId,
        sheetTitle,
        "R",
        payload.receiptId,
      );
      if (rowIndex != null) {
        const notes = buildStatusNotes("pending", payload.notes, "por_pagar");
        await writeNotesStatusCell(
          sheets,
          spreadsheetId,
          sheetId,
          rowIndex,
          GASTOS_NOTAS_COL,
          notes,
        );
        // Forma de Pago en rojo mientras la deuda esté abierta.
        await writeFormaPagoDebtCell(
          sheets,
          spreadsheetId,
          sheetId,
          rowIndex,
          false,
          STATUS_POR_PAGAR,
        );
      }
    }

    await ventasTask;

    return {
      status: "ok",
      sheetTitle,
      businessKey,
      invoiceDate: payload.invoiceDate,
      rowsAppended: 1,
      spreadsheetId,
      formattedAsTable: true,
      createdSheet: createdGastos,
    };
    } catch (err) {
      if (err instanceof HttpsError) throw err;
      console.error("syncReceiptToSheet failed:", sheetsErrMessage(err));
      throw new HttpsError(
        "failed-precondition",
        `Sheets: ${sheetsErrMessage(err)}`,
      );
    }
  },
);

/**
 * Callable de una sola vez: formatea la hoja del mes actual (o la indicada)
 * como tabla ordenada sin insertar filas nuevas.
 */
export const formatReceiptSheet = onCall(
  {region: "us-central1"},
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Se requiere autenticación.");
    }
    await assertActiveMember(request.auth.uid, DEFAULT_COMPANY);

    const saJson = serviceAccountJsonParam.value().trim();
    if (!saJson) {
      throw new HttpsError("failed-precondition", "Config Sheets incompleta.");
    }

    const businessId =
      (request.data?.businessId as string | undefined)?.trim() || undefined;
    const businessName =
      (request.data?.businessName as string | undefined)?.trim() || undefined;
    const businessKeyHint =
      (request.data?.businessKey as string | undefined)?.trim().toLowerCase();
    const {key: businessKey, spreadsheetId} = resolveSpreadsheetTarget({
      businessId:
        businessId ||
        (businessKeyHint === "pepsi"
          ? "biz_comidas"
          : businessKeyHint === "tortilleria"
            ? "biz_tortilleria"
            : businessKeyHint === "sigua"
              ? "biz_sigua"
              : undefined),
      businessName,
    });

    const title =
      (request.data?.sheetTitle as string | undefined)?.trim() ||
      sheetTitleFromDate(new Date().toISOString().slice(0, 10), "gastos");

    const sheets = await getSheetsClient(saJson);
    const meta = await getSheetMeta(sheets, spreadsheetId, title);
    if (!meta) {
      throw new HttpsError("not-found", `No existe la hoja ${title}`);
    }

    const theme: SheetTheme = title.toLowerCase().includes("ventas")
      ? "ventas"
      : "gastos";
    const cols = theme === "ventas" ? VENTAS_HEADERS.length : COL_COUNT;
    await removeTotalRowIfPresent(sheets, spreadsheetId, title);
    const dataEnd = await writeTotalRow(
      sheets,
      spreadsheetId,
      title,
      theme === "ventas" ? VENTAS_TOTAL_COL : "O",
    );
    await applyTableFormatting(
      sheets,
      spreadsheetId,
      meta.sheetId,
      title,
      Math.max(dataEnd, 2),
      theme,
      cols,
    );

    return {
      status: "ok",
      sheetTitle: title,
      businessKey,
      spreadsheetId,
      formattedAsTable: true,
    };
  },
);

export type SyncIncomePayload = {
  receiptId: string;
  invoiceDate: string;
  businessId?: string;
  businessName: string;
  cliente: string;
  numeroFactura: string;
  descripcion: string;
  valorExento: number;
  valorGravado15: number;
  valorGravado18: number;
  isv15: number;
  isv18: number;
  descuento: number;
  total: number;
  attachmentUrl?: string;
  notes?: string;
};

function validateIncomePayload(data: unknown): SyncIncomePayload {
  const raw = (data ?? {}) as Record<string, unknown>;
  const receiptId = clampStr(
    typeof raw.receiptId === "string" ? raw.receiptId.trim() : "",
    128,
  );
  const invoiceDate =
    typeof raw.invoiceDate === "string" ? raw.invoiceDate.trim().slice(0, 32) : "";
  const businessName = clampStr(
    typeof raw.businessName === "string" ? raw.businessName.trim() : "",
    120,
  );
  const cliente = clampStr(
    typeof raw.cliente === "string" ? raw.cliente.trim() : "",
    200,
  );
  const numeroFactura = clampStr(
    typeof raw.numeroFactura === "string" ? raw.numeroFactura.trim() : "",
    120,
  );
  const descripcion = clampStr(
    typeof raw.descripcion === "string" ? raw.descripcion.trim() : "",
    500,
  );

  if (!receiptId || !invoiceDate || !businessName || !cliente) {
    throw new HttpsError(
      "invalid-argument",
      "receiptId, invoiceDate, businessName y cliente son obligatorios.",
    );
  }

  const valorExento = num(raw.valorExento);
  const valorGravado15 = num(raw.valorGravado15);
  const valorGravado18 = num(raw.valorGravado18);
  const descuento = num(raw.descuento);
  const isv15Fallback = Math.round(valorGravado15 * 15) / 100;
  const isv18Fallback = Math.round(valorGravado18 * 18) / 100;
  // Prefer explicit isv15/isv18; legacy `isv` → ISV 15% si solo hay base 15%.
  const isv15Resolved =
    raw.isv15 != null
      ? num(raw.isv15)
      : raw.isv != null && valorGravado18 <= 0 && valorGravado15 > 0
        ? num(raw.isv)
        : isv15Fallback;
  const isv18Resolved =
    raw.isv18 != null
      ? num(raw.isv18)
      : raw.isv != null && valorGravado15 <= 0 && valorGravado18 > 0
        ? num(raw.isv)
        : isv18Fallback;
  const isvTotal = isv15Resolved + isv18Resolved;
  const computed =
    valorExento + valorGravado15 + valorGravado18 + isvTotal - descuento;
  const total = num(raw.total, computed);
  const notes = typeof raw.notes === "string" ? raw.notes : undefined;
  const isVoided =
    raw.voided === true ||
    (notes ?? "").toUpperCase().includes("ANULADO");
  if (
    !isVoided &&
    total <= 0 &&
    valorExento + valorGravado15 + valorGravado18 + isvTotal <= 0
  ) {
    throw new HttpsError(
      "invalid-argument",
      "Indica montos de factura (exento/gravado/ISV) mayores a 0.",
    );
  }

  return {
    receiptId,
    invoiceDate,
    businessId:
      typeof raw.businessId === "string" ? raw.businessId.trim() : undefined,
    businessName,
    cliente,
    numeroFactura,
    descripcion,
    valorExento,
    valorGravado15,
    valorGravado18,
    isv15: isv15Resolved,
    isv18: isv18Resolved,
    descuento,
    total: total > 0 ? total : computed,
    attachmentUrl:
      typeof raw.attachmentUrl === "string" ? raw.attachmentUrl : undefined,
    notes,
  };
}

function buildIncomeRow(payload: SyncIncomePayload): (string | number)[] {
  return [
    payload.cliente,
    isoDateToSheetSerial(payload.invoiceDate),
    payload.numeroFactura,
    payload.descripcion,
    payload.valorExento || 0,
    payload.valorGravado15 || 0,
    payload.valorGravado18 || 0,
    payload.isv15 || 0,
    payload.isv18 || 0,
    payload.descuento || 0,
    payload.total || 0,
    payload.attachmentUrl ?? "",
    payload.notes ?? "",
    payload.receiptId,
  ];
}

const STATUS_COBRO_PENDING = "Cobro pendiente";
const STATUS_POR_PAGAR = "Crédito";
const STATUS_SETTLED = "Saldado";
const COLOR_PENDING = {red: 0.957, green: 0.639, blue: 0.251}; // naranja
const COLOR_SETTLED = {red: 0.12, green: 0.55, blue: 0.3}; // verde
const COLOR_BODY = {red: 0.12, green: 0.12, blue: 0.12};
/** Rojo para Forma de Pago = crédito / por pagar (deuda abierta). */
const COLOR_DEBT = {red: 0.75, green: 0.16, blue: 0.16};
/** Notas Gastos = Q (16); Forma de Pago = H (7) */
const GASTOS_NOTAS_COL = 16;
const GASTOS_FORMA_PAGO_COL = 7;

type PendingKind = "cobro" | "por_pagar";

function pendingLabel(kind: PendingKind): string {
  return kind === "por_pagar" ? STATUS_POR_PAGAR : STATUS_COBRO_PENDING;
}

function buildStatusNotes(
  status: "pending" | "settled",
  extra: string | undefined,
  kind: PendingKind,
  remainingLabel?: string,
): string {
  const label = status === "settled" ? STATUS_SETTLED : pendingLabel(kind);
  const rest = (extra ?? "").trim();
  let cleaned = rest
    .replace(/^Cobro pendiente\s*[·•-]?\s*/i, "")
    .replace(/^Por pagar\s*[·•-]?\s*/i, "")
    .replace(/^Cr[eé]dito\s*[·•-]?\s*/i, "")
    .replace(/^Saldado\s*[·•-]?\s*/i, "")
    // Evita acumular saldos viejos en notas al registrar otro abono.
    .replace(/Saldo por saldar:\s*[^·•-]*/gi, "")
    .replace(/^\s*[·•-]\s*/g, "")
    .replace(/\s*[·•-]\s*$/g, "")
    .replace(/\s*[·•-]\s*[·•-]\s*/g, " · ")
    .trim();
  if (status === "pending" && remainingLabel?.trim()) {
    const saldo = `Saldo por saldar: ${remainingLabel.trim()}`;
    cleaned = cleaned
      ? cleaned.toLowerCase().includes("saldo por saldar")
        ? cleaned
        : `${saldo} · ${cleaned}`
      : saldo;
  }
  return cleaned ? `${label} · ${cleaned}` : label;
}

function notesTextFormatRuns(
  notes: string,
): sheets_v4.Schema$TextFormatRun[] {
  for (const label of [
    STATUS_COBRO_PENDING,
    STATUS_POR_PAGAR,
    "Por pagar", // legacy
  ]) {
    if (notes.indexOf(label) === 0) {
      return [
        {
          startIndex: 0,
          format: {foregroundColor: COLOR_PENDING, bold: true},
        },
        {
          startIndex: label.length,
          format: {foregroundColor: COLOR_BODY, bold: false},
        },
      ];
    }
  }
  if (notes.indexOf(STATUS_SETTLED) === 0) {
    return [
      {
        startIndex: 0,
        format: {foregroundColor: COLOR_SETTLED, bold: true},
      },
      {
        startIndex: STATUS_SETTLED.length,
        format: {foregroundColor: COLOR_BODY, bold: false},
      },
    ];
  }
  return [
    {
      startIndex: 0,
      format: {foregroundColor: COLOR_BODY, bold: false},
    },
  ];
}

async function findRowByReceiptIdCol(
  sheets: sheets_v4.Sheets,
  spreadsheetId: string,
  title: string,
  colLetter: "J" | "N" | "R",
  receiptId: string,
): Promise<number | null> {
  const col = await sheets.spreadsheets.values.get({
    spreadsheetId,
    range: `'${title}'!${colLetter}:${colLetter}`,
  });
  const rows = col.data.values ?? [];
  for (let i = 0; i < rows.length; i++) {
    if (String(rows[i]?.[0] ?? "").trim() === receiptId) {
      return i;
    }
  }
  return null;
}

async function writeNotesStatusCell(
  sheets: sheets_v4.Sheets,
  spreadsheetId: string,
  sheetId: number,
  rowIndex: number,
  notesColIndex: number,
  notes: string,
): Promise<void> {
  await sheets.spreadsheets.batchUpdate({
    spreadsheetId,
    requestBody: {
      requests: [
        {
          updateCells: {
            start: {
              sheetId,
              rowIndex,
              columnIndex: notesColIndex,
            },
            rows: [
              {
                values: [
                  {
                    userEnteredValue: {stringValue: notes},
                    textFormatRuns: notesTextFormatRuns(notes),
                  },
                ],
              },
            ],
            fields: "userEnteredValue,textFormatRuns",
          },
        },
      ],
    },
  });
}

/**
 * Forma de Pago: deuda abierta → rojo; saldada → verde.
 */
async function writeFormaPagoDebtCell(
  sheets: sheets_v4.Sheets,
  spreadsheetId: string,
  sheetId: number,
  rowIndex: number,
  settled: boolean,
  label?: string,
): Promise<void> {
  const text = settled
    ? (label?.trim() || STATUS_SETTLED)
    : (label?.trim() || STATUS_POR_PAGAR);
  const fg = settled ? COLOR_SETTLED : COLOR_DEBT;
  const bg = settled
    ? {red: 0.9, green: 0.97, blue: 0.92}
    : {red: 1, green: 0.9, blue: 0.9};
  await sheets.spreadsheets.batchUpdate({
    spreadsheetId,
    requestBody: {
      requests: [
        {
          updateCells: {
            start: {
              sheetId,
              rowIndex,
              columnIndex: GASTOS_FORMA_PAGO_COL,
            },
            rows: [
              {
                values: [
                  {
                    userEnteredValue: {stringValue: text},
                    userEnteredFormat: {
                      backgroundColor: bg,
                      textFormat: {
                        foregroundColor: fg,
                        bold: true,
                      },
                    },
                  },
                ],
              },
            ],
            fields:
              "userEnteredValue,userEnteredFormat.backgroundColor,"
              + "userEnteredFormat.textFormat.foregroundColor,"
              + "userEnteredFormat.textFormat.bold",
          },
        },
      ],
    },
  });
}

/**
 * Escribe un ingreso en la pestaña "Mes Año ventas" (tabla verde + Total).
 */
export const syncIncomeToSheet = onCall(
  {region: "us-central1"},
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Se requiere autenticación.");
    }
    await assertActiveMember(request.auth.uid, DEFAULT_COMPANY);

    try {
    const saJson =
      serviceAccountJsonParam.value().trim() ||
      (process.env.GOOGLE_SERVICE_ACCOUNT_JSON ?? "").trim();
    if (!saJson) {
      throw new HttpsError(
        "failed-precondition",
        "GOOGLE_SERVICE_ACCOUNT_JSON no configurado.",
      );
    }

    const payload = validateIncomePayload(request.data);
    const {key: businessKey, spreadsheetId} = resolveSpreadsheetTarget({
      businessId: payload.businessId,
      businessName: payload.businessName,
    });

    const sheets = await getSheetsClient(saJson);
    const ventasTitle = sheetTitleFromDate(payload.invoiceDate, "ventas");
    const gastosTitle = sheetTitleFromDate(payload.invoiceDate, "gastos");
    const ids = await listSheetIds(sheets, spreadsheetId);

    let created = false;
    let sheetId = ids.get(ventasTitle);
    if (sheetId === undefined) {
      sheetId = await createSheetWithHeaders(
        sheets,
        spreadsheetId,
        ventasTitle,
        "ventas",
      );
      created = true;
    }
    // Asegura pestaña de gastos del mismo mes (vacía) si no existe.
    if (!ids.has(gastosTitle)) {
      const gid = await createSheetWithHeaders(
        sheets,
        spreadsheetId,
        gastosTitle,
        "gastos",
      );
      await applyTableFormatting(
        sheets,
        spreadsheetId,
        gid,
        gastosTitle,
        2,
        "gastos",
        COL_COUNT,
      );
    }

    await removeTotalRowIfPresent(sheets, spreadsheetId, ventasTitle);
    await ensureHeaderRow(
      sheets,
      spreadsheetId,
      sheetId,
      ventasTitle,
      VENTAS_HEADERS,
    );
    await upsertDataRow(
      sheets,
      spreadsheetId,
      ventasTitle,
      buildIncomeRow(payload),
      VENTAS_RECEIPT_ID_COL,
      payload.receiptId,
    );

    const dataEnd = await writeTotalRow(
      sheets,
      spreadsheetId,
      ventasTitle,
      VENTAS_TOTAL_COL,
    );

    // Formato completo solo al crear la pestaña (acelera syncs siguientes).
    if (created) {
      await applyTableFormatting(
        sheets,
        spreadsheetId,
        sheetId,
        ventasTitle,
        Math.max(dataEnd, 2),
        "ventas",
        VENTAS_HEADERS.length,
      );
    }

    // Colorea «Cobro pendiente» en naranja (después del formateo de tabla).
    const notes = (payload.notes ?? "").trim();
    if (notes.toLowerCase().includes(STATUS_COBRO_PENDING.toLowerCase())) {
      const rowIndex = await findRowByReceiptIdCol(
        sheets,
        spreadsheetId,
        ventasTitle,
        VENTAS_RECEIPT_ID_COL,
        payload.receiptId,
      );
      if (rowIndex != null) {
        const coloredNotes = notes
          .toLowerCase()
          .startsWith(STATUS_COBRO_PENDING.toLowerCase())
          ? notes
          : buildStatusNotes("pending", notes, "cobro");
        await writeNotesStatusCell(
          sheets,
          spreadsheetId,
          sheetId,
          rowIndex,
          VENTAS_NOTAS_COL,
          coloredNotes,
        );
      }
    }

    return {
      status: "ok",
      sheetTitle: ventasTitle,
      businessKey,
      invoiceDate: payload.invoiceDate,
      rowsAppended: 1,
      spreadsheetId,
      formattedAsTable: true,
      createdSheet: created,
    };
    } catch (err) {
      if (err instanceof HttpsError) throw err;
      console.error("syncIncomeToSheet failed:", sheetsErrMessage(err));
      throw new HttpsError(
        "failed-precondition",
        `Sheets: ${sheetsErrMessage(err)}`,
      );
    }
  },
);

/**
 * Actualiza Notas de una venta: Cobro pendiente (naranja) → Saldado (verde).
 */
export const updateIncomeCollectionStatus = onCall(
  {region: "us-central1"},
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Se requiere autenticación.");
    }
    await assertActiveMember(request.auth.uid, DEFAULT_COMPANY);
    const saJson = serviceAccountJsonParam.value().trim();
    if (!saJson) {
      throw new HttpsError(
        "failed-precondition",
        "GOOGLE_SERVICE_ACCOUNT_JSON no configurado.",
      );
    }

    const raw = (request.data ?? {}) as Record<string, unknown>;
    const receiptId =
      typeof raw.receiptId === "string" ? raw.receiptId.trim() : "";
    const invoiceDate =
      typeof raw.invoiceDate === "string" ? raw.invoiceDate.trim() : "";
    const statusRaw =
      typeof raw.status === "string" ? raw.status.trim().toLowerCase() : "";
    const status: "pending" | "settled" =
      statusRaw === "settled" || statusRaw === "saldado"
        ? "settled"
        : "pending";
    const extraNotes =
      typeof raw.notes === "string" ? raw.notes : undefined;
    const remainingLabel =
      typeof raw.remainingLabel === "string"
        ? raw.remainingLabel.trim()
        : undefined;

    if (!receiptId || !invoiceDate) {
      throw new HttpsError(
        "invalid-argument",
        "receiptId e invoiceDate son obligatorios.",
      );
    }

    const {key: businessKey, spreadsheetId} = resolveSpreadsheetTarget({
      businessId:
        typeof raw.businessId === "string" ? raw.businessId.trim() : undefined,
      businessName:
        typeof raw.businessName === "string"
          ? raw.businessName.trim()
          : undefined,
    });

    const sheets = await getSheetsClient(saJson);
    const ventasTitle = sheetTitleFromDate(invoiceDate, "ventas");
    const ids = await listSheetIds(sheets, spreadsheetId);
    const sheetId = ids.get(ventasTitle);
    if (sheetId === undefined) {
      throw new HttpsError(
        "not-found",
        `No existe la pestaña ${ventasTitle}`,
      );
    }

    const rowIndex = await findRowByReceiptIdCol(
      sheets,
      spreadsheetId,
      ventasTitle,
      VENTAS_RECEIPT_ID_COL,
      receiptId,
    );
    if (rowIndex == null) {
      throw new HttpsError(
        "not-found",
        `No se encontró el ingreso ${receiptId} en ${ventasTitle}`,
      );
    }

    // Lee notas actuales para conservar el texto extra.
    const notesCell = await sheets.spreadsheets.values.get({
      spreadsheetId,
      range: `'${ventasTitle}'!I${rowIndex + 1}`,
    });
    const current = String(notesCell.data.values?.[0]?.[0] ?? "");
    const notes = buildStatusNotes(
      status,
      extraNotes ?? current,
      "cobro",
      status === "pending" ? remainingLabel : undefined,
    );

    await writeNotesStatusCell(
      sheets,
      spreadsheetId,
      sheetId,
      rowIndex,
      VENTAS_NOTAS_COL,
      notes,
    );

    return {
      status: "ok",
      businessKey,
      sheetTitle: ventasTitle,
      receiptId,
      collectionStatus: status,
      notes,
    };
  },
);

/**
 * Actualiza Notas de un gasto: Por pagar (naranja) → Saldado (verde).
 */
export const updateExpensePayableStatus = onCall(
  {region: "us-central1"},
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Se requiere autenticación.");
    }
    await assertActiveMember(request.auth.uid, DEFAULT_COMPANY);
    const saJson = serviceAccountJsonParam.value().trim();
    if (!saJson) {
      throw new HttpsError(
        "failed-precondition",
        "GOOGLE_SERVICE_ACCOUNT_JSON no configurado.",
      );
    }

    const raw = (request.data ?? {}) as Record<string, unknown>;
    const receiptId =
      typeof raw.receiptId === "string" ? raw.receiptId.trim() : "";
    const invoiceDate =
      typeof raw.invoiceDate === "string" ? raw.invoiceDate.trim() : "";
    const statusRaw =
      typeof raw.status === "string" ? raw.status.trim().toLowerCase() : "";
    const status: "pending" | "settled" =
      statusRaw === "settled" || statusRaw === "saldado"
        ? "settled"
        : "pending";
    const extraNotes =
      typeof raw.notes === "string" ? raw.notes : undefined;
    const remainingLabel =
      typeof raw.remainingLabel === "string"
        ? raw.remainingLabel.trim()
        : undefined;

    if (!receiptId || !invoiceDate) {
      throw new HttpsError(
        "invalid-argument",
        "receiptId e invoiceDate son obligatorios.",
      );
    }

    const {key: businessKey, spreadsheetId} = resolveSpreadsheetTarget({
      businessId:
        typeof raw.businessId === "string" ? raw.businessId.trim() : undefined,
      businessName:
        typeof raw.businessName === "string"
          ? raw.businessName.trim()
          : undefined,
    });

    const sheets = await getSheetsClient(saJson);
    const gastosTitle = sheetTitleFromDate(invoiceDate, "gastos");
    const ids = await listSheetIds(sheets, spreadsheetId);
    const sheetId = ids.get(gastosTitle);
    if (sheetId === undefined) {
      throw new HttpsError(
        "not-found",
        `No existe la pestaña ${gastosTitle}`,
      );
    }

    const rowIndex = await findRowByReceiptIdCol(
      sheets,
      spreadsheetId,
      gastosTitle,
      "R",
      receiptId,
    );
    if (rowIndex == null) {
      throw new HttpsError(
        "not-found",
        `No se encontró el gasto ${receiptId} en ${gastosTitle}`,
      );
    }

    const notesCell = await sheets.spreadsheets.values.get({
      spreadsheetId,
      range: `'${gastosTitle}'!Q${rowIndex + 1}`,
    });
    const current = String(notesCell.data.values?.[0]?.[0] ?? "");
    const notes = buildStatusNotes(
      status,
      extraNotes ?? current,
      "por_pagar",
      status === "pending" ? remainingLabel : undefined,
    );

    await writeNotesStatusCell(
      sheets,
      spreadsheetId,
      sheetId,
      rowIndex,
      GASTOS_NOTAS_COL,
      notes,
    );

    // Abierta → rojo con saldo; saldada → verde.
    const formaPagoLabel =
      status === "settled"
        ? STATUS_SETTLED
        : remainingLabel
          ? `${STATUS_POR_PAGAR} · ${remainingLabel}`
          : STATUS_POR_PAGAR;
    await writeFormaPagoDebtCell(
      sheets,
      spreadsheetId,
      sheetId,
      rowIndex,
      status === "settled",
      formaPagoLabel,
    );

    return {
      status: "ok",
      businessKey,
      sheetTitle: gastosTitle,
      receiptId,
      payableStatus: status,
      notes,
    };
  },
);

const MIGRATE_BUSINESSES = [
  {businessId: "biz_comidas", businessName: "Pepsi", altIds: ["biz_pepsi"]},
  {
    businessId: "biz_tortilleria",
    businessName: "Tortillería",
    altIds: [] as string[],
  },
  {businessId: "biz_sigua", businessName: "Sigua", altIds: [] as string[]},
] as const;

const INVENTARIO_STOCK_HEADERS = [
  "Producto",
  "Unidad",
  "Stock",
  "Minimo",
  "Categoria",
  "Activo",
  "ItemId",
  "Actualizado",
] as const;

/**
 * Limpia filas de datos (deja encabezados) en pestañas gastos/ventas
 * e Inventario; oculta logs mensuales «Mes Año inventario».
 * Usado por wipeFinanceHttp.
 */
export async function clearAllBusinessSheetDataRows(): Promise<{
  cleared: Array<{businessKey: string; tabs: string[]}>;
  archivedInventoryLogs: Array<{businessKey: string; tabs: string[]}>;
}> {
  const saJson =
    serviceAccountJsonParam.value().trim() ||
    (process.env.GOOGLE_SERVICE_ACCOUNT_JSON ?? "").trim();
  if (!saJson) {
    throw new Error("GOOGLE_SERVICE_ACCOUNT_JSON no configurado.");
  }
  const sheets = await getSheetsClient(saJson);
  const cleared: Array<{businessKey: string; tabs: string[]}> = [];
  const archivedInventoryLogs: Array<{businessKey: string; tabs: string[]}> =
    [];

  for (const hint of MIGRATE_BUSINESSES) {
    const {key: businessKey, spreadsheetId} = resolveSpreadsheetTarget({
      businessId: hint.businessId,
      businessName: hint.businessName,
    });
    const ids = await listSheetIds(sheets, spreadsheetId);
    const tabs: string[] = [];
    const archived: string[] = [];
    const hideRequests: sheets_v4.Schema$Request[] = [];

    for (const [title, sheetId] of ids.entries()) {
      const lower = title.toLowerCase();

      // Logs mensuales → ocultar (queda solo «Inventario»).
      if (
        lower.endsWith(" inventario") &&
        !title.startsWith("_Archivo")
      ) {
        hideRequests.push({
          updateSheetProperties: {
            properties: {
              sheetId,
              title: `_Archivo · ${title}`.slice(0, 100),
              hidden: true,
            },
            fields: "title,hidden",
          },
        });
        archived.push(title);
        continue;
      }

      if (title === "Inventario") {
        await sheets.spreadsheets.values.clear({
          spreadsheetId,
          range: `'${title}'!A2:H1000`,
        });
        await writeHeaders(
          sheets,
          spreadsheetId,
          title,
          INVENTARIO_STOCK_HEADERS,
        );
        tabs.push(title);
        continue;
      }

      if (!lower.includes("gastos") && !lower.includes("ventas")) continue;
      const isVentas = lower.includes("ventas");
      const endCol = isVentas ? VENTAS_RECEIPT_ID_COL : "R";
      await removeTotalRowIfPresent(sheets, spreadsheetId, title);
      await sheets.spreadsheets.values.clear({
        spreadsheetId,
        range: `'${title}'!A2:${endCol}1000`,
      });
      await writeHeaders(
        sheets,
        spreadsheetId,
        title,
        isVentas ? VENTAS_HEADERS : RECEIPT_HEADERS,
      );
      tabs.push(title);
    }

    if (hideRequests.length) {
      await sheets.spreadsheets.batchUpdate({
        spreadsheetId,
        requestBody: {requests: hideRequests},
      });
    }

    cleared.push({businessKey, tabs});
    archivedInventoryLogs.push({businessKey, tabs: archived});
  }
  return {cleared, archivedInventoryLogs};
}

/**
 * Actualiza encabezados de Ventas en los 3 Sheets y reescribe filas
 * desde `companies/{company}/incomes` (no anulados).
 */
export async function migrateAllVentasSheetsFromFirestore(
  db: Firestore,
  companyId = "company_demo_hn",
): Promise<{results: Array<Record<string, unknown>>}> {
  const saJson =
    serviceAccountJsonParam.value().trim() ||
    (process.env.GOOGLE_SERVICE_ACCOUNT_JSON ?? "").trim();
  if (!saJson) {
    throw new Error("GOOGLE_SERVICE_ACCOUNT_JSON no configurado.");
  }

  const snap = await db.collection(`companies/${companyId}/incomes`).get();
  const byBusiness = new Map<string, Array<Record<string, unknown> & {id: string}>>();
  for (const doc of snap.docs) {
    const data = doc.data();
    if (data["voidedAt"] != null) continue;
    const bid = String(data["businessId"] ?? "");
    const list = byBusiness.get(bid) ?? [];
    list.push({id: doc.id, ...data});
    byBusiness.set(bid, list);
  }

  const results: Array<Record<string, unknown>> = [];

  for (const hint of MIGRATE_BUSINESSES) {
    const {key: businessKey, spreadsheetId} = resolveSpreadsheetTarget({
      businessId: hint.businessId,
      businessName: hint.businessName,
    });
    const sheets = await getSheetsClient(saJson);
    const ids = await listSheetIds(sheets, spreadsheetId);

    // Asegura pestaña del mes actual.
    const nowIso = new Date().toISOString().slice(0, 10);
    const currentVentas = sheetTitleFromDate(nowIso, "ventas");
    if (!ids.has(currentVentas)) {
      await createSheetWithHeaders(
        sheets,
        spreadsheetId,
        currentVentas,
        "ventas",
      );
      ids.set(currentVentas, -1);
    }

    const ventasTitles = [...ids.keys()].filter((t) =>
      t.toLowerCase().includes("ventas"),
    );

    for (const title of ventasTitles) {
      let sheetId = ids.get(title);
      if (sheetId == null || sheetId < 0) {
        const refreshed = await listSheetIds(sheets, spreadsheetId);
        sheetId = refreshed.get(title);
      }
      if (sheetId == null) continue;

      await removeTotalRowIfPresent(sheets, spreadsheetId, title);
      await writeHeaders(sheets, spreadsheetId, title, VENTAS_HEADERS);
      // Limpia datos viejos (columnas cortas) para reescribir con formato nuevo.
      await sheets.spreadsheets.values.clear({
        spreadsheetId,
        range: `'${title}'!A2:N500`,
      });
      await applyTableFormatting(
        sheets,
        spreadsheetId,
        sheetId,
        title,
        2,
        "ventas",
        VENTAS_HEADERS.length,
      );
    }

    const docs = [
      ...(byBusiness.get(hint.businessId) ?? []),
      ...hint.altIds.flatMap((alt) => byBusiness.get(alt) ?? []),
    ];

    let upserted = 0;
    for (const d of docs) {
      const invoiceDateRaw = String(d["invoiceDate"] ?? "");
      const invoiceDate = invoiceDateRaw.slice(0, 10);
      if (!/^\d{4}-\d{2}-\d{2}$/.test(invoiceDate)) continue;

      const cliente = String(d["cliente"] ?? "").trim();
      if (!cliente) continue;

      const exempt = Number(d["exemptCents"] ?? 0) / 100;
      const g15 = Number(d["taxed15Cents"] ?? 0) / 100;
      const g18 = Number(d["taxed18Cents"] ?? 0) / 100;
      const discount = Number(d["discountCents"] ?? 0) / 100;
      const isv15 = Math.round(g15 * 15) / 100;
      const isv18 = Math.round(g18 * 18) / 100;
      const total =
        Number(d["totalCents"] ?? 0) / 100 ||
        exempt + g15 + g18 + isv15 + isv18 - discount;

      const payload: SyncIncomePayload = {
        receiptId: String(d.id),
        invoiceDate,
        businessId: hint.businessId,
        businessName: String(d["businessName"] ?? hint.businessName),
        cliente,
        numeroFactura: String(d["invoiceNumber"] ?? ""),
        descripcion: String(d["description"] ?? ""),
        valorExento: exempt,
        valorGravado15: g15,
        valorGravado18: g18,
        isv15,
        isv18,
        descuento: discount,
        total,
        attachmentUrl:
          typeof d["attachmentUrl"] === "string"
            ? (d["attachmentUrl"] as string)
            : undefined,
        notes: typeof d["notes"] === "string" ? (d["notes"] as string) : undefined,
      };

      const ventasTitle = sheetTitleFromDate(invoiceDate, "ventas");
      let sheetId = (await listSheetIds(sheets, spreadsheetId)).get(ventasTitle);
      let created = false;
      if (sheetId === undefined) {
        sheetId = await createSheetWithHeaders(
          sheets,
          spreadsheetId,
          ventasTitle,
          "ventas",
        );
        created = true;
      }
      await removeTotalRowIfPresent(sheets, spreadsheetId, ventasTitle);
      await ensureHeaderRow(
        sheets,
        spreadsheetId,
        sheetId,
        ventasTitle,
        VENTAS_HEADERS,
      );
      await upsertDataRow(
        sheets,
        spreadsheetId,
        ventasTitle,
        buildIncomeRow(payload),
        VENTAS_RECEIPT_ID_COL,
        payload.receiptId,
      );
      const dataEnd = await writeTotalRow(
        sheets,
        spreadsheetId,
        ventasTitle,
        VENTAS_TOTAL_COL,
      );
      if (created) {
        await applyTableFormatting(
          sheets,
          spreadsheetId,
          sheetId,
          ventasTitle,
          Math.max(dataEnd, 2),
          "ventas",
          VENTAS_HEADERS.length,
        );
      }
      upserted++;
    }

    results.push({
      businessKey,
      spreadsheetId,
      headerColumns: VENTAS_HEADERS.length,
      ventasTabs: ventasTitles,
      upserted,
    });
  }

  return {results};
}
