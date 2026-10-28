import {getAuth} from "firebase-admin/auth";
import {getFirestore, FieldValue} from "firebase-admin/firestore";
import {onCall, HttpsError} from "firebase-functions/v2/https";

const COMPANY_ID = "company_demo_hn";
const BUSINESS_IDS = ["biz_comidas", "biz_tortilleria", "biz_sigua"];

/**
 * Crea la compañía y documentos members/{uid} para todos los usuarios Auth.
 * El llamador queda como superAdmin; el resto como admin (ajustable en la app).
 */
export const bootstrapCompanyMembers = onCall(
  {region: "us-central1"},
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Debes iniciar sesión.");
    }

    const db = getFirestore();
    const auth = getAuth();
    const callerUid = request.auth.uid;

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

    const listed = await auth.listUsers(1000);
    let created = 0;
    for (const u of listed.users) {
      const email = u.email ?? "";
      const role = u.uid === callerUid ? "superAdmin" : "admin";
      await db.doc(`companies/${COMPANY_ID}/members/${u.uid}`).set(
        {
          uid: u.uid,
          email,
          displayName: u.displayName || email.split("@")[0] || "Usuario",
          role,
          companyId: COMPANY_ID,
          businessIds: BUSINESS_IDS,
          active: true,
          updatedAt: FieldValue.serverTimestamp(),
          createdAt: FieldValue.serverTimestamp(),
        },
        {merge: true},
      );
      created += 1;
    }

    return {
      status: "ok",
      companyId: COMPANY_ID,
      members: created,
    };
  },
);
