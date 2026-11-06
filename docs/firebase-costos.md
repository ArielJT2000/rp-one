# Protocolo de costos y consumo — RP One

Proyecto Firebase: `rp-one-7936a` (Blaze). Región Functions: `us-central1`.

## Qué consume más

| Servicio | Origen principal | ¿Excel local lo eleva? |
|----------|------------------|------------------------|
| Cloud Functions | Sync Google Sheets (cada ingreso/gasto/saldar) | No |
| Firestore | Panel en vivo, inventario, members | Poco (+2 writes/movimiento inventario) |
| Storage | Fotos de comprobantes | No |
| Hosting | App web | No |

El export Excel se genera **en el dispositivo** desde datos ya cargados. No llama Functions ni Sheets.

## Estimación típica (3 usuarios, 2–4 movimientos/día + Sheets)

| Métrica | Orden de magnitud | Alerta |
|---------|-------------------|--------|
| Functions invocaciones | 50–150 / día | > 2 000 / día sostenido |
| Firestore lecturas | panel + listeners | > 50 000 / día |
| Storage subido | fotos | > 1 GB / mes |
| Sheets API (Google) | fuera de Firebase | errores 429 en logs |

Inventario: ~2–5 escrituras por entrada/salida; impacto menor frente a Sheets.

## Alertas recomendadas (GCP Billing)

1. Budget mensual con umbrales **$5 / $25 / $50**.
2. Alertas de uso: Functions invocations, Firestore reads/writes.
3. Revisar Usage en Firebase Console cada mes.

## Controles anti-disparo (ya en el código)

- Endpoints HTTP bootstrap (`seed` / `wipe` / `migrate`) exigen **POST** + `BOOTSTRAP_KEY` en `.env` (mín. 16 chars) vía `Authorization: Bearer` / `X-Bootstrap-Key` / `body.key` (nunca query). Sin clave → rechazan.
- Callables Sheets / audit / transaction verifican **miembro activo**.
- Payloads Sheets con tope de longitud en strings.
- Storage solo para miembros de la compañía (reglas Firestore lookup).
- Inventario: un listener por negocio seleccionado (no los tres a la vez).
- Sheets: best-effort desde la app; fallos no reintentan en bucle infinito.

## Operación

```bash
# BOOTSTRAP_KEY en firebase/functions/.env (mín. 16 chars)

# Desplegar reglas endurecidas
firebase deploy --only firestore:rules,firestore:indexes,storage --project rp-one-7936a
firebase deploy --only functions --project rp-one-7936a
```

Si el consumo se dispara: revisar logs de `wipeFinanceHttp` / callables, desactivar temporalmente sync Sheets (quitar secrets de service account) y revisar listeners abiertos en clientes.
