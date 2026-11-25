/**
 * Ordena y limpia pestañas de Pepsi / Tortillería / Sigua.
 *
 * Reglas canónicas:
 * - Un spreadsheet por negocio (NO una pestaña con el nombre del negocio).
 * - Finanzas: "{Mes} {Año} gastos" y "{Mes} {Año} ventas"
 * - Inventario (solo Pepsi y Tortillería):
 *     "Inventario" (stock) + "{Mes} {Año} inventario" (log)
 * - Pestañas huérfanas (Sigua, Sheet1, Pepsi, etc.) → se ocultan y
 *   se renombran a "_Archivo · {nombre}"
 *
 * Uso:
 *   node scripts/normalize-business-sheets.cjs
 *   node scripts/normalize-business-sheets.cjs --dry-run
 */
const {readFileSync} = require("fs");
const {google} = require("googleapis");
const {join} = require("path");

const root = join(__dirname, "..");
const dryRun = process.argv.includes("--dry-run");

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
];

const MONTH_INDEX = Object.fromEntries(
  MONTH_NAMES_ES.map((m, i) => [m.toLowerCase(), i]),
);

const VENTAS_HEADERS = [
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
];

const GASTOS_HEADERS = [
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
];

const STOCK_HEADERS = [
  "Producto",
  "Unidad",
  "Stock",
  "Minimo",
  "Categoria",
  "Activo",
  "ItemId",
  "Actualizado",
];

function loadEnv() {
  const env = readFileSync(join(root, ".env"), "utf8");
  const out = {};
  for (const line of env.split("\n")) {
    const idx = line.indexOf("=");
    if (idx < 1) continue;
    const key = line.slice(0, idx).trim();
    let v = line.slice(idx + 1).trim();
    if (v.startsWith('"') && v.endsWith('"')) {
      try {
        v = JSON.parse(v);
      } catch {
        v = v.slice(1, -1);
      }
    }
    out[key] = v;
  }
  return out;
}

function loadServiceAccount(raw) {
  if (typeof raw === "object" && raw) return raw;
  const once = JSON.parse(raw);
  if (typeof once === "string") return JSON.parse(once);
  return once;
}

function sheetTitleFromDate(isoDate, kind) {
  const d = new Date(`${isoDate}T12:00:00.000Z`);
  return `${MONTH_NAMES_ES[d.getUTCMonth()]} ${d.getUTCFullYear()} ${kind}`;
}

function parseMonthTitle(title) {
  const m = /^(Enero|Febrero|Marzo|Abril|Mayo|Junio|Julio|Agosto|Septiembre|Octubre|Noviembre|Diciembre)\s+(\d{4})\s+(gastos|ventas|inventario)$/i.exec(
    title.trim(),
  );
  if (!m) return null;
  return {
    month: MONTH_INDEX[m[1].toLowerCase()],
    year: Number(m[2]),
    kind: m[3].toLowerCase(),
  };
}

function isCanonical(title, hasInventory) {
  if (title === "Inventario") return hasInventory;
  const p = parseMonthTitle(title);
  // Solo gastos/ventas mensuales son canónicos; logs «… inventario» se archivan.
  if (!p) return false;
  return p.kind === "gastos" || p.kind === "ventas";
}

function kindRank(kind) {
  if (kind === "gastos") return 0;
  if (kind === "ventas") return 1;
  if (kind === "inventario") return 2;
  return 9;
}

function sortKey(title, hasInventory) {
  if (title === "Inventario" && hasInventory) return [-1, 0, 0];
  const p = parseMonthTitle(title);
  if (!p) return [9999, 0, 0];
  return [p.year * 12 + p.month, kindRank(p.kind), 0];
}

async function ensureTab(sheets, spreadsheetId, title, headers) {
  const meta = await sheets.spreadsheets.get({
    spreadsheetId,
    fields: "sheets.properties(sheetId,title)",
  });
  const existing = (meta.data.sheets || []).find(
    (s) => s.properties?.title === title,
  );
  if (existing?.properties?.sheetId != null) {
    return existing.properties.sheetId;
  }
  if (dryRun) {
    console.log(`  [dry-run] crear pestaña: ${title}`);
    return -1;
  }
  const addResp = await sheets.spreadsheets.batchUpdate({
    spreadsheetId,
    requestBody: {
      requests: [{addSheet: {properties: {title}}}],
    },
  });
  const sheetId =
    addResp.data.replies?.[0]?.addSheet?.properties?.sheetId ?? 0;
  await sheets.spreadsheets.values.update({
    spreadsheetId,
    range: `'${title}'!A1`,
    valueInputOption: "USER_ENTERED",
    requestBody: {values: [headers]},
  });
  console.log(`  + creada: ${title}`);
  return sheetId;
}

async function countDataRows(sheets, spreadsheetId, title) {
  try {
    const res = await sheets.spreadsheets.values.get({
      spreadsheetId,
      range: `'${title}'!A2:A200`,
    });
    return (res.data.values || []).filter((r) => String(r[0] ?? "").trim())
      .length;
  } catch {
    return 0;
  }
}

async function normalizeOne(sheets, label, spreadsheetId, hasInventory) {
  console.log(`\n=== ${label} (${spreadsheetId}) ===`);
  const nowIso = new Date().toISOString().slice(0, 10);
  const need = [
    {title: sheetTitleFromDate(nowIso, "gastos"), headers: GASTOS_HEADERS},
    {title: sheetTitleFromDate(nowIso, "ventas"), headers: VENTAS_HEADERS},
  ];
  if (hasInventory) {
    need.unshift({title: "Inventario", headers: STOCK_HEADERS});
  }

  for (const n of need) {
    await ensureTab(sheets, spreadsheetId, n.title, n.headers);
  }

  const meta = await sheets.spreadsheets.get({
    spreadsheetId,
    fields: "sheets.properties(sheetId,title,hidden,index)",
  });
  const sheetsProps = (meta.data.sheets || [])
    .map((s) => s.properties)
    .filter((p) => p && p.sheetId != null && p.title);

  console.log("  Pestañas actuales:");
  for (const p of sheetsProps) {
    const rows = await countDataRows(sheets, spreadsheetId, p.title);
    const flag = isCanonical(p.title, hasInventory)
      ? "OK"
      : "HUÉRFANA";
    console.log(
      `    [${flag}] ${p.hidden ? "(oculta) " : ""}${p.title} · ${rows} filas`,
    );
  }

  const requests = [];
  const usedTitles = new Set(sheetsProps.map((p) => p.title));

  for (const p of sheetsProps) {
    if (isCanonical(p.title, hasInventory)) continue;
    if (p.title.startsWith("_Archivo")) continue;

    let newTitle = `_Archivo · ${p.title}`.slice(0, 100);
    let n = 2;
    while (usedTitles.has(newTitle)) {
      newTitle = `_Archivo · ${p.title} (${n++})`.slice(0, 100);
    }
    usedTitles.add(newTitle);
    console.log(`  → archivar: "${p.title}" → "${newTitle}" (ocultar)`);
    if (!dryRun) {
      requests.push({
        updateSheetProperties: {
          properties: {
            sheetId: p.sheetId,
            title: newTitle,
            hidden: true,
          },
          fields: "title,hidden",
        },
      });
      p.title = newTitle;
      p.hidden = true;
    }
  }

  // Reordenar: canónicas visibles primero, luego archivo.
  const visibleCanonical = sheetsProps
    .filter((p) => isCanonical(p.title, hasInventory))
    .sort((a, b) => {
      const ka = sortKey(a.title, hasInventory);
      const kb = sortKey(b.title, hasInventory);
      return ka[0] - kb[0] || ka[1] - kb[1];
    });
  const archived = sheetsProps.filter(
    (p) => !isCanonical(p.title, hasInventory),
  );

  let index = 0;
  for (const p of [...visibleCanonical, ...archived]) {
    if (!dryRun) {
      requests.push({
        updateSheetProperties: {
          properties: {sheetId: p.sheetId, index},
          fields: "index",
        },
      });
    }
    index++;
  }

  if (!dryRun && requests.length) {
    // Sheets API: aplicar updates de index de uno en uno puede fallar en batch;
    // partimos en chunks.
    const chunkSize = 20;
    for (let i = 0; i < requests.length; i += chunkSize) {
      await sheets.spreadsheets.batchUpdate({
        spreadsheetId,
        requestBody: {requests: requests.slice(i, i + chunkSize)},
      });
    }
    console.log(`  ✓ aplicadas ${requests.length} actualizaciones`);
  } else if (dryRun) {
    console.log(`  [dry-run] ${requests.length || "N"} cambios pendientes`);
  } else {
    console.log("  ✓ sin cambios de orden/archivo");
  }

  const ventasNow = sheetTitleFromDate(nowIso, "ventas");
  const ventasRows = await countDataRows(sheets, spreadsheetId, ventasNow);
  console.log(`  → Revisa ingresos en: "${ventasNow}" (${ventasRows} filas)`);
}

async function main() {
  const env = loadEnv();
  const sa = loadServiceAccount(env.GOOGLE_SERVICE_ACCOUNT_JSON);
  const auth = new google.auth.JWT({
    email: sa.client_email,
    key: sa.private_key,
    scopes: ["https://www.googleapis.com/auth/spreadsheets"],
  });
  await auth.authorize();
  const sheets = google.sheets({version: "v4", auth});

  const businesses = [
    {
      label: "Pepsi",
      id: env.SPREADSHEET_ID_PEPSI,
      hasInventory: true,
    },
    {
      label: "Tortillería",
      id: env.SPREADSHEET_ID_TORTILLERIA,
      hasInventory: true,
    },
    {
      label: "Sigua",
      id: env.SPREADSHEET_ID_SIGUA,
      hasInventory: false,
    },
  ];

  if (dryRun) console.log("MODO DRY-RUN (no escribe)\n");

  for (const b of businesses) {
    if (!b.id) {
      console.warn(`Falta spreadsheet ID para ${b.label}`);
      continue;
    }
    await normalizeOne(sheets, b.label, b.id, b.hasInventory);
  }

  console.log(`\nListo.${dryRun ? " (dry-run)" : ""}`);
  console.log(
    "Los ingresos de la app viven en \"{Mes} {Año} ventas\", no en una pestaña con el nombre del negocio.",
  );
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
