/**
 * Corrige #ERROR! en ISV/TOTAL y reaplica formato de tabla A–R.
 * Uso: node scripts/repair-sheet-formulas.cjs [pepsi|tortilleria] [YYYY-MM]
 */
const {readFileSync} = require("fs");
const {google} = require("googleapis");
const {join} = require("path");

const root = join(__dirname, "..");
const COL_COUNT = 18;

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

function loadSa(raw) {
  if (typeof raw === "object" && raw) return raw;
  const once = JSON.parse(raw);
  return typeof once === "string" ? JSON.parse(once) : once;
}

const env = loadEnv();
const key = (process.argv[2] || "tortilleria").toLowerCase();
const title =
  process.argv[3] ||
  `${new Date().getFullYear()}-${String(new Date().getMonth() + 1).padStart(2, "0")}`;

const spreadsheetId =
  key === "pepsi"
    ? env.SPREADSHEET_ID_PEPSI || env.SPREADSHEET_ID
    : env.SPREADSHEET_ID_TORTILLERIA || env.SPREADSHEET_ID;

async function main() {
  const sa = loadSa(env.GOOGLE_SERVICE_ACCOUNT_JSON);
  const auth = new google.auth.JWT({
    email: sa.client_email,
    key: sa.private_key,
    scopes: ["https://www.googleapis.com/auth/spreadsheets"],
  });
  await auth.authorize();
  const sheets = google.sheets({version: "v4", auth});

  const meta = await sheets.spreadsheets.get({
    spreadsheetId,
    fields: "sheets.properties,sheets.bandedRanges,sheets.tables",
  });
  const sheet = (meta.data.sheets || []).find(
    (s) => s.properties?.title === title,
  );
  if (!sheet?.properties || sheet.properties.sheetId === undefined) {
    console.error("No existe hoja", title);
    process.exit(1);
  }
  const sheetId = sheet.properties.sheetId;

  const colA = await sheets.spreadsheets.values.get({
    spreadsheetId,
    range: `'${title}'!A:A`,
  });
  const rowCount = Math.max(colA.data.values?.length || 0, 2);

  // Encabezados completos A–R
  const headers = [
    "Grupo", "Area", "Categoria", "Proveedor", "Producto",
    "Fecha de factura", "No. de Factura", "Forma de Pago",
    "Valor Exento", "Valor Gravado 15%", "Valor Gravado 18%",
    "ISV 15%", "ISV 18%", "Descuento", "TOTAL FACTURA",
    "UrlComprobante", "Notas", "ReceiptId",
  ];
  await sheets.spreadsheets.values.update({
    spreadsheetId,
    range: `'${title}'!A1`,
    valueInputOption: "USER_ENTERED",
    requestBody: {values: [headers]},
  });

  if (rowCount >= 2) {
    const isv = [];
    const totals = [];
    for (let r = 2; r <= rowCount; r++) {
      isv.push([`=J${r}*15%`, `=K${r}*18%`]);
      totals.push([`=I${r}+J${r}+L${r}+K${r}+M${r}-N${r}`]);
    }
    await sheets.spreadsheets.values.update({
      spreadsheetId,
      range: `'${title}'!L2:M${rowCount}`,
      valueInputOption: "USER_ENTERED",
      requestBody: {values: isv},
    });
    await sheets.spreadsheets.values.update({
      spreadsheetId,
      range: `'${title}'!O2:O${rowCount}`,
      valueInputOption: "USER_ENTERED",
      requestBody: {values: totals},
    });
  }

  const deleteBanding = (sheet.bandedRanges || [])
    .filter((b) => b.bandedRangeId)
    .map((b) => ({deleteBanding: {bandedRangeId: b.bandedRangeId}}));
  const deleteTables = (sheet.tables || [])
    .filter((t) => t.tableId)
    .map((t) => ({deleteTable: {tableId: t.tableId}}));

  const endRow = Math.max(rowCount, 2);
  const safe = title.replace(/[^0-9A-Za-z]/g, "_");

  try {
    await sheets.spreadsheets.batchUpdate({
      spreadsheetId,
      requestBody: {
        requests: [
          ...deleteBanding,
          ...deleteTables,
          {
            updateSheetProperties: {
              properties: {
                sheetId,
                gridProperties: {frozenRowCount: 1, columnCount: COL_COUNT},
              },
              fields: "gridProperties.frozenRowCount,gridProperties.columnCount",
            },
          },
          {
            repeatCell: {
              range: {
                sheetId,
                startRowIndex: 0,
                endRowIndex: 1,
                startColumnIndex: 0,
                endColumnIndex: COL_COUNT,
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
                },
              },
              fields:
                "userEnteredFormat(backgroundColor,textFormat,horizontalAlignment)",
            },
          },
          {
            setBasicFilter: {
              filter: {
                range: {
                  sheetId,
                  startRowIndex: 0,
                  endRowIndex: endRow,
                  startColumnIndex: 0,
                  endColumnIndex: COL_COUNT,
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
                endIndex: COL_COUNT,
              },
            },
          },
          {
            addTable: {
              table: {
                name: `Comprobantes_${safe}`,
                tableId: `comprobantes_${safe}`,
                range: {
                  sheetId,
                  startRowIndex: 0,
                  endRowIndex: endRow,
                  startColumnIndex: 0,
                  endColumnIndex: COL_COUNT,
                },
              },
            },
          },
        ],
      },
    });
    console.log("OK fórmulas + tabla A–R en", key, title, "filas", rowCount);
  } catch (e) {
    console.warn("Tabla nativa falló, aplicando banding:", e.message);
    await sheets.spreadsheets.batchUpdate({
      spreadsheetId,
      requestBody: {
        requests: [
          ...deleteBanding,
          {
            addBanding: {
              bandedRange: {
                range: {
                  sheetId,
                  startRowIndex: 0,
                  endRowIndex: endRow,
                  startColumnIndex: 0,
                  endColumnIndex: COL_COUNT,
                },
                rowProperties: {
                  headerColor: {red: 0.14, green: 0.08, blue: 0.25},
                  firstBandColor: {red: 1, green: 1, blue: 1},
                  secondBandColor: {red: 0.95, green: 0.94, blue: 0.98},
                },
              },
            },
          },
        ],
      },
    });
    console.log("OK fórmulas + banding A–R en", key, title);
  }
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
