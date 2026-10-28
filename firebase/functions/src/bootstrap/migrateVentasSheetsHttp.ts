import {getFirestore} from "firebase-admin/firestore";
import {onRequest} from "firebase-functions/v2/https";

import {
  migrateAllVentasSheetsFromFirestore,
} from "../sheets/syncReceipt";

const BOOTSTRAP_KEY = "rp-one-seed-2026";

/**
 * HTTP: encabezados Ventas completos en Pepsi / Tortillería / Sigua
 * + reescribe filas desde Firestore.
 * GET/POST ?key=rp-one-seed-2026
 */
export const migrateVentasSheetsHttp = onRequest(
  {region: "us-central1", timeoutSeconds: 300},
  async (req, res) => {
    const key = String(req.query.key ?? req.body?.key ?? "");
    if (key !== BOOTSTRAP_KEY) {
      res.status(403).json({error: "key inválida"});
      return;
    }

    try {
      const db = getFirestore();
      const result = await migrateAllVentasSheetsFromFirestore(db);
      res.json({status: "ok", ...result});
    } catch (e) {
      const message = e instanceof Error ? e.message : String(e);
      console.error("migrateVentasSheetsHttp", message);
      res.status(500).json({error: message});
    }
  },
);
