// Parity check: the Lua engine (WowMoney/Analysis.lua) and the JS
// re-implementation (dsh-plugin/lib/analyze.js) must produce identical
// per-item statistics for the same Auctionator fixture.
//
// Run: node tests/parity_test.mjs
// Set LUA=/path/to/lua if the interpreter is not on PATH.
import { execFileSync } from 'node:child_process';
import { readFile } from 'node:fs/promises';
import { parseAuctionator } from '../dsh-plugin/lib/lua.js';
import { analyze } from '../dsh-plugin/lib/analyze.js';

const root = new URL('../', import.meta.url).pathname;
const fixture = new URL('../tools/fixtures/Auctionator.lua', import.meta.url).pathname;

function findLua() {
  const candidates = [
    process.env.LUA,
    'lua',
    `${process.env.HOME}/.workbuddy/binaries/lua/5.1.5/bin/lua`,
  ].filter(Boolean);
  for (const bin of candidates) {
    try {
      execFileSync(bin, ['-v'], { stdio: 'pipe' });
      return bin;
    } catch {}
  }
  return null;
}

const LUA = findLua();
if (!LUA) {
  console.log('SKIP parity: no lua 5.1 interpreter (set LUA=/path/to/lua)');
  process.exit(0);
}

const dump = execFileSync(LUA, ['tools/dump_stats.lua', fixture], {
  cwd: root,
  encoding: 'utf8',
});

const luaStats = new Map();
for (const line of dump.trim().split('\n')) {
  const [id, min, med, low, high, days, discount, qty, trend] = line.split('|');
  luaStats.set(Number(id), {
    min: +min, med: +med, low: +low, high: +high,
    days: +days, discount: +discount, qty: +qty, trend: +trend,
  });
}

const parsed = parseAuctionator(await readFile(fixture, 'utf8'));
const full = analyze(parsed, { window: 14, minDays: 3, minProfit: 0, minROI: 0, discount: 0 });
const jsStats = full.stats;

const FIELDS = ['min', 'med', 'low', 'high', 'days', 'discount', 'qty', 'trend'];
const EPS = 0.011;
const diffs = [];

for (const [id, expect] of luaStats) {
  const got = jsStats[id];
  if (!got) {
    diffs.push(`${id}: missing on the JS side`);
    continue;
  }
  for (const field of FIELDS) {
    const a = expect[field];
    const b = got[field] ?? 0;
    if (Math.abs(a - b) > EPS) diffs.push(`${id}.${field}: lua=${a} js=${b}`);
  }
}

for (const id of Object.keys(jsStats)) {
  if (!luaStats.has(Number(id))) diffs.push(`${id}: missing on the Lua side`);
}

if (diffs.length) {
  console.error(`FAIL parity: ${diffs.length} difference(s) across ${luaStats.size} items`);
  for (const d of diffs.slice(0, 25)) console.error('  ' + d);
  process.exit(1);
}

console.log(`PASS parity: ${luaStats.size} items identical between Analysis.lua and analyze.js`);
