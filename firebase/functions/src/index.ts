import * as admin from "firebase-admin";
import {onCall, HttpsError} from "firebase-functions/v2/https";
import {FieldValue, getFirestore} from "firebase-admin/firestore";
import {setGlobalOptions} from "firebase-functions/v2";

import {assertActiveMember, assertRole} from "./auth/member";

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

export {syncInventoryToSheet} from "./sheets/syncInventory";

export {
  importFinanceFromSheet,
  importInventoryFromSheet,
  pullSheetsNow,
  pullSheetsScheduled,
} from "./sheets/importFromSheet";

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
  if (idempotencyKey.length > 128) {
    throw new HttpsError("invalid-argument", "idempotencyKey demasiado largo.");
  }

  const companyId =
    typeof data.companyId === "string" && data.companyId.trim()
      ? data.companyId.trim()
      : DEFAULT_COMPANY;

  const member = await assertActiveMember(request.auth.uid, companyId);
  assertRole(member, ["superAdmin", "admin"]);

  const amountCents = Number(data.amountCents ?? 0);
  const type =
    typeof data.type === "string" ? data.type.trim() : "adjustment";
  const businessId =
    typeof data.businessId === "string" ? data.businessId.trim() : "";
  const note = typeof data.note === "string" ? data.note.trim().slice(0, 2000) : "";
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
    type: type.slice(0, 64),
    amountCents: Math.trunc(amountCents),
    currency: currency.slice(0, 8),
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

  const member = await assertActiveMember(request.auth.uid, companyId);
  assertRole(member, ["superAdmin", "admin"]);

  const action =
    typeof data.action === "string" ? data.action.trim() : "";
  if (!action) {
    throw new HttpsError("invalid-argument", "action es obligatorio.");
  }
  if (action.length > 200) {
    throw new HttpsError("invalid-argument", "action demasiado largo.");
  }

  const entityType =
    typeof data.entityType === "string" ? data.entityType.trim().slice(0, 64) : "";
  const entityId =
    typeof data.entityId === "string" ? data.entityId.trim().slice(0, 128) : "";
  const detail =
    typeof data.detail === "string"
      ? data.detail.trim().slice(0, 4000)
      : data.detail != null
        ? JSON.stringify(data.detail).slice(0, 4000)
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
