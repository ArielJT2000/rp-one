import {HttpsError, onCall} from "firebase-functions/v2/https";
import type {sheets_v4} from "googleapis";

import {assertActiveMember} from "../auth/member";
import {
  getSheetsClient,
  listSheetIds,
  readServiceAccountJson,
  resolveSpreadsheetTarget,
  sheetTitleFromDate,
} from "./syncReceipt";

const DEFAULT_COMPANY = "company_demo_hn";
const STOCK_TITLE = "Inventario";

/** Columnas de la pestaña fija de stock. */
export const INVENTORY_STOCK_HEADERS = [
  "Producto",
  "Unidad",
  "Stock",
  "Minimo",
  "Categoria",
  "Activo",
  "ItemId",
  "Actualizado",
];

/** Columnas del log mensual de movimientos. */
export const INVENTORY_MOVE_HEADERS = [
  "Fecha",
  "Producto",
  "Tipo",
  "Cantidad",
  "Unidad",
  "Motivo",
  "Nota",
  "Stock resultante",
  "Usuario",
  "ItemId",
  "MovementId",
];

const ITEM_ID_COL = "G"; // Inventario!G = ItemId
const MOVE_ID_COL = "K"; // movimientos!K = MovementId

function clampStr(value: string, max: number): string {
  return value.length <= max ? value : value.slice(0, max);
}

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

async function ensureSheetWithHeaders(
  sheets: sheets_v4.Sheets,
  spreadsheetId: string,
  title: string,
  headers: string[],
): Promise<number> {
  const ids = await listSheetIds(sheets, spreadsheetId);
  let sheetId = ids.get(title);
  if (sheetId === undefined) {
    const addResp = await sheets.spreadsheets.batchUpdate({
      spreadsheetId,
      requestBody: {
        requests: [{addSheet: {properties: {title}}}],
      },
    });
    sheetId = addResp.data.replies?.[0]?.addSheet?.properties?.sheetId ?? 0;
    await sheets.spreadsheets.values.update({
      spreadsheetId,
      range: `'${title}'!A1`,
      valueInputOption: "USER_ENTERED",
      requestBody: {values: [headers]},
    });
  } else {
    // Si la hoja existe pero está vacía, escribe encabezados.
    const probe = await sheets.spreadsheets.values.get({
      spreadsheetId,
      range: `'${title}'!A1:A1`,
    });
    if (!probe.data.values?.length) {
      await sheets.spreadsheets.values.update({
        spreadsheetId,
        range: `'${title}'!A1`,
        valueInputOption: "USER_ENTERED",
        requestBody: {values: [headers]},
      });
    }
  }
  return sheetId;
}

async function findRowById(
  sheets: sheets_v4.Sheets,
  spreadsheetId: string,
  title: string,
  idColumn: string,
  id: string,
): Promise<number | null> {
  const col = await sheets.spreadsheets.values.get({
    spreadsheetId,
    range: `'${title}'!${idColumn}:${idColumn}`,
  });
  const values = col.data.values ?? [];
  for (let i = 0; i < values.length; i++) {
    const cell = String(values[i]?.[0] ?? "").trim();
    if (cell === id) return i; // 0-based sheet row index
  }
  return null;
}

function stockRow(item: {
  name: string;
  unit: string;
  quantityOnHand: number;
  reorderLevel: number;
  category: string;
  active: boolean;
  itemId: string;
  updatedAtIso: string;
}): (string | number)[] {
  return [
    item.name,
    item.unit,
    item.quantityOnHand,
    item.reorderLevel,
    item.category,
    item.active ? "Sí" : "No",
    item.itemId,
    item.updatedAtIso,
  ];
}

/**
 * Upsert stock en pestaña "Inventario" + append movimiento en "Mes Año inventario".
 */
export const syncInventoryToSheet = onCall(
  {region: "us-central1"},
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Se requiere autenticación.");
    }
    await assertActiveMember(request.auth.uid, DEFAULT_COMPANY);

    const saJson = readServiceAccountJson();
    if (!saJson) {
      throw new HttpsError(
        "failed-precondition",
        "GOOGLE_SERVICE_ACCOUNT_JSON no configurado.",
      );
    }

    const data = (request.data ?? {}) as Record<string, unknown>;
    const businessId = clampStr(
      typeof data.businessId === "string" ? data.businessId.trim() : "",
      64,
    );
    const businessName = clampStr(
      typeof data.businessName === "string" ? data.businessName.trim() : "",
      120,
    );
    const itemId = clampStr(
      typeof data.itemId === "string" ? data.itemId.trim() : "",
      128,
    );
    const name = clampStr(
      typeof data.name === "string" ? data.name.trim() : "",
      200,
    );
    const unit = clampStr(
      typeof data.unit === "string" ? data.unit.trim() : "und",
      32,
    );
    const quantityOnHand = Number(data.quantityOnHand ?? 0);
    const reorderLevel = Number(data.reorderLevel ?? 0);
    const category = clampStr(
      typeof data.category === "string" ? data.category.trim() : "",
      120,
    );
    const active = data.active !== false;
    const updatedAtIso = clampStr(
      typeof data.updatedAtIso === "string"
        ? data.updatedAtIso.trim()
        : new Date().toISOString().slice(0, 10),
      32,
    );

    if (!businessId || !itemId || !name) {
      throw new HttpsError(
        "invalid-argument",
        "businessId, itemId y name son obligatorios.",
      );
    }
    if (!Number.isFinite(quantityOnHand) || quantityOnHand < 0) {
      throw new HttpsError("invalid-argument", "quantityOnHand inválido.");
    }

    // Solo Pepsi / Tortillería tienen inventario en app.
    if (
      businessId !== "biz_comidas" &&
      businessId !== "biz_pepsi" &&
      businessId !== "biz_tortilleria"
    ) {
      throw new HttpsError(
        "failed-precondition",
        "Inventario en Sheets solo para Pepsi y Tortillería.",
      );
    }

    const {key: businessKey, spreadsheetId} = resolveSpreadsheetTarget({
      businessId,
      businessName,
    });
    const sheets = await getSheetsClient(saJson);

    await ensureSheetWithHeaders(
      sheets,
      spreadsheetId,
      STOCK_TITLE,
      INVENTORY_STOCK_HEADERS,
    );

    const stockValues = stockRow({
      name,
      unit,
      quantityOnHand,
      reorderLevel: Number.isFinite(reorderLevel) ? reorderLevel : 0,
      category,
      active,
      itemId,
      updatedAtIso,
    });

    const existingRow = await findRowById(
      sheets,
      spreadsheetId,
      STOCK_TITLE,
      ITEM_ID_COL,
      itemId,
    );
    if (existingRow == null) {
      await sheets.spreadsheets.values.append({
        spreadsheetId,
        range: `'${STOCK_TITLE}'!A:H`,
        valueInputOption: "USER_ENTERED",
        insertDataOption: "INSERT_ROWS",
        requestBody: {values: [stockValues]},
      });
    } else {
      const rowNum = existingRow + 1;
      await sheets.spreadsheets.values.update({
        spreadsheetId,
        range: `'${STOCK_TITLE}'!A${rowNum}:H${rowNum}`,
        valueInputOption: "USER_ENTERED",
        requestBody: {values: [stockValues]},
      });
    }

    let movementSheetTitle: string | null = null;
    const hasMovement =
      typeof data.movementId === "string" && data.movementId.trim().length > 0;
    if (hasMovement) {
      const movementId = clampStr(String(data.movementId).trim(), 128);
      const moveType = clampStr(
        typeof data.moveType === "string" ? data.moveType.trim() : "",
        32,
      );
      const moveQty = Number(data.moveQuantity ?? 0);
      const reason = clampStr(
        typeof data.reason === "string" ? data.reason.trim() : "",
        200,
      );
      const note = clampStr(
        typeof data.note === "string" ? data.note.trim() : "",
        2000,
      );
      const userLabel = clampStr(
        typeof data.userLabel === "string" ? data.userLabel.trim() : "",
        120,
      );
      const moveDateIso = clampStr(
        typeof data.moveDateIso === "string"
          ? data.moveDateIso.trim()
          : updatedAtIso.slice(0, 10),
        32,
      );
      if (!Number.isFinite(moveQty) || moveQty <= 0) {
        throw new HttpsError("invalid-argument", "moveQuantity inválido.");
      }

      movementSheetTitle = sheetTitleFromDate(moveDateIso, "inventario");
      await ensureSheetWithHeaders(
        sheets,
        spreadsheetId,
        movementSheetTitle,
        INVENTORY_MOVE_HEADERS,
      );

      const already = await findRowById(
        sheets,
        spreadsheetId,
        movementSheetTitle,
        MOVE_ID_COL,
        movementId,
      );
      if (already == null) {
        const typeLabel =
          moveType === "in"
            ? "Entrada"
            : moveType === "out"
              ? "Salida"
              : moveType === "adjust"
                ? "Ajuste"
                : moveType;
        await sheets.spreadsheets.values.append({
          spreadsheetId,
          range: `'${movementSheetTitle}'!A:K`,
          valueInputOption: "USER_ENTERED",
          insertDataOption: "INSERT_ROWS",
          requestBody: {
            values: [
              [
                isoDateToSheetSerial(moveDateIso),
                name,
                typeLabel,
                moveQty,
                unit,
                reason,
                note,
                quantityOnHand,
                userLabel,
                itemId,
                movementId,
              ],
            ],
          },
        });
      }
    }

    return {
      status: "ok",
      businessKey,
      spreadsheetId,
      stockSheet: STOCK_TITLE,
      movementSheet: movementSheetTitle,
      upsertedItemId: itemId,
    };
  },
);
