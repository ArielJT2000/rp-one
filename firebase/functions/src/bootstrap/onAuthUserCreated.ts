import * as functions from "firebase-functions/v1";
import {getFirestore, FieldValue} from "firebase-admin/firestore";

const COMPANY_ID = "company_demo_hn";
const BUSINESS_IDS = ["biz_comidas", "biz_tortilleria", "biz_sigua"];

/**
 * Al crear un usuario en Authentication, crea su member en Firestore
 * con role = cashier (luego se puede subir a admin / superAdmin a mano).
 */
export const onAuthUserCreated = functions
  .region("us-central1")
  .auth.user()
  .onCreate(async (user) => {
    const db = getFirestore();
    const email = user.email ?? "";
    const displayName =
      user.displayName?.trim() ||
      (email.includes("@") ? email.split("@")[0] : "Usuario");

    await db.doc(`companies/${COMPANY_ID}`).set(
      {
        id: COMPANY_ID,
        name: "RP One",
        legalName: "RP One",
        active: true,
        updatedAt: FieldValue.serverTimestamp(),
      },
      {merge: true},
    );

    const ref = db.doc(`companies/${COMPANY_ID}/members/${user.uid}`);
    const existing = await ref.get();
    if (existing.exists) {
      // No pisar un rol ya asignado (p. ej. por seed o edición manual).
      return;
    }

    await ref.set({
      uid: user.uid,
      email,
      displayName,
      role: "cashier",
      companyId: COMPANY_ID,
      businessIds: BUSINESS_IDS,
      active: true,
      createdAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });
  });
