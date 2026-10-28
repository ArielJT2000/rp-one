/**
 * Formatea la hoja del mes como tabla (una vez, local).
 * Uso: node scripts/format-existing-sheet.cjs [YYYY-MM]
 */
const {readFileSync} = require("fs");
const {google} = require("googleapis");
const {join} = require("path");

const root = join(__dirname, "..");

function loadEnv() {
  const env = readFileSync(join(root, ".env"), "utf8");
  const out = {};
  for (const line of env.split("\n")) {
    const idx = line.indexOf("=");
    if (idx < 1) continue;
    const key = line.slice(0, idx).trim();
    let v = line.slice(idx + 1).trim();
    // Valor entre comillas: puede ser string JSON escapado (SA) o texto simple.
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

const HEADERS_LEN = 15;
const env = loadEnv();
const spreadsheetId = env.SPREADSHEET_ID;
const sa = loadServiceAccount(env.GOOGLE_SERVICE_ACCOUNT_JSON);
const title =
  process.argv[2] ||
  `${new Date().getFullYear()}-${String(new Date().getMonth() + 1).padStart(2, "0")}`;

async function main() {
  const auth = new google.auth.JWT({
    email: sa.client_email,
    key: sa.private_key,
    scopes: ["https://www.googleapis.com/auth/spreadsheets"],
  });
  await auth.authorize();
  const sheets = google.sheets({version: "v4", auth});

  const meta = await sheets.spreadsheets.get({
    spreadsheetId,
    fields: "sheets.properties,sheets.bandedRanges",
  });
  const sheet = (meta.data.sheets || []).find(
    (s) => s.properties?.title === title,
  );
  if (!sheet?.properties || sheet.properties.sheetId === undefined) {
    console.error("No existe la hoja", title);
    process.exit(1);
  }
  const sheetId = sheet.properties.sheetId;

  const values = await sheets.spreadsheets.values.get({
    spreadsheetId,
    range: `'${title}'!A:A`,
  });
  const rowCount = Math.max(values.data.values?.length || 0, 2);

  const deleteBanding = (sheet.bandedRanges || [])
    .filter((b) => b.bandedRangeId)
    .map((b) => ({
      deleteBanding: {bandedRangeId: b.bandedRangeId},
    }));

  const core = [
    {
      updateSheetProperties: {
        properties: {sheetId, gridProperties: {frozenRowCount: 1}},
        fields: "gridProperties.frozenRowCount",
      },
    },
    {
      repeatCell: {
        range: {
          sheetId,
          startRowIndex: 0,
          endRowIndex: 1,
          startColumnIndex: 0,
          endColumnIndex: HEADERS_LEN,
        },
        cell: {
          userEnteredFormat: {
            backgroundColor: {red: 0.14, green: 0.08, blue: 0.25},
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
      setBasicFilter: {
        filter: {
          range: {
            sheetId,
            startRowIndex: 0,
            endRowIndex: rowCount,
            startColumnIndex: 0,
            endColumnIndex: HEADERS_LEN,
          },
        },
      },
    },
    {
      autoResizeDimensions: {
        dimensions: {
          sheetId,
          dimension: "COLUMNS",
          startIndex: 0,
          endIndex: HEADERS_LEN,
        },
      },
    },
  ];

  const bandingReq = {
    addBanding: {
      bandedRange: {
        range: {
          sheetId,
          startRowIndex: 0,
          endRowIndex: rowCount,
          startColumnIndex: 0,
          endColumnIndex: HEADERS_LEN,
        },
        rowProperties: {
          headerColor: {red: 0.14, green: 0.08, blue: 0.25},
          firstBandColor: {red: 1, green: 1, blue: 1},
          secondBandColor: {red: 0.95, green: 0.94, blue: 0.98},
        },
      },
    },
  };

  const safeTitle = title.replace(/[^0-9A-Za-z]/g, "_");
  const tableReq = {
    addTable: {
      table: {
        name: `Comprobantes_${safeTitle}`,
        tableId: `comprobantes_${safeTitle}`,
        range: {
          sheetId,
          startRowIndex: 0,
          endRowIndex: rowCount,
          startColumnIndex: 0,
          endColumnIndex: HEADERS_LEN,
        },
      },
    },
  };

  try {
    // Sin banding en el mismo batch: addTable aplica filas alternadas.
    await sheets.spreadsheets.batchUpdate({
      spreadsheetId,
      requestBody: {requests: [...deleteBanding, ...core, tableReq]},
    });
    console.log("Tabla nativa aplicada en", title, "filas:", rowCount);
  } catch (e) {
    console.warn("addTable falló, aplicando filtro/banding:", e.message);
    await sheets.spreadsheets.batchUpdate({
      spreadsheetId,
      requestBody: {requests: [...deleteBanding, ...core, bandingReq]},
    });
    console.log("Formato de tabla (filtro + filas) aplicado en", title);
  }
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
