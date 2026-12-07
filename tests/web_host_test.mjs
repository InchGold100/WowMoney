// Host-side tests for the DSH web plugin. No browser/React emulation.
// Run: node tests/web_host_test.mjs
import assert from 'node:assert/strict';
import http from 'node:http';
import { readFile } from 'node:fs/promises';
import { apply } from '../dsh-plugin/index.js';
import { parseAuctionator } from '../dsh-plugin/lib/lua.js';
import { analyze, detailOf } from '../dsh-plugin/lib/analyze.js';
import { readSource } from '../dsh-plugin/lib/source.js';

const fixture = new URL('../tools/fixtures/Auctionator.lua', import.meta.url).pathname;
const text = await readFile(fixture, 'utf8');

// Parser, including BOM.
const parsed = parseAuctionator('\uFEFF' + text);
assert.ok(parsed.db);
const realms = Object.keys(parsed.db).filter((key) => key !== '__dbversion');
assert.equal(realms.length, 1);
assert.equal(realms[0], '测试服');
assert.equal(typeof parsed.db[realms[0]]['2589'].m, 'number');

// Analysis.
const data = analyze(parsed, { minProfit: 0, minROI: 0, discount: 0, minDays: 1, includeGear: true });
assert.equal(data.meta.realm, '测试服');
assert.ok(data.resale.length >= 1, 'resale rows');
assert.ok(data.craft.length >= 1, 'craft rows');
assert.ok(data.de.length >= 1, 'de rows');
assert.ok(data.vendor.length >= 1, 'vendor rows');
assert.ok(data.professions.length >= 1, 'professions');
assert.ok(data.overview.withHistory > 0);

const resale = data.resale.find((row) => row.id === 2592);
assert.ok(resale && resale.profit > 0);
const craft = data.craft.find((row) => row.productID === 2302);
assert.ok(craft && craft.cost > 0 && craft.productName);
const de = data.de.find((row) => row.id === 283480);
assert.ok(de && de.ev > de.min);
const vendor = data.vendor.find((row) => row.id === 283480);
assert.ok(vendor && vendor.vendor > vendor.min);

const detail = detailOf(parsed, 283480, { minProfit: 0, minROI: 0, discount: 0, minDays: 1 });
assert.ok(detail && detail.history.length > 0);
assert.ok(detail.de && detail.de.profit > 0);
assert.ok(detail.vendorFlip && detail.vendorFlip.profit > 0);

// Source accepts only Auctionator files.
const source = await readSource({ path: fixture });
assert.equal(source.kind, 'file');
await assert.rejects(() => readSource({ path: new URL('../WowMoney/Core.lua', import.meta.url).pathname }), /Auctionator/);

// Route-level test with a mock Cordis context.
let routeHandler;
apply({
  webServer: {
    register(route) { routeHandler = route.handler; return () => {}; },
  },
  effect(fn) { fn(); },
}, {});

const server = http.createServer((req, res) => routeHandler(req, res));
await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
const base = `http://127.0.0.1:${server.address().port}/wowmoney/api`;
const query = `path=${encodeURIComponent(fixture)}`;

try {
  const status = await (await fetch(`${base}/status?${query}`)).json();
  assert.equal(status.ok, true);
  assert.equal(status.active.name, 'Auctionator.lua');

  const payload = await (await fetch(`${base}/data?${query}&minProfit=0&minROI=0&discount=0&minDays=1`)).json();
  assert.equal(payload.ok, true);
  assert.ok(payload.resale.length > 0);
  assert.equal(payload.meta.source.name, 'Auctionator.lua');

  const item = await (await fetch(`${base}/item?${query}&id=2302`)).json();
  assert.equal(item.ok, true);
  assert.equal(item.item.id, 2302);

  const found = await (await fetch(`${base}/find?${query}&q=布`)).json();
  assert.equal(found.ok, true);
  assert.ok(found.items.length > 0);

  const upload = await fetch(`${base}/upload?name=Auctionator.lua`, { method: 'POST', body: text });
  const uploaded = await upload.json();
  assert.equal(uploaded.ok, true);
  assert.ok(uploaded.token);
  const uploadedStatus = await (await fetch(`${base}/status?token=${uploaded.token}`)).json();
  assert.equal(uploadedStatus.active.kind, 'upload');
} finally {
  await new Promise((resolve) => server.close(resolve));
}

console.log('PASS web host tests');
