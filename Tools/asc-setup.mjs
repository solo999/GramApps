#!/usr/bin/env node
// Заполняет карточку приложения в App Store Connect из AppStore/metadata.json и AppStore/screenshots.
// Повторный запуск безопасен: что уже заполнено, перезаписывается теми же значениями.
//   node Tools/asc-setup.mjs com.grammon.calc [--build]      (--build — привязать последнюю обработанную сборку)
// Карточку (New App) API создавать не умеет — её создают в веб-кабинете.
// В веб-кабинете остаются: «App Privacy» (ответы о данных) и кнопка отправки на проверку.
import { readFileSync, readdirSync, statSync } from "node:fs";
import { createHash } from "node:crypto";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { asc } from "./asc.mjs";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");
const meta = JSON.parse(readFileSync(join(ROOT, "AppStore/metadata.json"), "utf8"));
const bundleId = process.argv[2];
const wantBuild = process.argv.includes("--build");
const m = meta.apps[bundleId];
if (!m) { console.error(`нет ${bundleId} в metadata.json`); process.exit(1); }
const C = meta.common;

async function call(method, path, body) {
  const r = await asc(method, path, body);
  if (!r.ok) throw new Error(`${method} ${path} → HTTP ${r.status}\n${r.text.slice(0, 1500)}`);
  return r.json;
}
const step = (s) => console.log(`• ${s}`);

// ── приложение
const apps = await call("GET", `/v1/apps?filter[bundleId]=${bundleId}`);
const app = apps.data.find((a) => a.attributes.bundleId === bundleId);
if (!app) { console.error(`карточки ${bundleId} в App Store Connect ещё нет`); process.exit(2); }
step(`приложение ${app.attributes.name} (${app.id})`);

await call("PATCH", `/v1/apps/${app.id}`, { data: { type: "apps", id: app.id, attributes: {
  contentRightsDeclaration: m.thirdPartyContent ? "USES_THIRD_PARTY_CONTENT" : "DOES_NOT_USE_THIRD_PARTY_CONTENT",
} } });
step("права на контент");

// ── appInfo: категории, название, подзаголовок, политика
const infos = await call("GET", `/v1/apps/${app.id}/appInfos`);
const info = infos.data.find((i) => ["PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED"].includes(i.attributes.state ?? i.attributes.appStoreState)) ?? infos.data[0];
await call("PATCH", `/v1/appInfos/${info.id}`, { data: { type: "appInfos", id: info.id, relationships: {
  primaryCategory: { data: { type: "appCategories", id: m.primaryCategory } },
  secondaryCategory: { data: { type: "appCategories", id: m.secondaryCategory } },
} } });
step(`категории ${m.primaryCategory} / ${m.secondaryCategory}`);

const infoLocs = await call("GET", `/v1/appInfos/${info.id}/appInfoLocalizations`);
for (const [locale, L] of Object.entries(m.localizations)) {
  const infoLoc = infoLocs.data.find((l) => l.attributes.locale === locale);
  const infoAttrs = { name: L.name, subtitle: L.subtitle, privacyPolicyUrl: m.privacyPolicyUrl };
  if (infoLoc) await call("PATCH", `/v1/appInfoLocalizations/${infoLoc.id}`, { data: { type: "appInfoLocalizations", id: infoLoc.id, attributes: infoAttrs } });
  else await call("POST", "/v1/appInfoLocalizations", { data: { type: "appInfoLocalizations", attributes: { locale, ...infoAttrs }, relationships: { appInfo: { data: { type: "appInfos", id: info.id } } } } });
}
step("название, подзаголовок, политика конфиденциальности");

// ── возрастной рейтинг: ничего такого нет → 4+
const age = await call("GET", `/v1/appInfos/${info.id}/ageRatingDeclaration`);
const ageAttrs = {};
for (const [k, v] of Object.entries(age.data.attributes)) {
  if (typeof v === "boolean" || k === "gambling" || k === "unrestrictedWebAccess" || k === "lootBox"
      || k === "messagingAndChat" || k === "userGeneratedContent" || k === "advertising" || k === "parentalControls"
      || k === "ageAssurance" || k === "healthOrWellnessTopics") {
    if (typeof v === "boolean" || v === null) ageAttrs[k] = false;
  } else if (k === "kidsAgeBand" || k === "ageRatingOverride" || k === "ageRatingOverrideV2" || k === "koreaAgeRatingOverride" || k === "developerAgeRatingInfoUrl" || k === "gracRatingClassificationNumber") {
    // оставить как есть
  } else if (typeof v === "string" || v === null) {
    ageAttrs[k] = "NONE";
  }
}
// у новых полей значение null, тип узнаём из ответа об ошибке и повторяем
for (let i = 0; i < 3; i++) {
  const r = await asc("PATCH", `/v1/ageRatingDeclarations/${age.data.id}`, { data: { type: "ageRatingDeclarations", id: age.data.id, attributes: ageAttrs } });
  if (r.ok) break;
  const errs = r.json?.errors ?? [];
  const fix = errs.filter((e) => /Expected a BOOLEAN/.test(e.detail ?? "")).map((e) => e.source.pointer.split("/").pop());
  if (!fix.length || i === 2) throw new Error("возрастной рейтинг: " + JSON.stringify(errs.map((e) => e.detail)));
  for (const k of fix) ageAttrs[k] = false;
}
step("возрастной рейтинг 4+");

// ── версия 1.0 для macOS
const vers = await call("GET", `/v1/apps/${app.id}/appStoreVersions?filter[platform]=MAC_OS`);
const ver = vers.data.find((v) => ["PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED"].includes(v.attributes.appStoreState ?? v.attributes.appVersionState)) ?? vers.data[0];
if (!ver) throw new Error("нет версии для macOS");
await call("PATCH", `/v1/appStoreVersions/${ver.id}`, { data: { type: "appStoreVersions", id: ver.id, attributes: { copyright: C.copyright, releaseType: "AFTER_APPROVAL" } } });
step(`версия ${ver.attributes.versionString}: copyright, выпуск сразу после одобрения`);

const verLocs = await call("GET", `/v1/appStoreVersions/${ver.id}/appStoreVersionLocalizations`);
let verLoc; // первая (основная) локаль — для скриншотов
for (const [locale, L] of Object.entries(m.localizations)) {
  let vl = verLocs.data.find((l) => l.attributes.locale === locale);
  const verAttrs = { description: L.description, keywords: L.keywords, promotionalText: L.promotionalText, supportUrl: C.supportUrl };
  if (vl) await call("PATCH", `/v1/appStoreVersionLocalizations/${vl.id}`, { data: { type: "appStoreVersionLocalizations", id: vl.id, attributes: verAttrs } });
  else vl = (await call("POST", "/v1/appStoreVersionLocalizations", { data: { type: "appStoreVersionLocalizations", attributes: { locale, ...verAttrs }, relationships: { appStoreVersion: { data: { type: "appStoreVersions", id: ver.id } } } } })).data;
  verLoc ??= vl;
}
step("описание, ключевые слова, рекламный текст, поддержка");

// ── данные для проверки
const rd = await asc("GET", `/v1/appStoreVersions/${ver.id}/appStoreReviewDetail`);
// Контакты для проверяющего лежат вне репозитория: AppStore/review-contact.json (в .gitignore).
const review = JSON.parse(readFileSync(join(ROOT, "AppStore/review-contact.json"), "utf8"));
const rdAttrs = { ...review, notes: m.reviewNotes };
if (rd.ok && rd.json?.data) await call("PATCH", `/v1/appStoreReviewDetails/${rd.json.data.id}`, { data: { type: "appStoreReviewDetails", id: rd.json.data.id, attributes: rdAttrs } });
else await call("POST", "/v1/appStoreReviewDetails", { data: { type: "appStoreReviewDetails", attributes: rdAttrs, relationships: { appStoreVersion: { data: { type: "appStoreVersions", id: ver.id } } } } });
step("контакты и заметки для проверяющего");

// ── скриншоты
const prefix = bundleId.endsWith(".calc") ? "calc-" : "currency-";
const dir = join(ROOT, "AppStore/screenshots");
const files = readdirSync(dir).filter((f) => f.startsWith(prefix) && f.endsWith(".png")).sort((a, b) => {
  const k = (f) => `${f.match(/-(\d)-/)[1]}${f.includes("dark") ? 0 : 1}`;
  return k(a).localeCompare(k(b));
});
const sets = await call("GET", `/v1/appStoreVersionLocalizations/${verLoc.id}/appScreenshotSets?include=appScreenshots`);
let set = sets.data.find((s) => s.attributes.screenshotDisplayType === "APP_DESKTOP");
if (!set) set = (await call("POST", "/v1/appScreenshotSets", { data: { type: "appScreenshotSets", attributes: { screenshotDisplayType: "APP_DESKTOP" }, relationships: { appStoreVersionLocalization: { data: { type: "appStoreVersionLocalizations", id: verLoc.id } } } } })).data;
const existing = await call("GET", `/v1/appScreenshotSets/${set.id}/appScreenshots`);
for (const s of existing.data) await call("DELETE", `/v1/appScreenshots/${s.id}`);
for (const f of files) {
  const buf = readFileSync(join(dir, f));
  const res = (await call("POST", "/v1/appScreenshots", { data: { type: "appScreenshots", attributes: { fileName: f, fileSize: buf.length }, relationships: { appScreenshotSet: { data: { type: "appScreenshotSets", id: set.id } } } } })).data;
  for (const op of res.attributes.uploadOperations) {
    const headers = Object.fromEntries((op.requestHeaders ?? []).map((h) => [h.name, h.value]));
    const put = await fetch(op.url, { method: op.method, headers, body: buf.subarray(op.offset, op.offset + op.length) });
    if (!put.ok) throw new Error(`загрузка ${f}: HTTP ${put.status}`);
  }
  await call("PATCH", `/v1/appScreenshots/${res.id}`, { data: { type: "appScreenshots", id: res.id, attributes: { uploaded: true, sourceFileChecksum: createHash("md5").update(buf).digest("hex") } } });
  step(`скриншот ${f}`);
}

// ── цена: бесплатно
const points = await call("GET", `/v1/apps/${app.id}/appPricePoints?filter[territory]=USA&limit=200`);
const free = points.data.find((p) => Number(p.attributes.customerPrice) === 0);
const ps = await asc("POST", "/v1/appPriceSchedules", {
  data: { type: "appPriceSchedules", relationships: {
    app: { data: { type: "apps", id: app.id } },
    baseTerritory: { data: { type: "territories", id: "USA" } },
    manualPrices: { data: [{ type: "appPrices", id: "${free}" }] },
  } },
  included: [{ type: "appPrices", id: "${free}", attributes: { startDate: null }, relationships: { appPricePoint: { data: { type: "appPricePoints", id: free.id } } } }],
});
step(ps.ok ? "цена: бесплатно" : `цена: HTTP ${ps.status} ${ps.text.slice(0, 300)}`);

// ── доступность: все страны и новые страны, кроме материкового Китая
// (там для новых приложений нужны декларация AIGC и отчёт об оценке безопасности).
const terr = await call("GET", "/v1/territories?limit=200");
const av = await asc("POST", "/v2/appAvailabilities", {
  data: { type: "appAvailabilities", attributes: { availableInNewTerritories: true }, relationships: {
    app: { data: { type: "apps", id: app.id } },
    territoryAvailabilities: { data: terr.data.map((t) => ({ type: "territoryAvailabilities", id: `\${${t.id}}` })) },
  } },
  included: terr.data.map((t) => ({ type: "territoryAvailabilities", id: `\${${t.id}}`, attributes: { available: t.id !== "CHN" }, relationships: { territory: { data: { type: "territories", id: t.id } } } })),
});
step(av.ok ? `доступно в ${terr.data.length} странах` : `доступность: HTTP ${av.status} ${av.text.slice(0, 300)}`);

// ── сборка
if (wantBuild) {
  const builds = await call("GET", `/v1/builds?filter[app]=${app.id}&filter[processingState]=VALID&sort=-uploadedDate&limit=1`);
  const b = builds.data[0];
  if (!b) step("обработанной сборки пока нет");
  else {
    await call("PATCH", `/v1/appStoreVersions/${ver.id}`, { data: { type: "appStoreVersions", id: ver.id, relationships: { build: { data: { type: "builds", id: b.id } } } } });
    step(`сборка ${b.attributes.version} привязана`);
  }
}
console.log("Готово. Осталось в веб-кабинете: App Privacy → «Data Not Collected», затем «Add for Review».");
