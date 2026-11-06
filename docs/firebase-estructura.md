# Estructura Firestore (preparación)

Colección raíz:

```
companies/{companyId}
  businesses/{businessId}
    inventory_items/{itemId}
    inventory_movements/{movId}
  members/{uid}
  accounts/{accountId}
  categories/{categoryId}
  suppliers/{supplierId}
  customers/{customerId}
  documents/{documentId}
  transactions/{txId}
  payments/{paymentId}
  incomes/{incomeId}
  expenses/{expenseId}
  receivables/{id}
  payables/{id}
  cash_sessions/{id}
  audit_logs/{id}      # solo backend
  notifications/{id}
  settings/{id}
```

Inventario activo en Pepsi (`biz_comidas`) y Tortillería (`biz_tortilleria`).

## Campos clave (negocio)

- `id`, `name`, `legalName`, `rtn`, `address`, `phone`, `email`
- `type`: `foodService` | `tortilleria` | `other`
- `currencyCode`, `active`, `createdAt`, `updatedAt`
- `logoUrl` (Storage)

## Montos

Siempre enteros en **centavos**. Formateo solo en UI (`MoneyCents`).

## Idempotencia

Operaciones mutables (`createTransaction`, pagos) deben enviar `idempotencyKey` y resolverse en Cloud Functions.
