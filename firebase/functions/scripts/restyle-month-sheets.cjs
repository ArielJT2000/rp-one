/**
 * Reaplica color (verde ventas / rojo gastos) + formato Lempiras + Total.
 * Uso: node scripts/restyle-month-sheets.cjs [pepsi|tortilleria] [Mes Año]
 * Ej: node scripts/restyle-month-sheets.cjs tortilleria "Octubre 2026"
 */
const {readFileSync} = require("fs");
const {google} = require("googleapis");
const {join} = require("path");

const root = join(__dirname, "..");
const LEMPIRA = '"L"#,##0.00';

function loadEnv() {
  const out = {};
  for (const line of readFileSync(join(root, ".env"), "utf8").split("\n")) {
    const i = line.indexOf("=");
    if (i < 1) continue;
    const key = line.slice(0, i).trim();
    let v = line.slice(i + 1).trim();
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

const THEMES = {
  gastos: {
    header: {red: 0.75, green: 0.16, blue: 0.16},
    band: {red: 1, green: 0.92, blue: 0.92},
    cols: 18,
    money: [8, 15],
    sumCol: "O",
  },
  ventas: {
    header: {red: 0.1, green: 0.5, blue: 0.28},
    band: {red: 0.9, green: 0.97, blue: 0.92},
    cols: 10,
    money: [4, 7],
    sumCol: "G",
  },
};

async function styleOne(sheets, spreadsheetId, title, kind) {
  const theme = THEMES[kind];
  const meta = await sheets.spreadsheets.get({
    spreadsheetId,
    fields: "sheets.properties,sheets.bandedRanges,sheets.tables",
  });
  const sheet = (meta.data.sheets || []).find(
    (s) => s.properties?.title === title,
  );
  if (!sheet?.properties || sheet.properties.sheetId === undefined) {
    console.warn("  skip (no existe):", title);
    return;
  }
  const sheetId = sheet.properties.sheetId;

  const colA = await sheets.spreadsheets.values.get({
    spreadsheetId,
    range: `'${title}'!A:A`,
  });
  let rows = colA.data.values || [];
  let last = rows.length;
  if (last >= 2) {
    const label = String(rows[last - 1]?.[0] || "")
      .trim()
      .toLowerCase();
    if (label === "total" || label.startsWith("total")) {
      await sheets.spreadsheets.values.clear({
        spreadsheetId,
        range: `'${title}'!${last}:${last}`,
      });
      last -= 1;
    }
  }
  const dataEnd = Math.max(last, 1);
  const totalRow = dataEnd + 1;
  const sumEnd = Math.max(dataEnd, 2);
  const colIndex = theme.sumCol.charCodeAt(0) - 65;
  const wide = Array(colIndex + 1).fill("");
  wide[0] = "Total";
  wide[colIndex] = `=SUM(${theme.sumCol}2:${theme.sumCol}${sumEnd})`;
  await sheets.spreadsheets.values.update({
    spreadsheetId,
    range: `'${title}'!A${totalRow}`,
    valueInputOption: "USER_ENTERED",
    requestBody: {values: [wide]},
  });

  const filterEnd = Math.max(dataEnd, 2);
  const endMoney = Math.max(dataEnd + 1, 3);
  const deleteBanding = (sheet.bandedRanges || [])
    .filter((b) => b.bandedRangeId)
    .map((b) => ({deleteBanding: {bandedRangeId: b.bandedRangeId}}));
  const deleteTables = (sheet.tables || [])
    .filter((t) => t.tableId)
    .map((t) => ({deleteTable: {tableId: t.tableId}}));
  const safe = title.replace(/[^0-9A-Za-z]/g, "_");

  const requests = [
    ...deleteBanding,
    ...deleteTables,
    {
      updateSheetProperties: {
        properties: {
          sheetId,
          gridProperties: {frozenRowCount: 1, columnCount: theme.cols},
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
          endColumnIndex: theme.cols,
        },
        cell: {
          userEnteredFormat: {
            backgroundColor: theme.header,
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
      repeatCell: {
        range: {
          sheetId,
          startRowIndex: 1,
          endRowIndex: endMoney,
          startColumnIndex: theme.money[0],
          endColumnIndex: theme.money[1],
        },
        cell: {
          userEnteredFormat: {
            numberFormat: {type: "CURRENCY", pattern: LEMPIRA},
          },
        },
        fields: "userEnteredFormat.numberFormat",
      },
    },
    {
      setBasicFilter: {
        filter: {
          range: {
            sheetId,
            startRowIndex: 0,
            endRowIndex: filterEnd,
            startColumnIndex: 0,
            endColumnIndex: theme.cols,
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
          endIndex: theme.cols,
        },
      },
    },
    {
      addBanding: {
        bandedRange: {
          range: {
            sheetId,
            startRowIndex: 0,
            endRowIndex: filterEnd,
            startColumnIndex: 0,
            endColumnIndex: theme.cols,
          },
          rowProperties: {
            headerColor: theme.header,
            firstBandColor: {red: 1, green: 1, blue: 1},
            secondBandColor: theme.band,
          },
        },
      },
    },
  ];

  try {
    await sheets.spreadsheets.batchUpdate({
      spreadsheetId,
      requestBody: {
        requests: [
          ...requests,
          {
            addTable: {
              table: {
                name: `${kind}_${safe}`.slice(0, 50),
                tableId: `${kind}_${safe}`.slice(0, 50),
                range: {
                  sheetId,
                  startRowIndex: 0,
                  endRowIndex: filterEnd,
                  startColumnIndex: 0,
                  endColumnIndex: theme.cols,
                },
              },
            },
          },
        ],
      },
    });
  } catch (e) {
    console.warn("  addTable falló, banding OK:", e.message);
    await sheets.spreadsheets.batchUpdate({
      spreadsheetId,
      requestBody: {requests},
    });
  }
  console.log("  OK", title, `(${kind})`);
}

async function main() {
  const env = loadEnv();
  const key = (process.argv[2] || "tortilleria").toLowerCase();
  const monthLabel = process.argv[3] || "Octubre 2026";
  const spreadsheetId =
    key === "pepsi"
      ? env.SPREADSHEET_ID_PEPSI || env.SPREADSHEET_ID
      : env.SPREADSHEET_ID_TORTILLERIA || env.SPREADSHEET_ID;

  const sa = loadSa(env.GOOGLE_SERVICE_ACCOUNT_JSON);
  const auth = new google.auth.JWT({
    email: sa.client_email,
    key: sa.private_key,
    scopes: ["https://www.googleapis.com/auth/spreadsheets"],
  });
  await auth.authorize();
  const sheets = google.sheets({version: "v4", auth});

  console.log("Restyle", key, monthLabel);
  await styleOne(sheets, spreadsheetId, `${monthLabel} gastos`, "gastos");
  await styleOne(sheets, spreadsheetId, `${monthLabel} ventas`, "ventas");
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
