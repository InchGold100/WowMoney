// Server-side analysis for the WowMoney web page. Mirrors the in-game addon.
import { DATA } from '../data.js';

const ITEMS = DATA.items;
const RECIPES = DATA.recipes;
const PROFS = DATA.professions;
const DE = DATA.de;
const AH_CUT = 0.95;

const DEFAULT_SETTINGS = {
  window: 14,
  minDays: 3,
  discount: 25,
  minProfit: 10000,
  minROI: 15,
  minPrice: 0,
  includeGear: true,
};

const itemCache = new Map();

export function item(id) {
  const key = String(id);
  const hit = itemCache.get(key);
  if (hit) return hit;
  const raw = ITEMS[key];
  if (!raw) return null;
  const value = {
    id: Number(id),
    name: raw[0],
    q: raw[1],
    ilvl: raw[2],
    sell: raw[3],
    icon: raw[4],
    cls: raw[5],
    sub: raw[6],
  };
  itemCache.set(key, value);
  return value;
}

export function profession(skill) {
  const p = PROFS[String(skill)];
  return p ? { name: p[0], icon: p[1] } : { name: `专业 ${skill}`, icon: 0 };
}

function today() {
  const epoch = Math.floor(new Date(2020, 0, 1, 0, 0, 0).getTime() / 1000);
  return Math.floor((Date.now() / 1000 - epoch) / 86400);
}

function median(sorted) {
  const n = sorted.length;
  if (n === 0) return null;
  if (n % 2 === 1) return sorted[(n - 1) / 2];
  return (sorted[n / 2 - 1] + sorted[n / 2]) / 2;
}

function avg(list) {
  if (!list.length) return 0;
  let sum = 0;
  for (const v of list) sum += v;
  return sum / list.length;
}

function isObject(v) {
  return v !== null && typeof v === 'object' && !Array.isArray(v);
}

function isItemKey(key) {
  return /^\d+$/.test(key) || /^g:\d+:\d+$/.test(key);
}

function looksLikePrices(obj) {
  if (!isObject(obj)) return false;
  let checked = 0;
  for (const [key, value] of Object.entries(obj)) {
    if (key === '__dbversion') continue;
    if (isItemKey(key)) {
      if (typeof value === 'number' || (isObject(value) && (value.m !== undefined || value.l || value.h))) {
        return true;
      }
    }
    if (++checked > 80) break;
  }
  return false;
}

function countKeys(obj) {
  return isObject(obj) ? Object.keys(obj).length : 0;
}

function normalizeEntries(db, preferredRealm) {
  let realm = null;
  let table = db;

  if (!looksLikePrices(db)) {
    let candidates = Object.entries(db).filter(([key, value]) => key !== '__dbversion' && isObject(value));
    if (preferredRealm) {
      const hit = candidates.find(([key]) => key === preferredRealm);
      if (hit) candidates = [hit];
    }
    candidates.sort((a, b) => countKeys(b[1]) - countKeys(a[1]));
    if (candidates.length === 0) return { realm: null, entries: {} };
    realm = candidates[0][0];
    table = candidates[0][1];
    // Realm tables may be split by faction in some Auctionator builds.
    if (!looksLikePrices(table)) {
      const factions = Object.entries(table).filter(([, value]) => isObject(value) && looksLikePrices(value));
      factions.sort((a, b) => countKeys(b[1]) - countKeys(a[1]));
      if (factions.length > 0) {
        realm = `${realm} / ${factions[0][0]}`;
        table = factions[0][1];
      }
    }
  }

  const entries = {};
  if (!isObject(table)) return { realm, entries };

  for (const [key, raw] of Object.entries(table)) {
    const value = typeof raw === 'number' ? { m: raw } : raw;
    if (!isObject(value)) continue;
    if (value.m === undefined && !value.l && !value.h) continue;

    let id;
    let ilvl = 0;
    if (/^\d+$/.test(key)) {
      id = Number(key);
    } else {
      const match = /^g:(\d+):(\d+)$/.exec(key);
      if (!match) continue;
      id = Number(match[1]);
      ilvl = Number(match[2]);
    }
    if (!Number.isFinite(id)) continue;

    const current = entries[id];
    const isBase = /^\d+$/.test(key);
    if (!current || (isBase && !current.isBase) || (!current.isBase && ilvl > current.ilvl)) {
      entries[id] = {
        id,
        key,
        isBase,
        ilvl,
        m: Number(value.m) || 0,
        l: isObject(value.l) ? value.l : {},
        h: isObject(value.h) ? value.h : {},
        a: isObject(value.a) ? value.a : {},
      };
    }
  }
  return { realm, entries };
}

function historyRows(entry, days, todayDay) {
  const cutoff = todayDay - days;
  const lows = new Map();
  const highs = new Map();
  const qtys = new Map();

  const add = (day, low, high, qty) => {
    if (!Number.isFinite(day) || day <= cutoff) return;
    lows.set(day, low);
    highs.set(day, high);
    qtys.set(day, qty);
  };

  for (const [rawDay, rawLow] of Object.entries(entry.l)) {
    const day = Number(rawDay);
    const low = Number(rawLow);
    if (!Number.isFinite(day) || !Number.isFinite(low) || low <= 0) continue;
    const high = Number(entry.h[rawDay]) || low;
    add(day, low, high, Number(entry.a[rawDay]) || 0);
  }
  for (const [rawDay, rawHigh] of Object.entries(entry.h)) {
    if (entry.l[rawDay] !== undefined) continue;
    const day = Number(rawDay);
    const high = Number(rawHigh);
    if (!Number.isFinite(day) || !Number.isFinite(high) || high <= 0) continue;
    add(day, high, high, Number(entry.a[rawDay]) || 0);
  }

  return [...lows.entries()]
    .sort((a, b) => a[0] - b[0])
    .map(([day, low]) => ({ day, low, high: highs.get(day) ?? low, qty: qtys.get(day) ?? 0 }));
}

function computeStats(entry, settings, todayDay) {
  const rows = historyRows(entry, settings.window, todayDay);
  if (rows.length === 0) {
    if (!entry.m || entry.m <= 0) return null;
    return {
      id: entry.id, ilvl: entry.ilvl, min: entry.m, med: entry.m, avg: entry.m,
      low: entry.m, high: entry.m, qty: 0, days: 0, lastDay: null, age: null,
      trend: 0, discount: 0, spread: 0,
    };
  }

  const sortedLows = rows.map((r) => r.low).sort((a, b) => a - b);
  const med = median(sortedLows) ?? entry.m;
  let min = entry.m;
  if (!min || min <= 0) min = sortedLows[0];
  if (!min || min <= 0) return null;
  const high = rows.reduce((max, r) => (r.high > max ? r.high : max), rows[0].high);
  const lastDay = rows[rows.length - 1].day;

  let trend = 0;
  if (rows.length >= 4) {
    const third = Math.max(1, Math.floor(rows.length / 3));
    const oldPart = rows.slice(0, third).map((r) => r.low).sort((a, b) => a - b);
    const newPart = rows.slice(rows.length - third).map((r) => r.low).sort((a, b) => a - b);
    const oldMed = median(oldPart);
    const newMed = median(newPart);
    if (oldMed > 0 && newMed) trend = (newMed / oldMed - 1) * 100;
  }

  return {
    id: entry.id,
    ilvl: entry.ilvl,
    min,
    med: med || min,
    avg: avg(sortedLows),
    low: sortedLows[0],
    high,
    qty: avg(rows.map((r) => r.qty)),
    days: rows.length,
    lastDay,
    age: todayDay - lastDay,
    trend,
    discount: (1 - min / (med || min)) * 100,
    spread: (med || min) - min,
  };
}

function decorateItem(row) {
  const data = item(row.id);
  if (data) {
    row.name = data.name;
    row.q = data.q;
    row.icon = data.icon;
    row.ilvl = data.ilvl;
    row.cls = data.cls;
  }
  return row;
}

function resaleRows(stats, settings) {
  const rows = [];
  for (const v of Object.values(stats)) {
    if (!v.min || v.min < settings.minPrice || v.days < settings.minDays) continue;
    if (v.discount < settings.discount) continue;
    const revenue = Math.floor(v.med * AH_CUT);
    const profit = revenue - v.min;
    if (profit < settings.minProfit) continue;
    const roi = (profit / v.min) * 100;
    if (roi < settings.minROI) continue;
    if (!settings.includeGear) {
      const data = item(v.id);
      if (data && (data.cls === 2 || data.cls === 4)) continue;
    }
    rows.push(decorateItem({
      id: v.id, min: v.min, med: v.med, profit, roi, discount: v.discount,
      qty: v.qty, days: v.days, trend: v.trend, score: profit * (1 + Math.min(roi, 300) / 100),
    }));
  }
  rows.sort((a, b) => b.profit - a.profit);
  return rows;
}

function craftRow(recipe, stats) {
  if (!recipe.products?.length || !recipe.reagents?.length) return null;
  let knownCost = 0;
  let knownQty = 0;
  let missingQty = 0;
  for (const [id, qty] of recipe.reagents) {
    const s = stats[id];
    const unit = s ? s.min || s.med : 0;
    if (unit > 0) {
      knownCost += unit * qty;
      knownQty += qty;
    } else {
      missingQty += qty;
    }
  }
  // Keep in step with Analysis.lua: one unpriced reagent is estimated from the
  // average unit price of the priced ones, and the row is flagged partial.
  let cost = knownCost;
  let partial = false;
  if (missingQty > 0) {
    const avgUnit = knownQty > 0 ? knownCost / knownQty : 0;
    if (!(avgUnit > 0)) return null;
    cost += avgUnit * missingQty;
    partial = true;
  }
  cost = Math.floor(cost);
  let revenue = 0;
  let vendorRevenue = 0;
  for (const [id, qty] of recipe.products) {
    const s = stats[id];
    if (!s || (!s.med && !s.min)) return null;
    revenue += (s.med || s.min) * qty;
    const data = item(id);
    if (data?.sell > 0) vendorRevenue += data.sell * qty;
  }
  if (!(revenue > 0) || !(cost > 0)) return null;
  const net = Math.floor(revenue * AH_CUT);
  const profit = net - cost;
  const product = item(recipe.products[0][0]);
  const prof = profession(recipe.skill);
  return {
    id: recipe.id,
    partial,
    recipeName: recipe.name,
    productID: recipe.products[0][0],
    productQty: recipe.products[0][1],
    productName: product?.name ?? `物品 ${recipe.products[0][0]}`,
    productIcon: product?.icon ?? 0,
    productQ: product?.q ?? 1,
    productIlvl: product?.ilvl ?? 0,
    skill: recipe.skill,
    skillName: prof.name,
    cost,
    revenue,
    net,
    profit,
    vendorProfit: vendorRevenue - cost,
    roi: cost > 0 ? (profit / cost) * 100 : 0,
  };
}

function craftRows(stats) {
  const rows = [];
  const seen = new Map();
  for (const recipe of RECIPES) {
    const row = craftRow(recipe, stats);
    if (!row) continue;
    const key = `${row.skill}:${row.productID}`;
    const prev = seen.get(key);
    if (prev) {
      // Prefer a fully-priced recipe; an estimate only beats another estimate.
      const better = (prev.partial && !row.partial) ||
        (Boolean(prev.partial) === Boolean(row.partial) && row.cost < prev.cost);
      if (better) {
        const index = rows.indexOf(prev);
        if (index >= 0) rows[index] = row;
        seen.set(key, row);
      }
    } else {
      seen.set(key, row);
      rows.push(row);
    }
  }
  rows.sort((a, b) => (b.profit - a.profit) || (b.roi - a.roi));
  return rows;
}

function deRange(cls, quality, ilvl) {
  const ranges = DE[String(cls)]?.[String(quality)];
  if (!ranges) return null;
  for (const range of ranges) {
    if (ilvl >= range[0] && ilvl <= range[1]) return range;
  }
  return null;
}

function disenchantRows(stats, settings) {
  const rows = [];
  for (const v of Object.values(stats)) {
    const data = item(v.id);
    if (!data || !v.min || v.min < settings.minPrice) continue;
    if (!((data.cls === 2 || data.cls === 4) && data.q >= 2 && data.q <= 4 && data.ilvl >= 1 && data.ilvl <= 92)) continue;
    const range = deRange(data.cls, data.q, data.ilvl);
    if (!range) continue;
    let ev = 0;
    let missing = false;
    for (const loot of range[2]) {
      const [chance, minQty, maxQty, matID] = loot;
      const mat = stats[matID];
      const price = mat && (mat.med || mat.min);
      if (!price || price <= 0) { missing = true; break; }
      ev += (chance / 100) * ((minQty + maxQty) / 2) * price;
    }
    if (missing || ev <= 0) continue;
    const profit = Math.floor(ev) - v.min;
    const roi = (profit / v.min) * 100;
    if (profit < settings.minProfit || roi < settings.minROI) continue;
    rows.push(decorateItem({
      id: v.id, min: v.min, ev: Math.floor(ev), profit, roi, qty: v.qty,
      ilvl: data.ilvl, quality: data.q,
    }));
  }
  rows.sort((a, b) => b.profit - a.profit);
  return rows;
}

function vendorRows(stats, settings) {
  const rows = [];
  for (const v of Object.values(stats)) {
    const data = item(v.id);
    if (!data || !v.min || v.min < settings.minPrice) continue;
    const vendor = data.sell || 0;
    if (!(vendor > 0) || vendor <= v.min) continue;
    const profit = vendor - v.min;
    const roi = (profit / v.min) * 100;
    if (profit < settings.minProfit || roi < settings.minROI) continue;
    rows.push(decorateItem({ id: v.id, min: v.min, vendor, profit, roi, qty: v.qty }));
  }
  rows.sort((a, b) => b.profit - a.profit);
  return rows;
}

function professionRows(craft) {
  const buckets = new Map();
  for (const row of craft) {
    let bucket = buckets.get(row.skill);
    if (!bucket) {
      const prof = profession(row.skill);
      bucket = { skill: row.skill, name: prof.name, icon: prof.icon, recipes: 0, profitable: 0, totalProfit: 0, best: null };
      buckets.set(row.skill, bucket);
    }
    bucket.recipes++;
    if (row.profit > 0) {
      bucket.profitable++;
      bucket.totalProfit += row.profit;
      if (!bucket.best || row.profit > bucket.best.profit) {
        bucket.best = { productID: row.productID, productName: row.productName, productIcon: row.productIcon, profit: row.profit, recipeName: row.recipeName };
      }
    }
  }
  const rows = [...buckets.values()];
  rows.sort((a, b) => (b.totalProfit - a.totalProfit) || (b.profitable - a.profitable));
  return rows;
}

function overviewOf(stats, resale, craft, de, vendor) {
  let withHistory = 0;
  let count = 0;
  let totalDiscount = 0;
  let discountCount = 0;
  const todayDay = today();
  let fresh = 0;
  for (const v of Object.values(stats)) {
    count++;
    if (v.days > 0) withHistory++;
    if (v.lastDay && v.lastDay >= todayDay - 1) fresh++;
    // Only items below their median are a discount; the rest carry negative
    // values and used to drag the average below zero.
    if (v.discount > 0) {
      totalDiscount += v.discount;
      discountCount++;
    }
  }
  const profitableCraft = craft.filter((row) => row.profit > 0).length;
  return {
    count,
    withHistory,
    fresh,
    avgDiscount: discountCount > 0 ? totalDiscount / discountCount : 0,
    resaleCount: resale.length,
    craftCount: craft.length,
    profitableCraft,
    deCount: de.length,
    vendorCount: vendor.length,
    topResale: resale.slice(0, 5),
    topCraft: craft.filter((row) => row.profit > 0).slice(0, 5),
    topDe: de.slice(0, 5),
    topVendor: vendor.slice(0, 5),
  };
}

export function normalizeSettings(input = {}) {
  const clamp = (v, lo, hi, fallback) => {
    const n = Number(v);
    if (!Number.isFinite(n)) return fallback;
    return Math.min(hi, Math.max(lo, n));
  };
  return {
    window: Math.round(clamp(input.window, 7, 90, DEFAULT_SETTINGS.window)),
    minDays: Math.round(clamp(input.minDays, 1, 30, DEFAULT_SETTINGS.minDays)),
    discount: clamp(input.discount, 0, 90, DEFAULT_SETTINGS.discount),
    minProfit: Math.max(0, Math.round(Number.isFinite(Number(input.minProfit)) ? Number(input.minProfit) : DEFAULT_SETTINGS.minProfit)),
    minROI: clamp(input.minROI, 0, 1000, DEFAULT_SETTINGS.minROI),
    minPrice: Math.max(0, Math.round(Number.isFinite(Number(input.minPrice)) ? Number(input.minPrice) : 0)),
    includeGear: input.includeGear !== false,
  };
}

export function analyze(parsed, options = {}) {
  const settings = normalizeSettings(options);
  const norm = normalizeEntries(parsed.db, options.realm);
  const todayDay = today();
  const stats = {};
  for (const entry of Object.values(norm.entries)) {
    const s = computeStats(entry, settings, todayDay);
    if (s) stats[entry.id] = s;
  }

  const resale = resaleRows(stats, settings);
  const craft = craftRows(stats);
  const de = disenchantRows(stats, settings);
  const vendor = vendorRows(stats, settings);
  const professions = professionRows(craft);

  let lastScan = null;
  if (parsed.savedvars && typeof parsed.savedvars.TimeOfLastReplicateScan === 'number') {
    lastScan = parsed.savedvars.TimeOfLastReplicateScan;
  }

  return {
    meta: {
      dataVersion: DATA.version,
      realm: norm.realm,
      entries: Object.keys(norm.entries).length,
      priced: Object.keys(stats).length,
      withHistory: Object.values(stats).filter((s) => s.days > 0).length,
      lastScan,
      generatedAt: Date.now(),
    },
    settings,
    stats,
    overview: overviewOf(stats, resale, craft, de, vendor),
    resale,
    craft,
    de,
    vendor,
    professions,
  };
}

export function historyOf(parsed, id, days = 30) {
  const norm = normalizeEntries(parsed.db);
  const entry = norm.entries[id];
  if (!entry) return [];
  return historyRows(entry, Math.max(1, Math.min(90, days)), today());
}

export function detailOf(parsed, id, options = {}) {
  const settings = normalizeSettings(options);
  const norm = normalizeEntries(parsed.db, options.realm);
  const entry = norm.entries[id];
  if (!entry) return null;
  const full = analyze(parsed, options);
  const s = full.stats[id];
  if (!s) return null;
  const data = item(id);
  const stats = full.stats;

  const history = historyRows(entry, 30, today());
  const detail = {
    id,
    name: data?.name ?? `物品 ${id}`,
    q: data?.q ?? 1,
    icon: data?.icon ?? 0,
    ilvl: data?.ilvl ?? 0,
    cls: data?.cls ?? 0,
    vendor: data?.sell ?? 0,
    stats: s,
    history,
    recipes: [],
  };

  if (s.days >= settings.minDays && s.discount >= settings.discount) {
    const profit = Math.floor(s.med * AH_CUT) - s.min;
    if (profit > 0) detail.resale = { profit, roi: (profit / s.min) * 100, discount: s.discount };
  }
  if (detail.vendor > s.min) {
    detail.vendorFlip = { vendor: detail.vendor, profit: detail.vendor - s.min, roi: ((detail.vendor - s.min) / s.min) * 100 };
  }
  if (data && ((data.cls === 2 || data.cls === 4) && data.q >= 2 && data.q <= 4 && data.ilvl >= 1 && data.ilvl <= 92)) {
    const range = deRange(data.cls, data.q, data.ilvl);
    if (range) {
      let ev = 0;
      let missing = false;
      for (const loot of range[2]) {
        const [chance, minQty, maxQty, matID] = loot;
        const mat = stats[matID];
        const price = mat && (mat.med || mat.min);
        if (!price) { missing = true; break; }
        ev += (chance / 100) * ((minQty + maxQty) / 2) * price;
      }
      if (!missing && ev > 0) detail.de = { ev: Math.floor(ev), profit: Math.floor(ev) - s.min, roi: ((Math.floor(ev) - s.min) / s.min) * 100 };
    }
  }
  for (const recipe of RECIPES) {
    if (recipe.products?.[0]?.[0] !== id) continue;
    const row = craftRow(recipe, stats);
    if (row) detail.recipes.push(row);
  }
  detail.recipes.sort((a, b) => b.profit - a.profit);
  if (detail.recipes[0]) {
    detail.craftCost = detail.recipes[0].cost;
    detail.craftProfit = detail.recipes[0].profit;
  }
  return detail;
}

export function findItems(parsed, q, limit = 20) {
  const norm = normalizeEntries(parsed.db);
  const needle = String(q || '').trim().toLowerCase();
  if (!needle) return [];
  const todayDay = today();
  const out = [];
  for (const entry of Object.values(norm.entries)) {
    const data = item(entry.id);
    if (!data) continue;
    if (!String(entry.id).includes(needle) && !data.name.toLowerCase().includes(needle)) continue;
    const s = computeStats(entry, normalizeSettings({}), todayDay);
    if (!s) continue;
    out.push({ id: entry.id, name: data.name, q: data.q, icon: data.icon, ilvl: data.ilvl, min: s.min, med: s.med, days: s.days });
    if (out.length >= limit) break;
  }
  return out;
}

export function detectRealms(parsed) {
  const db = parsed.db;
  if (!isObject(db)) return [];
  if (looksLikePrices(db)) return [{ realm: '(flat)', entries: Object.keys(db).length }];
  return Object.entries(db)
    .filter(([key, value]) => key !== '__dbversion' && isObject(value))
    .map(([key, value]) => ({ realm: key, entries: countKeys(value) }))
    .sort((a, b) => b.entries - a.entries);
}
