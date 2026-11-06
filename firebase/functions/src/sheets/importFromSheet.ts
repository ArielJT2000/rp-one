import {randomUUID} from "crypto";
import {FieldValue, getFirestore} from "firebase-admin/firestore";
import {HttpsError, onCall} from "firebase-functions/v2/https";
import {onSchedule} from "firebase-functions/v2/scheduler";
import type {sheets_v4} from "googleapis";

import {assertActiveMember, assertRole} from "../auth/member";
import {
  ensureMonthFinanceTabs,
  getSheetsClient,
  listSheetIds,
  readServiceAccountJson,
  resolveSpreadsheetTarget,
  sheetTitleFromDate,
  type SheetBusinessKey,
} from "./syncReceipt";

const DEFAULT_COMPANY = "company_demo_hn";
const STOCK_TITLE = "Inventario";

const BUSINESSES = [
  {businessId: "biz_comidas", businessName: "Pepsi", hasInventory: true},
  {
    businessId: "biz_tortilleria",
    businessName: "Tortillería",
    hasInventory: true,
  },
  {businessId: "biz_sigua", businessName: "Sigua", hasInventory: false},
] as const;

export type ImportCounts = {
  updated: number;
  created: number;
  skipped: number;
};

function emptyCounts(): ImportCounts {
  return {updated: 0, created: 0, skipped: 0};
}

function addCounts(a: ImportCounts, b: ImportCounts): ImportCounts {
  return {
    updated: a.updated + b.updated,
    created: a.created + b.created,
    skipped: a.skipped + b.skipped,
  };
}

function cell(row: unknown[], index: number): string {
  const v = row[index];
  if (v == null) return "";
  return String(v).trim();
}

function parseMoneyToCents(raw: unknown): number {
  if (typeof raw === "number" && Number.isFinite(raw)) {
    return Math.round(raw * 100);
  }
  if (typeof raw === "string" && raw.trim() !== "") {
    const cleaned = raw.replace(/[^\d.,-]/g, "").replace(/,/g, "");
    const n = Number(cleaned);
    if (Number.isFinite(n)) return Math.round(n * 100);
  }
  return 0;
}

function parseQty(raw: unknown): number {
  if (typeof raw === "number" && Number.isFinite(raw)) return raw;
  if (typeof raw === "string" && raw.trim() !== "") {
    const n = Number(raw.replace(/,/g, ""));
    if (Number.isFinite(n)) return n;
  }
  return 0;
}

/** Serial de Sheets (días desde 1899-12-30) o texto → YYYY-MM-DD. */
function parseSheetDate(raw: unknown, fallbackIso: string): string {
  if (typeof raw === "number" && Number.isFinite(raw)) {
    const utc = Date.UTC(1899, 11, 30) + Math.round(raw) * 86400000;
    const d = new Date(utc);
    const y = d.getUTCFullYear();
    const m = String(d.getUTCMonth() + 1).padStart(2, "0");
    const day = String(d.getUTCDate()).padStart(2, "0");
    return `${y}-${m}-${day}`;
  }
  if (typeof raw === "string" && raw.trim()) {
    const t = raw.trim();
    if (/^\d{4}-\d{2}-\d{2}/.test(t)) return t.slice(0, 10);
    const mdy = /^(\d{1,2})[\/\-.](\d{1,2})[\/\-.](\d{4})$/.exec(t);
    if (mdy) {
      const a = Number(mdy[1]);
      const b = Number(mdy[2]);
      const y = mdy[3];
      // Preferir d/m/y (HN)
      const day = a > 12 ? a : b > 12 ? b : a;
      const month = a > 12 ? b : a;
      return `${y}-${String(month).padStart(2, "0")}-${String(day).padStart(2, "0")}`;
    }
  }
  return fallbackIso;
}

function yearMonthToIsoMid(yearMonth?: string): string {
  if (yearMonth && /^\d{4}-\d{2}$/.test(yearMonth.trim())) {
    return `${yearMonth.trim()}-15`;
  }
  return new Date().toISOString().slice(0, 10);
}

function mapArea(label: string): string {
  const t = label.trim().toLowerCase();
  if (t.includes("admin")) return "administracion";
  if (t.includes("manten")) return "mantenimiento";
  if (t.includes("geren")) return "gerencia";
  return "produccion";
}

function mapCategory(label: string): string {
  const t = label.trim().toLowerCase();
  const map: Record<string, string> = {
    maseca: "maseca",
    combustible: "combustible",
    gas: "gas",
    "horas extras": "horasExtras",
    bolsas: "bolsas",
    planilla: "planilla",
    alquiler: "alquiler",
    reparación: "reparacion",
    reparacion: "reparacion",
    herramientas: "herramientas",
    "materia prima": "materiaPrima",
    servicios: "servicios",
    mantenimiento: "mantenimiento",
    otros: "otros",
  };
  return map[t] ?? "otros";
}

function mapPaymentMethod(label: string): string {
  const t = label.trim().toLowerCase();
  if (t.includes("transf")) return "transferencia";
  if (t.includes("crédit") || t.includes("credit") || t.includes("pagar")) {
    return "porPagar";
  }
  return "efectivo";
}

function notesSuggestPending(notes: string, kind: "cobro" | "pagar"): boolean {
  const t = notes.toLowerCase();
  if (t.includes("saldado")) return false;
  if (kind === "cobro") return t.includes("cobro pendiente") || t.includes("pendiente");
  return t.includes("por pagar") || t.includes("crédito") || t.includes("credito");
}

function mapMoveType(label: string): "in" | "out" | "adjust" {
  const t = label.trim().toLowerCase();
  if (t.startsWith("sal") || t === "out") return "out";
  if (t.startsWith("aj") || t === "adjust") return "adjust";
  return "in";
}

async function readSheetRows(
  sheets: sheets_v4.Sheets,
  spreadsheetId: string,
  title: string,
  endCol: string,
): Promise<unknown[][]> {
  const resp = await sheets.spreadsheets.values.get({
    spreadsheetId,
    range: `'${title}'!A2:${endCol}`,
    valueRenderOption: "UNFORMATTED_VALUE",
  });
  return (resp.data.values ?? []) as unknown[][];
}

async function writeCell(
  sheets: sheets_v4.Sheets,
  spreadsheetId: string,
  title: string,
  colLetter: string,
  row1Based: number,
  value: string,
): Promise<void> {
  await sheets.spreadsheets.values.update({
    spreadsheetId,
    range: `'${title}'!${colLetter}${row1Based}`,
    valueInputOption: "USER_ENTERED",
    requestBody: {values: [[value]]},
  });
}

/**
 * Importa ventas o gastos de una pestaña mensual → Firestore.
 * No dispara push de vuelta a Sheets.
 */
export async function importFinanceTab(opts: {
  businessId: string;
  businessName: string;
  kind: "ventas" | "gastos";
  yearMonth?: string;
  companyId?: string;
}): Promise<ImportCounts & {sheetTitle: string; spreadsheetId: string; businessKey: SheetBusinessKey}> {
  const companyId = opts.companyId ?? DEFAULT_COMPANY;
  const saJson = readServiceAccountJson();
  if (!saJson) {
    throw new HttpsError(
      "failed-precondition",
      "GOOGLE_SERVICE_ACCOUNT_JSON no configurado.",
    );
  }

  const {key: businessKey, spreadsheetId} = resolveSpreadsheetTarget({
    businessId: opts.businessId,
    businessName: opts.businessName,
  });
  const sheets = await getSheetsClient(saJson);
  const mid = yearMonthToIsoMid(opts.yearMonth);
  const sheetTitle = sheetTitleFromDate(mid, opts.kind);
  const ids = await listSheetIds(sheets, spreadsheetId);
  if (!ids.has(sheetTitle)) {
    return {
      ...emptyCounts(),
      skipped: 0,
      sheetTitle,
      spreadsheetId,
      businessKey,
    };
  }

  const counts = emptyCounts();
  const db = getFirestore();
  const nowIso = new Date().toISOString();

  if (opts.kind === "ventas") {
    const rows = await readSheetRows(
      sheets,
      spreadsheetId,
      sheetTitle,
      "N",
    );
    for (let i = 0; i < rows.length; i++) {
      const row = rows[i] ?? [];
      // Skip TOTAL row
      const first = cell(row, 0).toUpperCase();
      if (first === "TOTAL" || first.startsWith("TOTAL")) {
        counts.skipped++;
        continue;
      }
      const cliente = cell(row, 0);
      if (!cliente) {
        counts.skipped++;
        continue;
      }
      let receiptId = cell(row, 13);
      const isNew = !receiptId;
      if (isNew) {
        receiptId = randomUUID();
        await writeCell(sheets, spreadsheetId, sheetTitle, "N", i + 2, receiptId);
      }

      const invoiceDate = parseSheetDate(row[1], mid.slice(0, 10));
      const invoiceNumber = cell(row, 2);
      const description = cell(row, 3);
      const exemptCents = parseMoneyToCents(row[4]);
      const taxed15Cents = parseMoneyToCents(row[5]);
      const taxed18Cents = parseMoneyToCents(row[6]);
      const discountCents = parseMoneyToCents(row[9]);
      const totalFromSheet = parseMoneyToCents(row[10]);
      const isv15 = Math.round(taxed15Cents * 0.15);
      const isv18 = Math.round(taxed18Cents * 0.18);
      const totalCents =
        totalFromSheet ||
        exemptCents + taxed15Cents + isv15 + taxed18Cents + isv18 - discountCents;
      const attachmentUrl = cell(row, 11) || undefined;
      const notes = cell(row, 12) || undefined;
      const isPendingCollection = notes
        ? notesSuggestPending(notes, "cobro")
        : false;

      const ref = db
        .collection("companies")
        .doc(companyId)
        .collection("incomes")
        .doc(receiptId);
      const existing = await ref.get();
      const payload: Record<string, unknown> = {
        id: receiptId,
        businessId: opts.businessId,
        businessName: opts.businessName,
        cliente,
        invoiceNumber,
        invoiceDate: `${invoiceDate}T12:00:00.000`,
        description,
        exemptCents,
        taxed15Cents,
        taxed18Cents,
        discountCents,
        isvCents: isv15 + isv18,
        totalCents,
        isPendingCollection,
        source: "sheet",
        syncedFromSheetAt: FieldValue.serverTimestamp(),
      };
      if (attachmentUrl) payload.attachmentUrl = attachmentUrl;
      if (notes) payload.notes = notes;
      if (!existing.exists) {
        payload.createdAt = nowIso;
        payload.payments = [];
        await ref.set(payload);
        counts.created++;
      } else {
        await ref.set(payload, {merge: true});
        counts.updated++;
      }
    }
  } else {
    const rows = await readSheetRows(
      sheets,
      spreadsheetId,
      sheetTitle,
      "R",
    );
    for (let i = 0; i < rows.length; i++) {
      const row = rows[i] ?? [];
      const first = cell(row, 0).toUpperCase();
      if (first === "TOTAL" || first.startsWith("TOTAL")) {
        counts.skipped++;
        continue;
      }
      const proveedor = cell(row, 3);
      if (!proveedor && !cell(row, 6)) {
        counts.skipped++;
        continue;
      }
      let receiptId = cell(row, 17);
      const isNew = !receiptId;
      if (isNew) {
        receiptId = randomUUID();
        await writeCell(sheets, spreadsheetId, sheetTitle, "R", i + 2, receiptId);
      }

      const areaLabel = cell(row, 1);
      const categoriaLabel = cell(row, 2);
      const producto = cell(row, 4);
      const invoiceDate = parseSheetDate(row[5], mid.slice(0, 10));
      const invoiceNumber = cell(row, 6);
      const formaPagoLabel = cell(row, 7);
      const exemptCents = parseMoneyToCents(row[8]);
      const taxed15Cents = parseMoneyToCents(row[9]);
      const taxed18Cents = parseMoneyToCents(row[10]);
      const discountCents = parseMoneyToCents(row[13]);
      const totalFromSheet = parseMoneyToCents(row[14]);
      const isv15 = Math.round(taxed15Cents * 0.15);
      const isv18 = Math.round(taxed18Cents * 0.18);
      const totalCents =
        totalFromSheet ||
        exemptCents + taxed15Cents + isv15 + taxed18Cents + isv18 - discountCents;
      const attachmentUrl = cell(row, 15) || undefined;
      const notes = cell(row, 16) || undefined;
      const paymentMethod = mapPaymentMethod(formaPagoLabel);
      const isPayable =
        paymentMethod === "porPagar" ||
        (notes ? notesSuggestPending(notes, "pagar") : false);

      const ref = db
        .collection("companies")
        .doc(companyId)
        .collection("expenses")
        .doc(receiptId);
      const existing = await ref.get();
      const payload: Record<string, unknown> = {
        id: receiptId,
        businessId: opts.businessId,
        businessName: opts.businessName,
        supplierName: proveedor || "Sin proveedor",
        invoiceNumber,
        invoiceDate: `${invoiceDate}T12:00:00.000`,
        area: mapArea(areaLabel),
        category: mapCategory(categoriaLabel),
        paymentMethod,
        product: producto,
        exemptCents,
        taxed15Cents,
        taxed18Cents,
        discountCents,
        totalCents,
        isPayable,
        attachmentLabel: "",
        isPdf: false,
        source: "sheet",
        syncedFromSheetAt: FieldValue.serverTimestamp(),
      };
      if (attachmentUrl) payload.attachmentUrl = attachmentUrl;
      if (notes) payload.notes = notes;
      if (!existing.exists) {
        payload.createdAt = nowIso;
        payload.payments = [];
        payload.lines = [];
        await ref.set(payload);
        counts.created++;
      } else {
        await ref.set(payload, {merge: true});
        counts.updated++;
      }
    }
  }

  return {...counts, sheetTitle, spreadsheetId, businessKey};
}

/**
 * Importa pestaña Inventario (stock) + log mensual de movimientos.
 * Stock solo desde Inventario; el log no recalcula quantityOnHand.
 */
export async function importInventoryTabs(opts: {
  businessId: string;
  businessName: string;
  yearMonth?: string;
  companyId?: string;
}): Promise<{
  stock: ImportCounts;
  movements: ImportCounts;
  spreadsheetId: string;
  businessKey: SheetBusinessKey;
  stockSheet: string;
  movementSheet: string | null;
}> {
  const companyId = opts.companyId ?? DEFAULT_COMPANY;
  if (
    opts.businessId !== "biz_comidas" &&
    opts.businessId !== "biz_pepsi" &&
    opts.businessId !== "biz_tortilleria"
  ) {
    throw new HttpsError(
      "failed-precondition",
      "Inventario solo para Pepsi y Tortillería.",
    );
  }

  const saJson = readServiceAccountJson();
  if (!saJson) {
    throw new HttpsError(
      "failed-precondition",
      "GOOGLE_SERVICE_ACCOUNT_JSON no configurado.",
    );
  }

  const {key: businessKey, spreadsheetId} = resolveSpreadsheetTarget({
    businessId: opts.businessId,
    businessName: opts.businessName,
  });
  const sheets = await getSheetsClient(saJson);
  const db = getFirestore();
  const itemsCol = db
    .collection("companies")
    .doc(companyId)
    .collection("businesses")
    .doc(opts.businessId)
    .collection("inventory_items");
  const movesCol = db
    .collection("companies")
    .doc(companyId)
    .collection("businesses")
    .doc(opts.businessId)
    .collection("inventory_movements");

  const stock = emptyCounts();
  const movements = emptyCounts();
  const ids = await listSheetIds(sheets, spreadsheetId);
  const nameToItemId = new Map<string, string>();

  if (ids.has(STOCK_TITLE)) {
    const rows = await readSheetRows(sheets, spreadsheetId, STOCK_TITLE, "H");
    for (let i = 0; i < rows.length; i++) {
      const row = rows[i] ?? [];
      const name = cell(row, 0);
      if (!name) {
        stock.skipped++;
        continue;
      }
      const unit = cell(row, 1) || "und";
      const quantityOnHand = Math.max(0, parseQty(row[2]));
      const reorderLevel = Math.max(0, parseQty(row[3]));
      const category = cell(row, 4) || undefined;
      const activeRaw = cell(row, 5).toLowerCase();
      const active =
        activeRaw === "" ||
        activeRaw === "sí" ||
        activeRaw === "si" ||
        activeRaw === "yes" ||
        activeRaw === "true" ||
        activeRaw === "1";
      let itemId = cell(row, 6);
      const isNew = !itemId;
      if (isNew) {
        itemId = randomUUID();
        await writeCell(sheets, spreadsheetId, STOCK_TITLE, "G", i + 2, itemId);
      }
      nameToItemId.set(name.toLowerCase(), itemId);

      const ref = itemsCol.doc(itemId);
      const existing = await ref.get();
      const payload: Record<string, unknown> = {
        id: itemId,
        businessId: opts.businessId,
        name,
        unit,
        quantityOnHand,
        reorderLevel,
        active,
        source: "sheet",
        syncedFromSheetAt: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      };
      if (category) payload.category = category;
      if (!existing.exists) {
        payload.createdAt = FieldValue.serverTimestamp();
        await ref.set(payload);
        stock.created++;
      } else {
        await ref.set(payload, {merge: true});
        stock.updated++;
      }
    }
  }

  const mid = yearMonthToIsoMid(opts.yearMonth);
  const movementSheet = sheetTitleFromDate(mid, "inventario");
  let movementSheetUsed: string | null = null;

  if (ids.has(movementSheet)) {
    movementSheetUsed = movementSheet;
    const rows = await readSheetRows(
      sheets,
      spreadsheetId,
      movementSheet,
      "K",
    );
    for (let i = 0; i < rows.length; i++) {
      const row = rows[i] ?? [];
      const productName = cell(row, 1);
      if (!productName) {
        movements.skipped++;
        continue;
      }
      const type = mapMoveType(cell(row, 2));
      const quantity = Math.abs(parseQty(row[3]));
      if (!(quantity > 0) && type !== "adjust") {
        movements.skipped++;
        continue;
      }
      const unit = cell(row, 4) || "und";
      const reason = cell(row, 5) || "Otro";
      const note = cell(row, 6) || undefined;
      const resultingQty = parseQty(row[7]);
      const userLabel = cell(row, 8) || undefined;
      let itemId = cell(row, 9);
      let movementId = cell(row, 10);
      const moveDate = parseSheetDate(row[0], mid.slice(0, 10));

      if (!itemId) {
        itemId = nameToItemId.get(productName.toLowerCase()) ?? "";
      }
      if (!itemId) {
        // Crear ítem mínimo si no existe en stock sheet
        itemId = randomUUID();
        await itemsCol.doc(itemId).set({
          id: itemId,
          businessId: opts.businessId,
          name: productName,
          unit,
          quantityOnHand: Number.isFinite(resultingQty) ? resultingQty : 0,
          reorderLevel: 0,
          active: true,
          source: "sheet",
          createdAt: FieldValue.serverTimestamp(),
          updatedAt: FieldValue.serverTimestamp(),
          syncedFromSheetAt: FieldValue.serverTimestamp(),
        });
        nameToItemId.set(productName.toLowerCase(), itemId);
        await writeCell(
          sheets,
          spreadsheetId,
          movementSheet,
          "J",
          i + 2,
          itemId,
        );
      } else if (!cell(row, 9)) {
        await writeCell(
          sheets,
          spreadsheetId,
          movementSheet,
          "J",
          i + 2,
          itemId,
        );
      }

      const isNewMove = !movementId;
      if (isNewMove) {
        const newRef = movesCol.doc();
        movementId = newRef.id;
        await writeCell(
          sheets,
          spreadsheetId,
          movementSheet,
          "K",
          i + 2,
          movementId,
        );
      }

      const ref = movesCol.doc(movementId);
      const existing = await ref.get();
      const payload: Record<string, unknown> = {
        id: movementId,
        itemId,
        businessId: opts.businessId,
        type,
        quantity: quantity || 0,
        reason,
        createdByUid: "sheet-import",
        createdAt: `${moveDate}T12:00:00.000`,
        source: "sheet",
        syncedFromSheetAt: FieldValue.serverTimestamp(),
      };
      if (note) payload.note = note;
      if (userLabel) payload.createdByName = userLabel;
      if (Number.isFinite(resultingQty)) payload.resultingQty = resultingQty;
      // unit is denormalized for table display
      payload.unit = unit;
      payload.productName = productName;

      if (!existing.exists) {
        await ref.set(payload);
        movements.created++;
      } else {
        await ref.set(payload, {merge: true});
        movements.updated++;
      }
    }
  }

  return {
    stock,
    movements,
    spreadsheetId,
    businessKey,
    stockSheet: STOCK_TITLE,
    movementSheet: movementSheetUsed,
  };
}

export async function pullAllBusinessesFromSheets(opts?: {
  yearMonth?: string;
  companyId?: string;
}): Promise<Record<string, unknown>> {
  const yearMonth = opts?.yearMonth;
  const companyId = opts?.companyId ?? DEFAULT_COMPANY;
  const results: Array<Record<string, unknown>> = [];
  const mid = yearMonthToIsoMid(yearMonth);
  const saJson = readServiceAccountJson();
  if (!saJson) {
    throw new HttpsError(
      "failed-precondition",
      "GOOGLE_SERVICE_ACCOUNT_JSON no configurado.",
    );
  }
  const sheets = await getSheetsClient(saJson);

  for (const b of BUSINESSES) {
    const {spreadsheetId} = resolveSpreadsheetTarget({
      businessId: b.businessId,
      businessName: b.businessName,
    });

    // Mes nuevo: crea «Mes Año ventas» + «Mes Año gastos» si faltan.
    // Inventario (stock) permanece en la pestaña fija «Inventario».
    const monthTabs = await ensureMonthFinanceTabs(
      sheets,
      spreadsheetId,
      mid,
    );

    const ventas = await importFinanceTab({
      businessId: b.businessId,
      businessName: b.businessName,
      kind: "ventas",
      yearMonth,
      companyId,
    });
    const gastos = await importFinanceTab({
      businessId: b.businessId,
      businessName: b.businessName,
      kind: "gastos",
      yearMonth,
      companyId,
    });
    let inventory: unknown = null;
    if (b.hasInventory) {
      inventory = await importInventoryTabs({
        businessId: b.businessId,
        businessName: b.businessName,
        yearMonth,
        companyId,
      });
    }
    results.push({
      businessId: b.businessId,
      monthTabsCreated: monthTabs.created,
      ventas: {
        updated: ventas.updated,
        created: ventas.created,
        skipped: ventas.skipped,
        sheetTitle: ventas.sheetTitle,
      },
      gastos: {
        updated: gastos.updated,
        created: gastos.created,
        skipped: gastos.skipped,
        sheetTitle: gastos.sheetTitle,
      },
      inventory,
      inventoryStockSheet: "Inventario",
    });
  }

  return {status: "ok", results};
}

async function assertAdminCaller(uid: string): Promise<void> {
  const member = await assertActiveMember(uid, DEFAULT_COMPANY);
  assertRole(member, ["superAdmin", "admin"]);
}

export const importFinanceFromSheet = onCall(
  {region: "us-central1", timeoutSeconds: 120},
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Se requiere autenticación.");
    }
    await assertAdminCaller(request.auth.uid);

    const raw = (request.data ?? {}) as Record<string, unknown>;
    const businessId =
      typeof raw.businessId === "string" ? raw.businessId.trim() : "";
    const businessName =
      typeof raw.businessName === "string" ? raw.businessName.trim() : "";
    const kindRaw =
      typeof raw.kind === "string" ? raw.kind.trim().toLowerCase() : "";
    const kind: "ventas" | "gastos" =
      kindRaw === "gastos" ? "gastos" : "ventas";
    const yearMonth =
      typeof raw.yearMonth === "string" ? raw.yearMonth.trim() : undefined;
    const all =
      raw.all === true ||
      raw.allKinds === true ||
      kindRaw === "all" ||
      kindRaw === "both";

    if (!businessId) {
      throw new HttpsError("invalid-argument", "businessId es obligatorio.");
    }

    try {
      if (all) {
        const ventas = await importFinanceTab({
          businessId,
          businessName: businessName || businessId,
          kind: "ventas",
          yearMonth,
        });
        const gastos = await importFinanceTab({
          businessId,
          businessName: businessName || businessId,
          kind: "gastos",
          yearMonth,
        });
        return {
          status: "ok",
          ventas: addCounts(emptyCounts(), ventas),
          gastos: addCounts(emptyCounts(), gastos),
          totals: addCounts(ventas, gastos),
        };
      }
      const result = await importFinanceTab({
        businessId,
        businessName: businessName || businessId,
        kind,
        yearMonth,
      });
      return {status: "ok", ...result};
    } catch (err) {
      if (err instanceof HttpsError) throw err;
      console.error("importFinanceFromSheet failed:", err);
      throw new HttpsError(
        "failed-precondition",
        `Import finance: ${err instanceof Error ? err.message : String(err)}`,
      );
    }
  },
);

export const importInventoryFromSheet = onCall(
  {region: "us-central1", timeoutSeconds: 120},
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Se requiere autenticación.");
    }
    await assertAdminCaller(request.auth.uid);

    const raw = (request.data ?? {}) as Record<string, unknown>;
    const businessId =
      typeof raw.businessId === "string" ? raw.businessId.trim() : "";
    const businessName =
      typeof raw.businessName === "string" ? raw.businessName.trim() : "";
    const yearMonth =
      typeof raw.yearMonth === "string" ? raw.yearMonth.trim() : undefined;

    if (!businessId) {
      throw new HttpsError("invalid-argument", "businessId es obligatorio.");
    }

    try {
      const result = await importInventoryTabs({
        businessId,
        businessName: businessName || businessId,
        yearMonth,
      });
      return {status: "ok", ...result};
    } catch (err) {
      if (err instanceof HttpsError) throw err;
      console.error("importInventoryFromSheet failed:", err);
      throw new HttpsError(
        "failed-precondition",
        `Import inventory: ${err instanceof Error ? err.message : String(err)}`,
      );
    }
  },
);

/** Pull manual de todos los negocios (mes actual o yearMonth). */
export const pullSheetsNow = onCall(
  {region: "us-central1", timeoutSeconds: 300},
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Se requiere autenticación.");
    }
    await assertAdminCaller(request.auth.uid);
    const raw = (request.data ?? {}) as Record<string, unknown>;
    const yearMonth =
      typeof raw.yearMonth === "string" ? raw.yearMonth.trim() : undefined;
    try {
      return await pullAllBusinessesFromSheets({yearMonth});
    } catch (err) {
      if (err instanceof HttpsError) throw err;
      console.error("pullSheetsNow failed:", err);
      throw new HttpsError(
        "failed-precondition",
        `Pull Sheets: ${err instanceof Error ? err.message : String(err)}`,
      );
    }
  },
);

/** Pull automático cada 15 minutos (mes actual). */
export const pullSheetsScheduled = onSchedule(
  {
    schedule: "every 15 minutes",
    region: "us-central1",
    timeoutSeconds: 300,
  },
  async () => {
    try {
      const result = await pullAllBusinessesFromSheets();
      console.log("pullSheetsScheduled ok", JSON.stringify(result));
    } catch (err) {
      console.error("pullSheetsScheduled failed:", err);
    }
  },
);
