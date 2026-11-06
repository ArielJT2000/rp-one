import {getFirestore} from "firebase-admin/firestore";
import {onRequest} from "firebase-functions/v2/https";

import {assertBootstrapHttp} from "../auth/bootstrapKey";
import {
  migrateAllVentasSheetsFromFirestore,
} from "../sheets/syncReceipt";

/**
 * HTTP POST: encabezados Ventas completos + reescribe filas desde Firestore.
 * Clave: Authorization Bearer / X-Bootstrap-Key / body.key (no query).
 */
export const migrateVentasSheetsHttp = onRequest(
  {
    region: "us-central1",
    timeoutSeconds: 300,
  },
  async (req, res) => {
    if (!assertBootstrapHttp(req, res)) return;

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
