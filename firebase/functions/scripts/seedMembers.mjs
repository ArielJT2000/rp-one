/**
 * Siembra compañía + miembros (roles) en Firestore con Admin SDK.
 * Uso desde firebase/functions:
 *   GOOGLE_APPLICATION_CREDENTIALS=./service-account.json node scripts/seedMembers.mjs
 * o con Application Default Credentials ya configuradas.
 */
import {initializeApp, cert, applicationDefault, getApps} from "firebase-admin/app";
import {getFirestore, FieldValue} from "firebase-admin/firestore";
import {readFileSync, existsSync} from "fs";
import {dirname, join} from "path";
import {fileURLToPath} from "url";

const __dirname = dirname(fileURLToPath(import.meta.url));
const companyId = "company_demo_hn";
const businessIds = ["biz_comidas", "biz_tortilleria", "biz_sigua"];

const members = [
  {
    uid: "eaw2dTFb78YrEjkHdERUimdd2Rq2",
    email: "rpone@rpone.app",
    displayName: "RP One",
    role: "superAdmin",
  },
  {
    uid: "GpiMRHhUfeQxa9fFeQvxBJaGuiH2",
    email: "arielproyects@gmail.com",
    displayName: "Ariel",
    role: "admin",
  },
];

if (!getApps().length) {
  const localSa = join(__dirname, "../service-account.json");
  if (existsSync(localSa)) {
    initializeApp({
      credential: cert(JSON.parse(readFileSync(localSa, "utf8"))),
      projectId: "rp-one-7936a",
    });
  } else {
    initializeApp({
      credential: applicationDefault(),
      projectId: "rp-one-7936a",
    });
  }
}

const db = getFirestore();

async function main() {
  await db.doc(`companies/${companyId}`).set(
    {
      id: companyId,
      name: "RP One",
      legalName: "RP One",
      active: true,
      updatedAt: FieldValue.serverTimestamp(),
      createdAt: FieldValue.serverTimestamp(),
    },
    {merge: true},
  );

  for (const m of members) {
    await db.doc(`companies/${companyId}/members/${m.uid}`).set(
      {
        uid: m.uid,
        email: m.email,
        displayName: m.displayName,
        role: m.role,
        companyId,
        businessIds,
        active: true,
        updatedAt: FieldValue.serverTimestamp(),
        createdAt: FieldValue.serverTimestamp(),
      },
      {merge: true},
    );
    console.log(`OK ${m.email} → ${m.role}`);
  }
  console.log("Seed listo.");
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
