import {getAuth} from "firebase-admin/auth";
import {getFirestore, FieldValue} from "firebase-admin/firestore";
import {onRequest} from "firebase-functions/v2/https";

const COMPANY_ID = "company_demo_hn";
const BUSINESS_IDS = ["biz_comidas", "biz_tortilleria", "biz_sigua"];
/** Clave de un solo uso para sembrar desde terminal (no es secreto de producción). */
const BOOTSTRAP_KEY = "rp-one-seed-2026";

/**
 * HTTP: siembra compañía + members para todos los usuarios de Auth.
 * GET/POST ?key=rp-one-seed-2026
 */
export const seedMembersHttp = onRequest(
  {region: "us-central1"},
  async (req, res) => {
    const key = String(req.query.key ?? req.body?.key ?? "");
    if (key !== BOOTSTRAP_KEY) {
      res.status(403).json({error: "key inválida"});
      return;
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
        email === "rpone@rpone.app" ? "superAdmin" : "admin";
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
