# Estructura Firestore (preparación)

Colección raíz:

```
companies/{companyId}
  businesses/{businessId}
  members/{uid}
  accounts/{accountId}
  categories/{categoryId}
  suppliers/{supplierId}
  customers/{customerId}
  documents/{documentId}
  transactions/{txId}
  payments/{paymentId}
  receivables/{id}
  payables/{id}
  cash_sessions/{id}
  audit_logs/{id}      # solo backend
  notifications/{id}
  settings/{id}
```

## Campos clave (negocio)

- `id`, `name`, `legalName`, `rtn`, `address`, `phone`, `email`
- `type`: `foodService` | `tortilleria` | `other`
- `currencyCode`, `active`, `createdAt`, `updatedAt`
- `logoUrl` (Storage)

## Montos

Siempre enteros en **centavos**. Formateo solo en UI (`MoneyCents`).

## Idempotencia

Operaciones mutables (`createTransaction`, pagos) deben enviar `idempotencyKey` y resolverse en Cloud Functions.
