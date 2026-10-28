import * as admin from "firebase-admin";
import {onCall, HttpsError} from "firebase-functions/v2/https";
import {FieldValue, getFirestore} from "firebase-admin/firestore";
import {setGlobalOptions} from "firebase-functions/v2";

export {bootstrapCompanyMembers} from "./bootstrap/seedMembers";
export {seedMembersHttp} from "./bootstrap/seedMembersHttp";
export {wipeFinanceHttp} from "./bootstrap/wipeFinanceHttp";
export {migrateVentasSheetsHttp} from "./bootstrap/migrateVentasSheetsHttp";
export {onAuthUserCreated} from "./bootstrap/onAuthUserCreated";

export {
  syncReceiptToSheet,
  syncIncomeToSheet,
  formatReceiptSheet,
  updateIncomeCollectionStatus,
  updateExpensePayableStatus,
} from "./sheets/syncReceipt";

setGlobalOptions({region: "us-central1"});
admin.initializeApp();

const DEFAULT_COMPANY = "company_demo_hn";

/**
 * Crea (o reutiliza) una transacción con idempotencia.
 * Doc: companies/{companyId}/transactions/{idempotencyKey}
 */
export const createTransaction = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Se requiere autenticación.");
  }

  const data = (request.data ?? {}) as Record<string, unknown>;
  const idempotencyKey =
    typeof data.idempotencyKey === "string" ? data.idempotencyKey.trim() : "";
  if (!idempotencyKey) {
    throw new HttpsError(
      "invalid-argument",
      "idempotencyKey es obligatorio.",
    );
  }

  const companyId =
    typeof data.companyId === "string" && data.companyId.trim()
      ? data.companyId.trim()
      : DEFAULT_COMPANY;
  const amountCents = Number(data.amountCents ?? 0);
  const type =
    typeof data.type === "string" ? data.type.trim() : "adjustment";
  const businessId =
    typeof data.businessId === "string" ? data.businessId.trim() : "";
  const note = typeof data.note === "string" ? data.note.trim() : "";
  const currency =
    typeof data.currency === "string" ? data.currency.trim() : "HNL";

  if (!Number.isFinite(amountCents)) {
    throw new HttpsError("invalid-argument", "amountCents inválido.");
  }

  const db = getFirestore();
  const ref = db
    .collection("companies")
    .doc(companyId)
    .collection("transactions")
    .doc(idempotencyKey);

  const existing = await ref.get();
  if (existing.exists) {
    return {
      status: "ok",
      reused: true,
      transactionId: existing.id,
      data: existing.data(),
    };
  }

  const payload = {
    id: idempotencyKey,
    companyId,
    businessId,
    type,
    amountCents: Math.trunc(amountCents),
    currency,
    note,
    createdByUid: request.auth.uid,
    createdAt: FieldValue.serverTimestamp(),
  };
  await ref.set(payload);

  return {
    status: "ok",
    reused: false,
    transactionId: idempotencyKey,
    data: payload,
  };
});

/**
 * Escribe un registro de auditoría (solo backend / callable autenticado).
 * Doc: companies/{companyId}/audit_logs/{autoId}
 */
export const writeAuditLog = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Se requiere autenticación.");
  }

  const data = (request.data ?? {}) as Record<string, unknown>;
  const companyId =
    typeof data.companyId === "string" && data.companyId.trim()
      ? data.companyId.trim()
      : DEFAULT_COMPANY;
  const action =
    typeof data.action === "string" ? data.action.trim() : "";
  if (!action) {
    throw new HttpsError("invalid-argument", "action es obligatorio.");
  }

  const entityType =
    typeof data.entityType === "string" ? data.entityType.trim() : "";
  const entityId =
    typeof data.entityId === "string" ? data.entityId.trim() : "";
  const detail =
    typeof data.detail === "string"
      ? data.detail.trim()
      : data.detail != null
        ? JSON.stringify(data.detail)
        : "";

  const db = getFirestore();
  const ref = db
    .collection("companies")
    .doc(companyId)
    .collection("audit_logs")
    .doc();

  const payload = {
    id: ref.id,
    companyId,
    action,
    entityType,
    entityId,
    detail,
    actorUid: request.auth.uid,
    createdAt: FieldValue.serverTimestamp(),
  };
  await ref.set(payload);

  return {status: "ok", auditId: ref.id};
});
