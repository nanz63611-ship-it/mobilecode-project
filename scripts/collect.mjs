// 福利收集脚本：只访问公开接口，不登录、不绕过限制，不编造任何数据。
// 用法：node scripts/collect.mjs   （结果写入 web/data/deals.json）
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const UA = "redeem-hub/1.0 (GitHub Pages public deal aggregator)";
const OUT = path.join(path.dirname(fileURLToPath(import.meta.url)), "..", "web", "data", "deals.json");
const REGIONS = ["cn", "us"];
const KEEP_DAYS = 7;

const LIFETIME_RE = /lifetime|forever|permanent|one[- ]time|终身|永久|买断|\biap\b|in-app|pro unlock/i;
const TRIAL_RE = /free trial|trial|subscription|试用/i;

export function extractAppId(text) {
  const m = /apps?\.apple\.com\/(?:[a-z]{2}\/)?(?:app|[a-z-]+)\/[^\s)\]]*?id(\d{6,})/i.exec(text || "")
    || /itunes\.apple\.com\/[^\s)\]]*?id(\d{6,})/i.exec(text || "");
  return m ? m[1] : null;
}

export function extractCodes(text) {
  const out = new Set();
  const re = /(?:promo|offer|redeem|redemption|code|codes|兑换码)[^\n]{0,40}?[:：\s]\s*`?\b([A-Z0-9]{8,16})\b`?/gi;
  let m;
  while ((m = re.exec(text || ""))) {
    const c = m[1].toUpperCase();
    if (/\d/.test(c) && /[A-Z]/.test(c) && !/^HTTPS?/.test(c)) out.add(c);
  }
  return [...out];
}

export function extractOrigPrice(title) {
  const m = /([$¥€£]\s?\d+(?:[.,]\d+)?)\s*(?:→|->|=>|to|-->)\s*(?:free|\$?0(?:\.00)?)/i.exec(title || "");
  return m ? m[1].replace(/\s/g, "") : null;
}

// 解析一条 Reddit 帖子；无法判为 iOS 福利或已过期时返回 null
export function parsePost(d) {
  const title = d.title || "";
  const flair = d.link_flair_text || "";
  if (!/ios/i.test(title) && !/ios/i.test(flair)) return null;
  if (/expired|ended|过期/i.test(flair + " " + title)) return null;
  const body = (d.selftext || "") + "\n" + (d.url || "");
  const appId = extractAppId(body) || extractAppId(title);
  if (!appId) return null;
  const lifetime = LIFETIME_RE.test(title);
  const codes = extractCodes(body);
  if (!lifetime && TRIAL_RE.test(title) && !codes.length) return null; // 排除普通试用/订阅
  return {
    appId, title, lifetime, codes,
    origPrice: extractOrigPrice(title),
    url: "https://www.reddit.com" + (d.permalink || ""),
    created: d.created_utc ? new Date(d.created_utc * 1000).toISOString() : null,
  };
}

async function getJSON(url) {
  const r = await fetch(url, { headers: { "User-Agent": UA, Accept: "application/json" }, signal: AbortSignal.timeout(20000) });
  if (!r.ok) throw new Error("HTTP " + r.status);
  return r.json();
}

async function fetchReddit() {
  const src = { id: "reddit", name: "Reddit r/AppHookup", url: "https://www.reddit.com/r/AppHookup/", status: "ok", note: "", count: 0 };
  const posts = [];
  for (const host of ["www.reddit.com", "old.reddit.com"]) {
    try {
      const j = await getJSON(`https://${host}/r/AppHookup/new.json?limit=100&raw_json=1`);
      for (const c of j.data.children) { const p = parsePost(c.data); if (p) posts.push(p); }
      src.count = posts.length;
      src.note = `读取成功，解析出 ${posts.length} 条 iOS 福利`;
      return { src, posts };
    } catch (e) { src.note = `${host} 无法访问（${e.message}）`; }
  }
  src.status = "blocked";
  src.note += "；Reddit 拒绝了匿名访问，未绕过限制。";
  return { src, posts };
}

async function probe(id, name, url, note) {
  const src = { id, name, url, status: "unsupported", note, count: 0 };
  try {
    const r = await fetch(url, { headers: { "User-Agent": UA }, signal: AbortSignal.timeout(15000) });
    src.note = `${note}（站点可访问，HTTP ${r.status}）`;
  } catch (e) { src.status = "unreachable"; src.note = "站点无法访问，未采集。"; }
  return src;
}

async function lookup(ids, country) {
  const map = new Map();
  for (let i = 0; i < ids.length; i += 100) {
    const j = await getJSON(`https://itunes.apple.com/lookup?id=${ids.slice(i, i + 100).join(",")}&country=${country}&entity=software`);
    for (const r of j.results || []) map.set(String(r.trackId), r);
  }
  return map;
}

export async function main() {
  let prev = { deals: [] };
  try { prev = JSON.parse(fs.readFileSync(OUT, "utf8")); } catch {}
  const sources = [];
  const reddit = await fetchReddit();
  sources.push(reddit.src);
  sources.push(await probe("appraven", "AppRaven", "https://appraven.net", "页面由 JavaScript 渲染，没有公开文档接口，未接入"));
  sources.push(await probe("promies", "Promies", "https://promies.io", "未找到公开接口，未接入"));
  sources.push({ id: "dev", name: "开发者官方网站", url: "", status: "unsupported", note: "没有统一的公开接口，需逐个开发者添加，暂未接入。", count: 0 });

  const now = new Date().toISOString();
  const byKey = new Map();
  for (const d of prev.deals || []) byKey.set(d.key, d);
  for (const p of reddit.posts) {
    const type = p.lifetime ? "lifetime" : p.codes.length ? "code" : "free";
    const key = p.appId + ":" + type;
    const old = byKey.get(key);
    const codes = new Map((old?.codes || []).map(c => [c.code, c]));
    for (const c of p.codes) if (!codes.has(c)) codes.set(c, { code: c, verified: false });
    byKey.set(key, {
      ...(old || {}), key, appId: p.appId, type, title: p.title,
      origPrice: p.origPrice || old?.origPrice || null,
      codes: [...codes.values()],
      sourceName: "Reddit r/AppHookup", sourceUrl: p.url,
      firstSeen: old?.firstSeen || now, posted: p.created || old?.posted || null,
    });
  }

  const ids = [...new Set([...byKey.values()].map(d => d.appId))];
  const info = {};
  let lookupOK = true;
  if (ids.length) {
    try { for (const cc of REGIONS) info[cc] = await lookup(ids, cc); }
    catch (e) { lookupOK = false; console.error("iTunes 查询失败：", e.message); }
  }

  const deals = [];
  const cutoff = Date.now() - KEEP_DAYS * 86400000;
  for (const d of byKey.values()) {
    const regions = [], prices = {};
    let meta = null;
    for (const cc of REGIONS) {
      const r = info[cc]?.get(d.appId);
      if (!r) continue;
      meta = meta || r;
      prices[cc] = { price: r.price, text: r.formattedPrice || String(r.price) };
      if (d.type === "free" ? r.price === 0 : true) regions.push(cc);
    }
    if (lookupOK && !meta) continue;                       // 两区均无此应用
    if (lookupOK && !regions.length) continue;             // 已不免费：过期
    if (new Date(d.firstSeen).getTime() < cutoff && d.type !== "free") continue; // 过久的码/IAP 福利
    deals.push({
      ...d,
      name: meta?.trackName || d.name || d.title,
      icon: meta?.artworkUrl100 || d.icon || "",
      storeUrl: meta?.trackViewUrl ? meta.trackViewUrl.split("?")[0] : d.storeUrl || "",
      prices: lookupOK ? prices : d.prices || {},
      regions: lookupOK ? regions : d.regions || [],
      expiry: d.expiry || null,
      verified: d.type === "free" && lookupOK,             // 仅“价格已为0”可核实；兑换码和内购无法核实
    });
  }
  const rank = { lifetime: 0, code: 1, free: 2 };
  deals.sort((a, b) => rank[a.type] - rank[b.type] || String(b.posted).localeCompare(String(a.posted)));

  fs.mkdirSync(path.dirname(OUT), { recursive: true });
  fs.writeFileSync(OUT, JSON.stringify({ updated: now, sources, deals }, null, 1));
  console.log(`写入 ${deals.length} 条福利；Reddit：${reddit.src.status}`);
}

if (process.argv[1] === fileURLToPath(import.meta.url)) main();
