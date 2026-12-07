// WowMoney web: host half. Serves a read-only JSON API over an Auctionator
// SavedVariables file. No model calls, no writes to the game directory.

import {
  clearCache,
  detect,
  readSource,
  saveUpload,
  status,
} from './lib/source.js';
import {
  analyze,
  detailOf,
  findItems,
  normalizeSettings,
} from './lib/analyze.js';

const PREFIX = '/wowmoney/api';
const MAX_UPLOAD = 100 * 1024 * 1024;

function json(res, code, payload) {
  const body = JSON.stringify(payload);
  res.writeHead(code, {
    'content-type': 'application/json; charset=utf-8',
    'cache-control': 'no-store',
    'access-control-allow-origin': '*',
    'access-control-allow-methods': 'GET, POST, OPTIONS',
    'access-control-allow-headers': 'content-type',
  });
  res.end(body);
}

function fail(res, code, error) {
  json(res, code, {
    ok: false,
    code: error?.code ?? 'ERROR',
    error: error?.message ?? String(error),
    detected: error?.detected,
  });
}

async function readBody(req) {
  let size = 0;
  const chunks = [];
  for await (const chunk of req) {
    size += chunk.length;
    if (size > MAX_UPLOAD) {
      const error = new Error('File is too large (max 100 MB).');
      error.code = 'TOO_LARGE';
      throw error;
    }
    chunks.push(chunk);
  }
  return Buffer.concat(chunks).toString('utf8');
}

function settingsFrom(search) {
  return {
    window: search.get('window') ?? undefined,
    minDays: search.get('minDays') ?? undefined,
    discount: search.get('discount') ?? undefined,
    minProfit: search.get('minProfit') ?? undefined,
    minROI: search.get('minROI') ?? undefined,
    minPrice: search.get('minPrice') ?? undefined,
    includeGear: search.get('includeGear') !== '0',
  };
}

function sourceMeta(source) {
  return {
    kind: source.kind,
    path: source.path,
    name: source.name,
    mtimeMs: source.mtimeMs,
    size: source.size,
    realms: source.parsed.realms ?? [],
  };
}

export const inject = ['webServer'];

export function apply(ctx, config = {}) {
  const defaultPath = typeof config.auctionatorPath === 'string' ? config.auctionatorPath : '';

  const handler = async (req, res) => {
    if (req.method === 'OPTIONS') {
      res.writeHead(204, {
        'access-control-allow-origin': '*',
        'access-control-allow-methods': 'GET, POST, OPTIONS',
        'access-control-allow-headers': 'content-type',
      });
      res.end();
      return;
    }

    const url = new URL(req.url ?? '/', 'http://localhost');
    const route = url.pathname.slice(PREFIX.length) || '/';
    const search = url.searchParams;
    const pathParam = search.get('path') || defaultPath;
    const token = search.get('token') || undefined;

    try {
      if (route === '/status' && req.method === 'GET') {
        const state = await status({ path: pathParam, token });
        json(res, 200, { ok: true, ...state });
        return;
      }

      if (route === '/detect' && req.method === 'GET') {
        json(res, 200, { ok: true, detected: await detect() });
        return;
      }

      if (route === '/data' && req.method === 'GET') {
        const source = await readSource({ path: pathParam, token });
        const settings = normalizeSettings(settingsFrom(search));
        const result = analyze(source.parsed, { ...settings, realm: search.get('realm') || undefined });
        const { stats, ...payload } = result;
        json(res, 200, {
          ok: true,
          meta: { ...result.meta, source: sourceMeta(source), settings },
          overview: payload.overview,
          resale: payload.resale,
          craft: payload.craft,
          de: payload.de,
          vendor: payload.vendor,
          professions: payload.professions,
        });
        return;
      }

      if (route === '/item' && req.method === 'GET') {
        const id = Number(search.get('id'));
        if (!Number.isFinite(id)) {
          json(res, 400, { ok: false, code: 'BAD_ID', error: 'id is required' });
          return;
        }
        const source = await readSource({ path: pathParam, token });
        const detail = detailOf(source.parsed, id, { ...settingsFrom(search), realm: search.get('realm') || undefined });
        if (!detail) {
          json(res, 404, { ok: false, code: 'NOT_FOUND', error: 'No price data for this item.' });
          return;
        }
        json(res, 200, { ok: true, source: sourceMeta(source), item: detail });
        return;
      }

      if (route === '/find' && req.method === 'GET') {
        const source = await readSource({ path: pathParam, token });
        const items = findItems(source.parsed, search.get('q') ?? '', 20);
        json(res, 200, { ok: true, source: sourceMeta(source), items });
        return;
      }

      if (route === '/refresh' && req.method === 'POST') {
        clearCache(pathParam);
        const state = await status({ path: pathParam, token });
        json(res, 200, { ok: true, ...state });
        return;
      }

      if (route === '/upload' && req.method === 'POST') {
        const text = await readBody(req);
        if (!/AUCTIONATOR_PRICE_DATABASE\s*=/.test(text)) {
          json(res, 400, { ok: false, code: 'NOT_AUCTIONATOR', error: 'This does not look like Auctionator.lua (AUCTIONATOR_PRICE_DATABASE not found).' });
          return;
        }
        const saved = saveUpload(search.get('name') || 'Auctionator.lua', text);
        const state = await status({ token: saved.token });
        json(res, 200, { ok: true, token: saved.token, ...state });
        return;
      }

      json(res, 404, { ok: false, code: 'NOT_FOUND', error: `Unknown route: ${route}` });
    } catch (error) {
      const code = error?.code === 'NO_SOURCE' || error?.code === 'PATH_NOT_FOUND' ? 400 : 500;
      fail(res, code, error);
    }
  };

  ctx.effect(() => ctx.webServer.register({ kind: 'prefix', path: PREFIX, handler }), 'wowmoney: read-only API');
}
