// Minimal Lua 5.1 literal parser for WoW SavedVariables files.
// Parses only table/string/number/boolean/nil literals; never evaluates code.

class Reader {
  constructor(text, pos = 0) {
    this.text = text;
    this.i = pos;
    this.n = text.length;
  }

  fail(message) {
    const at = Math.min(this.i, this.n);
    const line = this.text.slice(0, at).split('\n').length;
    throw new Error(`${message} (line ${line}, offset ${at})`);
  }

  skip() {
    const t = this.text;
    while (this.i < this.n) {
      const c = t.charCodeAt(this.i);
      if (c === 32 || c === 9 || c === 10 || c === 13 || c === 11 || c === 12) {
        this.i++;
        continue;
      }
      if (c === 45 && t.charCodeAt(this.i + 1) === 45) {
        this.i += 2;
        // Long comment: --[[ ... ]] or --[=[ ... ]=]
        if (t.charCodeAt(this.i) === 91) {
          const eq = this.tryLongBracketOpen(this.i);
          if (eq !== -1) {
            this.i = eq;
            this.readLongBracket();
            continue;
          }
        }
        while (this.i < this.n && t.charCodeAt(this.i) !== 10) this.i++;
        continue;
      }
      break;
    }
  }

  tryLongBracketOpen(at) {
    // Returns index after the opening [=*[ or -1.
    const t = this.text;
    if (t.charCodeAt(at) !== 91) return -1;
    let j = at + 1;
    while (j < this.n && t.charCodeAt(j) === 61) j++;
    if (t.charCodeAt(j) !== 91) return -1;
    return j + 1;
  }

  readLongBracket() {
    // Called with this.i just after the opening [=*[.
    const t = this.text;
    const start = this.i;
    let j = start;
    while (j < this.n) {
      if (t.charCodeAt(j) === 93) {
        let k = j + 1;
        while (k < this.n && t.charCodeAt(k) === 61) k++;
        if (t.charCodeAt(k) === 93) {
          const value = t.slice(start, j);
          this.i = k + 1;
          return value;
        }
      }
      j++;
    }
    this.fail('unterminated long bracket');
  }

  parseValue() {
    this.skip();
    if (this.i >= this.n) this.fail('unexpected end of input');
    const t = this.text;
    const c = t[this.i];

    if (c === '{') return this.parseTable();
    if (c === '"' || c === "'") return this.parseQuoted(c);
    if (c === '[') {
      const after = this.tryLongBracketOpen(this.i);
      if (after !== -1) {
        this.i = after;
        return this.readLongBracket();
      }
    }
    if (c === '-' || c === '+' || c === '.' || (c >= '0' && c <= '9')) {
      const num = this.parseNumber();
      if (num !== null) return num;
    }
    const id = this.readIdentifier();
    if (id === 'true') return true;
    if (id === 'false') return false;
    if (id === 'nil') return null;
    // Unknown bare identifier (e.g. a global constant): keep it as text.
    if (id) return id;
    this.fail(`unexpected character ${JSON.stringify(c)}`);
  }

  parseTable() {
    this.i++; // {
    const table = {};
    let arrayIndex = 1;
    const t = this.text;
    for (;;) {
      this.skip();
      if (this.i >= this.n) this.fail('unterminated table');
      if (t[this.i] === '}') {
        this.i++;
        return table;
      }

      let explicit = false;
      let key = null;

      if (t[this.i] === '[' && this.tryLongBracketOpen(this.i) === -1) {
        // [expr] = value
        this.i++;
        key = this.normalizeKey(this.parseValue());
        this.skip();
        if (t[this.i] !== ']') this.fail('expected ] after table key');
        this.i++;
        this.skip();
        if (t[this.i] !== '=') this.fail('expected = after table key');
        this.i++;
        explicit = true;
      } else {
        const save = this.i;
        const id = this.readIdentifier();
        if (id) {
          this.skip();
          if (t[this.i] === '=') {
            this.i++;
            key = id;
            explicit = true;
          } else {
            this.i = save;
          }
        }
      }

      const value = this.parseValue();
      if (explicit) {
        table[key] = value;
      } else {
        while (Object.prototype.hasOwnProperty.call(table, String(arrayIndex))) arrayIndex++;
        table[String(arrayIndex)] = value;
        arrayIndex++;
      }

      this.skip();
      if (t[this.i] === ',' || t[this.i] === ';') {
        this.i++;
        continue;
      }
      if (t[this.i] === '}') continue;
      this.fail('expected , or } after table field');
    }
  }

  normalizeKey(value) {
    if (typeof value === 'number') return String(value);
    if (typeof value === 'boolean') return value ? 'true' : 'false';
    if (value === null) return 'nil';
    return String(value);
  }

  parseQuoted(quote) {
    const t = this.text;
    this.i++;
    let out = '';
    while (this.i < this.n) {
      const c = t[this.i++];
      if (c === quote) return out;
      if (c === '\\') {
        if (this.i >= this.n) this.fail('unterminated string escape');
        const e = t[this.i++];
        switch (e) {
          case 'a': out += '\u0007'; break;
          case 'b': out += '\b'; break;
          case 'f': out += '\f'; break;
          case 'n': out += '\n'; break;
          case 'r': out += '\r'; break;
          case 't': out += '\t'; break;
          case 'v': out += '\u000b'; break;
          case '\\': out += '\\'; break;
          case '"': out += '"'; break;
          case "'": out += "'"; break;
          case '\n': out += '\n'; break;
          case 'x': {
            const hex = t.slice(this.i, this.i + 2);
            if (/^[0-9a-fA-F]{2}$/.test(hex)) {
              out += String.fromCharCode(parseInt(hex, 16));
              this.i += 2;
            } else {
              out += 'x';
            }
            break;
          }
          default:
            if (e >= '0' && e <= '9') {
              let digits = e;
              while (digits.length < 3 && t[this.i] >= '0' && t[this.i] <= '9') {
                digits += t[this.i++];
              }
              out += String.fromCharCode(parseInt(digits, 10));
            } else {
              out += e;
            }
        }
        continue;
      }
      out += c;
    }
    this.fail('unterminated string');
  }

  parseNumber() {
    const rest = this.text.slice(this.i, this.i + 64);
    const m = /^[+-]?(?:0[xX][0-9a-fA-F]+|(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?)/.exec(rest);
    if (!m) return null;
    this.i += m[0].length;
    const sign = m[0][0] === '-' ? -1 : 1;
    let body = m[0].replace(/^[+-]/, '');
    if (/^0[xX]/.test(body)) return sign * parseInt(body, 16);
    return sign * Number(body);
  }

  readIdentifier() {
    const t = this.text;
    const start = this.i;
    if (!/[A-Za-z_]/.test(t[start] || '')) return '';
    this.i++;
    while (this.i < this.n && /[A-Za-z0-9_]/.test(t[this.i])) this.i++;
    return t.slice(start, this.i);
  }
}

function findAssignment(text, name) {
  // SavedVariables assignments are top-level; a line-anchored search avoids
  // matching the name inside comments or strings of unrelated files.
  const re = new RegExp(`(?:^|[\\r\\n])[ \\t]*${name}[ \\t]*=`, 'm');
  const m = re.exec(text);
  if (!m) return null;
  const eq = text.indexOf('=', m.index);
  return eq + 1;
}

export function extractAssignment(text, name) {
  const pos = findAssignment(text, name);
  if (pos === null) return undefined;
  const reader = new Reader(text, pos);
  return reader.parseValue();
}

export function parseAuctionator(text) {
  const clean = String(text).replace(/^\uFEFF/, '');
  const db = extractAssignment(clean, 'AUCTIONATOR_PRICE_DATABASE');
  if (db === undefined || db === null) {
    throw new Error('AUCTIONATOR_PRICE_DATABASE not found (is this Auctionator.lua?)');
  }
  let savedvars;
  try {
    savedvars = extractAssignment(clean, 'AUCTIONATOR_SAVEDVARS');
  } catch {
    savedvars = undefined;
  }
  return { db, savedvars };
}
