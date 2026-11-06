import {HttpsError} from "firebase-functions/v2/https";
import {getFirestore} from "firebase-admin/firestore";

export type MemberData = {
  active?: boolean;
  role?: string;
  email?: string;
};

/**
 * Exige miembro activo de la compañía. Devuelve el doc de member.
 */
export async function assertActiveMember(
  uid: string,
  companyId: string,
): Promise<MemberData> {
  const snap = await getFirestore()
    .doc(`companies/${companyId}/members/${uid}`)
    .get();
  if (!snap.exists) {
    throw new HttpsError(
      "permission-denied",
      "No eres miembro de esta compañía.",
    );
  }
  const data = (snap.data() ?? {}) as MemberData;
  if (data.active !== true) {
    throw new HttpsError("permission-denied", "Tu membresía no está activa.");
  }
  return data;
}

export function assertRole(
  member: MemberData,
  allowed: string[],
): void {
  const role = String(member.role ?? "");
  if (!allowed.includes(role)) {
    throw new HttpsError(
      "permission-denied",
      "No tienes permiso para esta acción.",
    );
  }
}
