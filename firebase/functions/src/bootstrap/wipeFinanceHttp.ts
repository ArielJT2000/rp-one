import {getFirestore} from "firebase-admin/firestore";
import {onRequest} from "firebase-functions/v2/https";

import {clearAllBusinessSheetDataRows} from "../sheets/syncReceipt";

const COMPANY_ID = "company_demo_hn";
/** Misma clave de un solo uso que seedMembersHttp. */
const BOOTSTRAP_KEY = "rp-one-seed-2026";

async function deleteCollection(
  db: FirebaseFirestore.Firestore,
  path: string,
): Promise<number> {
  const col = db.collection(path);
  let total = 0;
  while (true) {
    const snap = await col.limit(400).get();
    if (snap.empty) break;
    const batch = db.batch();
    for (const doc of snap.docs) {
      batch.delete(doc.ref);
    }
    await batch.commit();
    total += snap.size;
    if (snap.size < 400) break;
  }
  return total;
}

/**
 * HTTP: borra incomes + expenses y limpia filas de datos en los 3 Sheets.
 * GET/POST ?key=rp-one-seed-2026
 * Query opcional: sheets=0 para no tocar Google Sheets.
 */
export const wipeFinanceHttp = onRequest(
  {region: "us-central1", timeoutSeconds: 300},
  async (req, res) => {
    const key = String(req.query.key ?? req.body?.key ?? "");
    if (key !== BOOTSTRAP_KEY) {
      res.status(403).json({error: "key inválida"});
      return;
    }

    const db = getFirestore();
    const incomes = await deleteCollection(
      db,
      `companies/${COMPANY_ID}/incomes`,
    );
    const expenses = await deleteCollection(
      db,
      `companies/${COMPANY_ID}/expenses`,
    );

    const clearSheets =
      String(req.query.sheets ?? req.body?.sheets ?? "1") !== "0";
    let sheetsResult: unknown = null;
    if (clearSheets) {
      try {
        sheetsResult = await clearAllBusinessSheetDataRows();
      } catch (e) {
        sheetsResult = {
          error: e instanceof Error ? e.message : String(e),
        };
      }
    }

    res.json({
      status: "ok",
      companyId: COMPANY_ID,
      deleted: {incomes, expenses},
      sheets: sheetsResult,
    });
  },
);
