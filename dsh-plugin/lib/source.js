// Find, read, cache, and parse an Auctionator SavedVariables file.
import { open, readFile, readdir, stat } from 'node:fs/promises';
import { existsSync } from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import crypto from 'node:crypto';
import { parseAuctionator } from './lua.js';
import { detectRealms } from './analyze.js';

const HOME = os.homedir();
const MAX_DEPTH = 16;
const MAX_DIRS = 20000;
const SKIP_DIRS = new Set([
  'node_modules', '.git', '.svn', 'Library', 'Photos', 'Music', 'Movies',
  'Pictures', 'Trash', '.Trash', 'AppData', 'Windows', 'System32',
]);

const uploads = new Map();
const parseCache = new Map();
let detectCache = null;
let detectAt = 0;

function expand(input) {
  let value = String(input || '').trim();
  if (!value) return '';
  if (value.startsWith('~')) value = path.join(HOME, value.slice(1));
  value = value.replace(/\$(\w+)|\$\{([^}]+)\}/g, (_, a, b) => process.env[a || b] || '');
  value = value.replace(/%([^%]+)%/g, (_, a) => process.env[a] || '');
  return path.resolve(value);
}

function candidateRoots() {
  const roots = [];
  const add = (p) => { if (p && existsSync(p)) roots.push(p); };
  add(process.env.WOWMONEY_AUCTIONATOR_PATH);
  add(path.join(HOME, 'Library', 'Application Support', 'CrossOver', 'Bottles'));
  add(path.join(HOME, 'Library', 'Application Support', 'Wine'));
  add(path.join(HOME, '.wine', 'drive_c'));
  add(path.join(HOME, 'Games'));
  add(path.join(HOME, 'Documents'));
  add(path.join(HOME, 'Desktop'));
  add(path.join(HOME, 'Downloads'));
  add(path.join(HOME, 'Applications'));
  if (process.platform === 'win32') {
    for (const key of ['PROGRAMFILES', 'PROGRAMFILES(X86)', 'PROGRAMDATA']) {
      const base = process.env[key];
      if (!base) continue;
      add(path.join(base, 'World of Warcraft'));
      add(path.join(base, 'World of Warcraft Public Test'));
      add(base);
    }
    for (const drive of ['C:', 'D:', 'E:', 'F:']) {
      add(path.join(drive + path.sep, 'World of Warcraft'));
      add(path.join(drive + path.sep, 'Games'));
    }
  }
  return roots;
}

async function looksLikeSavedVariables(file) {
  try {
    const info = await stat(file);
    if (!info.isFile() || info.size < 500) return false;
    const handle = await open(file, 'r');
    try {
      const buffer = Buffer.alloc(Math.min(65536, info.size));
      await handle.read(buffer, 0, buffer.length, 0);
      const head = buffer.toString('utf8').replace(/^\uFEFF/, '');
      return /AUCTIONATOR_PRICE_DATABASE\s*=/.test(head);
    } finally {
      await handle.close();
    }
  } catch {
    return false;
  }
}

async function walk(dir, depth, out, visited) {
  if (depth > MAX_DEPTH || out.length >= 40 || visited.count > MAX_DIRS) return;
  let entries;
  try {
    entries = await readdir(dir, { withFileTypes: true });
  } catch {
    return;
  }
  visited.count += entries.length;
  for (const entry of entries) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      if (SKIP_DIRS.has(entry.name) || entry.name.startsWith('.')) continue;
      await walk(full, depth + 1, out, visited);
      continue;
    }
    if (!entry.isFile()) continue;
    if (entry.name.toLowerCase() !== 'auctionator.lua') continue;
    if (await looksLikeSavedVariables(full)) {
      out.push(full);
      if (out.length >= 40) return;
    }
  }
}

export async function detect() {
  const now = Date.now();
  if (detectCache && now - detectAt < 30000) return detectCache;
  const found = [];
  const visited = { count: 0 };
  for (const root of candidateRoots()) {
    await walk(root, 0, found, visited);
    if (found.length >= 40) break;
  }
  const unique = [...new Set(found)];
  const detailed = [];
  for (const file of unique) {
    try {
      const info = await stat(file);
      detailed.push({ path: file, mtimeMs: info.mtimeMs, size: info.size, name: path.basename(file) });
    } catch {}
  }
  detailed.sort((a, b) => b.mtimeMs - a.mtimeMs);
  detectCache = detailed;
  detectAt = now;
  return detailed;
}

export async function resolvePath(input) {
  const value = expand(input);
  if (!value) return null;
  let info;
  try {
    info = await stat(value);
  } catch {
    const error = new Error(`Path not found: ${value}`);
    error.code = 'PATH_NOT_FOUND';
    throw error;
  }
  if (info.isDirectory()) {
    const found = [];
    const visited = { count: 0 };
    await walk(value, 0, found, visited);
    if (found.length === 0) {
      const error = new Error(`No Auctionator.lua under: ${value}`);
      error.code = 'PATH_NOT_FOUND';
      throw error;
    }
    const withInfo = [];
    for (const file of found) {
      try {
        const st = await stat(file);
        withInfo.push({ file, mtimeMs: st.mtimeMs });
      } catch {}
    }
    withInfo.sort((a, b) => b.mtimeMs - a.mtimeMs);
    return withInfo[0].file;
  }
  return value;
}

export async function readSource({ path: requestedPath, token } = {}) {
  if (token) {
    const upload = uploads.get(token);
    if (!upload) {
      const error = new Error('Upload token expired; please select the file again.');
      error.code = 'UPLOAD_EXPIRED';
      throw error;
    }
    if (!upload.parsed) upload.parsed = parseText(upload.text);
    return {
      kind: 'upload',
      path: null,
      name: upload.name,
      text: upload.text,
      mtimeMs: upload.at,
      size: upload.text.length,
      parsed: upload.parsed,
    };
  }

  let file = requestedPath ? await resolvePath(requestedPath) : null;
  if (!file) {
    const detected = await detect();
    if (detected.length > 0) file = detected[0].path;
  }
  if (!file) {
    const error = new Error('No Auctionator SavedVariables file found. Set a path or upload the file.');
    error.code = 'NO_SOURCE';
    error.detected = await detect();
    throw error;
  }

  const info = await stat(file);
  if (!info.isFile()) {
    const error = new Error(`Not a file: ${file}`);
    error.code = 'PATH_NOT_FOUND';
    throw error;
  }
  if (!/^auctionator.*\.lua$/i.test(path.basename(file))) {
    const error = new Error('Please select an Auctionator.lua SavedVariables file.');
    error.code = 'NOT_AUCTIONATOR';
    throw error;
  }
  const key = `${file}|${info.mtimeMs}|${info.size}`;
  const cached = parseCache.get(key);
  if (cached && Date.now() - cached.at < 10 * 60 * 1000) {
    return { ...cached.value, parsed: cached.parsed };
  }

  const text = await readFile(file, 'utf8');
  const parsed = parseText(text);
  const value = {
    kind: 'file',
    path: file,
    name: path.basename(file),
    mtimeMs: info.mtimeMs,
    size: info.size,
    parsed,
  };
  parseCache.set(key, { at: Date.now(), parsed, value });
  // Bound the cache.
  if (parseCache.size > 8) {
    const oldest = [...parseCache.entries()].sort((a, b) => a[1].at - b[1].at)[0];
    if (oldest) parseCache.delete(oldest[0]);
  }
  return value;
}

function parseText(text) {
  const parsed = parseAuctionator(text);
  parsed.realms = detectRealms(parsed);
  return parsed;
}

export function saveUpload(name, text) {
  const token = crypto.randomUUID();
  uploads.set(token, { name: name || 'Auctionator.lua', text, at: Date.now(), parsed: null });
  if (uploads.size > 4) {
    const oldest = [...uploads.entries()].sort((a, b) => a[1].at - b[1].at)[0];
    if (oldest) uploads.delete(oldest[0]);
  }
  return { token, name: name || 'Auctionator.lua', size: text.length };
}

export function clearCache(pathFilter) {
  if (!pathFilter) {
    parseCache.clear();
    return;
  }
  const target = expand(pathFilter);
  for (const [key, value] of parseCache) {
    if (value.value.path === target) parseCache.delete(key);
  }
}

export async function status({ path: requestedPath, token } = {}) {
  const detected = requestedPath || token ? [] : await detect();
  let active = null;
  let error = null;
  try {
    const source = await readSource({ path: requestedPath, token });
    active = {
      kind: source.kind,
      path: source.path,
      name: source.name,
      mtimeMs: source.mtimeMs,
      size: source.size,
      realms: source.parsed.realms,
      entries: source.parsed.realms.reduce((max, r) => Math.max(max, r.entries), 0),
    };
  } catch (err) {
    error = { code: err.code || 'ERROR', message: err.message };
  }
  return { ok: !error, active, detected, error };
}
