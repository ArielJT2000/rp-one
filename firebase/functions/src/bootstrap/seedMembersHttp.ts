import {getAuth} from "firebase-admin/auth";
import {getFirestore, FieldValue} from "firebase-admin/firestore";
import {onRequest} from "firebase-functions/v2/https";

import {assertBootstrapHttp} from "../auth/bootstrapKey";

const COMPANY_ID = "company_demo_hn";
const BUSINESS_IDS = ["biz_comidas", "biz_tortilleria", "biz_sigua"];
const SUPER_ADMIN_EMAIL = "rpone@rpone.app";

/**
 * HTTP POST: siembra compañía + members para usuarios de Auth.
 * Body JSON:
 *   { "confirm": true, "adminEmails": ["admin@…"], "key": "…" }
 * - rpone@rpone.app → superAdmin
 * - emails en adminEmails → admin
 * - resto → cashier (nunca admin por defecto)
 * Clave: Authorization Bearer / X-Bootstrap-Key / body.key (no query).
 */
export const seedMembersHttp = onRequest(
  {region: "us-central1"},
  async (req, res) => {
    if (!assertBootstrapHttp(req, res)) return;

    const body = (req.body ?? {}) as {
      confirm?: unknown;
      adminEmails?: unknown;
    };
    if (body.confirm !== true) {
      res.status(400).json({
        error:
          "Envía JSON { confirm: true, adminEmails?: string[] }. "
          + "Sin confirm no se escriben members.",
      });
      return;
    }

    const adminEmails = new Set<string>();
    if (Array.isArray(body.adminEmails)) {
      for (const e of body.adminEmails) {
        if (typeof e === "string" && e.trim()) {
          adminEmails.add(e.trim().toLowerCase());
        }
      }
    }

    const db = getFirestore();
    const auth = getAuth();

    await db.doc(`companies/${COMPANY_ID}`).set(
      {
        id: COMPANY_ID,
        name: "RP One",
        legalName: "RP One",
        active: true,
        updatedAt: FieldValue.serverTimestamp(),
        createdAt: FieldValue.serverTimestamp(),
      },
      {merge: true},
    );

    const businesses = [
      {
        id: "biz_comidas",
        name: "Pepsi",
        legalName: "Inversiones Jesus Roberto y Roberto S de RL",
        rtn: "05019010335701",
        type: "foodService",
      },
      {
        id: "biz_tortilleria",
        name: "Tortillería",
        legalName: "Inversiones JARGU",
        rtn: "05019025293086",
        type: "tortilleria",
      },
      {
        id: "biz_sigua",
        name: "Sigua",
        legalName: "Inversiones Jesus Roberto y Roberto S de RL",
        rtn: "05019010335701",
        type: "sigua",
      },
    ] as const;

    for (const b of businesses) {
      await db.doc(`companies/${COMPANY_ID}/businesses/${b.id}`).set(
        {
          ...b,
          companyId: COMPANY_ID,
          address: "San Pedro Sula, Cortés",
          phone: "+504 9991-9145",
          email: "rpone@rpone.app",
          currencyCode: "HNL",
          active: true,
          updatedAt: FieldValue.serverTimestamp(),
          createdAt: FieldValue.serverTimestamp(),
        },
        {merge: true},
      );
    }

    const listed = await auth.listUsers(1000);
    const out: Array<{email: string; role: string; uid: string}> = [];

    for (const u of listed.users) {
      const email = (u.email ?? "").toLowerCase();
      const role =
        email === SUPER_ADMIN_EMAIL
          ? "superAdmin"
          : adminEmails.has(email)
            ? "admin"
            : "cashier";
      await db.doc(`companies/${COMPANY_ID}/members/${u.uid}`).set(
        {
          uid: u.uid,
          email: u.email ?? "",
          displayName: u.displayName || (u.email ?? "Usuario").split("@")[0],
          role,
          companyId: COMPANY_ID,
          businessIds: BUSINESS_IDS,
          active: true,
          updatedAt: FieldValue.serverTimestamp(),
          createdAt: FieldValue.serverTimestamp(),
        },
        {merge: true},
      );
      out.push({email: u.email ?? "", role, uid: u.uid});
    }

    res.json({status: "ok", companyId: COMPANY_ID, members: out});
  },
);
