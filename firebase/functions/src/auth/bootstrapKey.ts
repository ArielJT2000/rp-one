import {timingSafeEqual} from "crypto";
import {defineString} from "firebase-functions/params";
import type {Request} from "firebase-functions/v2/https";

/**
 * Clave de utilidades HTTP (wipe/seed/migrate).
 * Configurar en firebase/functions/.env como BOOTSTRAP_KEY=… (mín. 16 chars).
 * No hardcodear en el repo.
 */
export const bootstrapKeyParam = defineString("BOOTSTRAP_KEY", {
  default: "",
  description: "Clave para endpoints HTTP de bootstrap (mín. 16 caracteres)",
});

function expectedBootstrapKey(): string {
  return (
    bootstrapKeyParam.value().trim() ||
    (process.env.BOOTSTRAP_KEY ?? "").trim()
  );
}

/**
 * Comparación en tiempo constante (evita filtrar longitud/clave por timing).
 */
export function isValidBootstrapKey(provided: string): boolean {
  const expected = expectedBootstrapKey();
  if (!expected || expected.length < 16) {
    return false;
  }
  const a = Buffer.from(provided);
  const b = Buffer.from(expected);
  if (a.length !== b.length) {
    // Compara contra sí mismo para no cortocircuitar por longitud.
    timingSafeEqual(a, Buffer.alloc(a.length, 0));
    return false;
  }
  return timingSafeEqual(a, b);
}

/**
 * Lee la clave solo de Authorization Bearer, header X-Bootstrap-Key o body.key.
 * Nunca desde query string (evita logs de URL / Referer).
 */
export function readBootstrapKeyFromRequest(req: Request): string {
  const auth = String(req.headers.authorization ?? "").trim();
  if (auth.toLowerCase().startsWith("bearer ")) {
    return auth.slice(7).trim();
  }
  const headerKey = String(req.headers["x-bootstrap-key"] ?? "").trim();
  if (headerKey) return headerKey;
  const body = req.body as {key?: unknown} | undefined;
  if (body && typeof body.key === "string") {
    return body.key.trim();
  }
  return "";
}

/** Exige POST + clave válida; escribe 403/405 y retorna false si falla. */
export function assertBootstrapHttp(req: Request, res: {
  status: (code: number) => {json: (body: unknown) => void};
}): boolean {
  if (req.method !== "POST") {
    res.status(405).json({
      error: "Usa POST. Envía la clave en Authorization: Bearer <BOOTSTRAP_KEY> o body.key (no en la URL).",
    });
    return false;
  }
  if (!isValidBootstrapKey(readBootstrapKeyFromRequest(req))) {
    res.status(403).json({
      error: "key inválida o BOOTSTRAP_KEY no configurada",
    });
    return false;
  }
  return true;
}
