import {getFirestore} from "firebase-admin/firestore";
import {onRequest} from "firebase-functions/v2/https";

import {assertBootstrapHttp} from "../auth/bootstrapKey";
import {clearAllBusinessSheetDataRows} from "../sheets/syncReceipt";

const COMPANY_ID = "company_demo_hn";

const INVENTORY_BUSINESSES = ["biz_comidas", "biz_tortilleria"] as const;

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
 * HTTP POST: limpia producción (finanzas + inventario) y Sheets.
 * Body: { confirm: true, sheets?: "0"|"1" }
 * Clave: Authorization Bearer / X-Bootstrap-Key / body.key (no query).
 * NO borra: Auth, members, businesses, company config.
 */
export const wipeFinanceHttp = onRequest(
  {
    region: "us-central1",
    timeoutSeconds: 300,
  },
  async (req, res) => {
    if (!assertBootstrapHttp(req, res)) return;

    const body = (req.body ?? {}) as {confirm?: unknown; sheets?: unknown};
    if (body.confirm !== true) {
      res.status(400).json({
        error: "Envía JSON { confirm: true }. Operación destructiva.",
      });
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

    const inventory: Record<string, {items: number; movements: number}> = {};
    for (const biz of INVENTORY_BUSINESSES) {
      const items = await deleteCollection(
        db,
        `companies/${COMPANY_ID}/businesses/${biz}/inventory_items`,
      );
      const movements = await deleteCollection(
        db,
        `companies/${COMPANY_ID}/businesses/${biz}/inventory_movements`,
      );
      inventory[biz] = {items, movements};
    }

    const clearSheets = String(body.sheets ?? "1") !== "0";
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
      deleted: {incomes, expenses, inventory},
      sheets: sheetsResult,
    });
  },
);
