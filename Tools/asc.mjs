#!/usr/bin/env node
// Минимальный клиент App Store Connect API.
// Ключ — тот же, что у GrammON: ~/.config/grammon/appstore-connect.env (ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH).
//   node Tools/asc.mjs GET /v1/apps?filter[bundleId]=com.grammon.calc
//   node Tools/asc.mjs POST /v1/bundleIds '{"data":{...}}'      (тело — JSON или @файл)
// Также экспортирует asc() для других скриптов.
import { readFileSync } from "node:fs";
import { createPrivateKey, sign } from "node:crypto";
import { homedir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const envPath = join(homedir(), ".config/grammon/appstore-connect.env");
const env = Object.fromEntries(
  readFileSync(envPath, "utf8").split("\n").map((l) => l.trim()).filter((l) => l && !l.startsWith("#"))
    .map((l) => { const i = l.indexOf("="); return [l.slice(0, i), l.slice(i + 1).replace(/^["']|["']$/g, "")]; }),
);
const keyPath = (env.ASC_KEY_PATH || join(homedir(), `.config/grammon/AuthKey_${env.ASC_KEY_ID}.p8`)).replace(/^~/, homedir());
const key = createPrivateKey(readFileSync(keyPath));

const b64 = (o) => Buffer.from(typeof o === "string" ? o : JSON.stringify(o)).toString("base64url");
function token() {
  const now = Math.floor(Date.now() / 1000);
  const head = b64({ alg: "ES256", kid: env.ASC_KEY_ID, typ: "JWT" });
  const body = b64({ iss: env.ASC_ISSUER_ID, iat: now, exp: now + 600, aud: "appstoreconnect-v1" });
  const sig = sign("sha256", Buffer.from(`${head}.${body}`), { key, dsaEncoding: "ieee-p1363" }).toString("base64url");
  return `${head}.${body}.${sig}`;
}

export async function asc(method, path, body) {
  const url = path.startsWith("http") ? path : `https://api.appstoreconnect.apple.com${path}`;
  const res = await fetch(url, {
    method,
    headers: { Authorization: `Bearer ${token()}`, ...(body ? { "Content-Type": "application/json" } : {}) },
    body: body ? JSON.stringify(body) : undefined,
  });
  const text = await res.text();
  let json = null;
  try { json = text ? JSON.parse(text) : null; } catch { /* не JSON */ }
  return { ok: res.ok, status: res.status, json, text };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const [method = "GET", path = "/v1/apps", raw] = process.argv.slice(2);
  const body = raw ? JSON.parse(raw.startsWith("@") ? readFileSync(raw.slice(1), "utf8") : raw) : undefined;
  const r = await asc(method, path, body);
  console.log(`HTTP ${r.status}`);
  console.log(r.json ? JSON.stringify(r.json, null, 2) : r.text);
  if (!r.ok) process.exit(1);
}
