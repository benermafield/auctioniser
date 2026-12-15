/**
 * Parser for the subset of Lua that WoW writes to SavedVariables files.
 *
 * It parses data only: a sequence of `Name = value` assignments, where values are
 * table constructors, strings, numbers, booleans or nil. It never executes anything.
 *
 * Table conversion:
 *  - a non-empty table whose keys are exactly 1..n becomes a JS array
 *  - any other table becomes a plain object (numeric keys become strings)
 *  - an empty table becomes an empty object. Use `asArray()` / `asRecord()` from
 *    `core/schema/read` when consuming, since `{}` is ambiguous in Lua.
 */

export type LuaValue = string | number | boolean | null | LuaValue[] | { [key: string]: LuaValue };

export class LuaParseError extends Error {
  constructor(
    message: string,
    readonly line: number,
    readonly column: number,
  ) {
    super(`${message} (line ${line}, column ${column})`);
    this.name = 'LuaParseError';
  }
}

/** Parse a whole SavedVariables file into its top-level assignments. */
export function parseSavedVariables(source: string): Record<string, LuaValue> {
  const p = new Parser(source);
  const result: Record<string, LuaValue> = {};
  p.skipTrivia();
  while (!p.atEnd()) {
    const name = p.readIdentifier();
    p.skipTrivia();
    p.expect('=');
    const value = p.readValue();
    result[name] = value;
    p.skipTrivia();
    if (p.peek() === ';') {
      p.pos++;
      p.skipTrivia();
    }
  }
  return result;
}

/** Parse a single Lua value expression (handy for tests). */
export function parseLuaValue(source: string): LuaValue {
  const p = new Parser(source);
  const v = p.readValue();
  p.skipTrivia();
  if (!p.atEnd()) p.fail('Unexpected trailing content');
  return v;
}

const IDENT_START = /[A-Za-z_]/;
const IDENT_PART = /[A-Za-z0-9_]/;

class Parser {
  pos = 0;
  constructor(private readonly src: string) {
    // Strip a UTF-8 BOM if present.
    if (src.charCodeAt(0) === 0xfeff) this.pos = 1;
  }

  atEnd(): boolean {
    return this.pos >= this.src.length;
  }

  peek(offset = 0): string {
    return this.src[this.pos + offset] ?? '';
  }

  fail(message: string): never {
    let line = 1;
    let lineStart = 0;
    for (let i = 0; i < this.pos && i < this.src.length; i++) {
      if (this.src[i] === '\n') {
        line++;
        lineStart = i + 1;
      }
    }
    throw new LuaParseError(message, line, this.pos - lineStart + 1);
  }

  expect(ch: string): void {
    if (this.peek() !== ch) this.fail(`Expected '${ch}' but found ${this.describeNext()}`);
    this.pos++;
  }

  describeNext(): string {
    return this.atEnd() ? 'end of file' : `'${this.peek()}'`;
  }

  /** Skip whitespace and comments. */
  skipTrivia(): void {
    for (;;) {
      const c = this.peek();
      if (c === ' ' || c === '\t' || c === '\n' || c === '\r') {
        this.pos++;
      } else if (c === '-' && this.peek(1) === '-') {
        this.pos += 2;
        const level = this.longBracketLevel();
        if (level >= 0) {
          this.readLongBracket(level);
        } else {
          while (!this.atEnd() && this.peek() !== '\n') this.pos++;
        }
      } else {
        return;
      }
    }
  }

  readIdentifier(): string {
    if (!IDENT_START.test(this.peek())) this.fail(`Expected a name but found ${this.describeNext()}`);
    const start = this.pos;
    while (IDENT_PART.test(this.peek())) this.pos++;
    return this.src.slice(start, this.pos);
  }

  readValue(): LuaValue {
    this.skipTrivia();
    const c = this.peek();
    if (c === '{') return this.readTable();
    if (c === '"' || c === "'") return this.readQuotedString();
    if (c === '[') {
      const level = this.longBracketLevel();
      if (level >= 0) return this.readLongBracket(level);
    }
    if (c === '-' || c === '.' || (c >= '0' && c <= '9')) return this.readNumber();
    if (IDENT_START.test(c)) {
      const word = this.readIdentifier();
      if (word === 'true') return true;
      if (word === 'false') return false;
      if (word === 'nil') return null;
      if (word === 'inf' || word === 'nan') return word === 'inf' ? Infinity : NaN;
      this.pos -= word.length;
      this.fail(`Unexpected name '${word}'`);
    }
    this.fail(`Unexpected ${this.describeNext()}`);
  }

  readNumber(): number {
    const start = this.pos;
    let sign = 1;
    if (this.peek() === '-') {
      sign = -1;
      this.pos++;
      // WoW can write -inf / -nan
      if (this.src.startsWith('inf', this.pos)) {
        this.pos += 3;
        return -Infinity;
      }
      if (this.src.startsWith('nan', this.pos)) {
        this.pos += 3;
        return NaN;
      }
    }
    if (this.peek() === '0' && (this.peek(1) === 'x' || this.peek(1) === 'X')) {
      this.pos += 2;
      const hexStart = this.pos;
      while (/[0-9a-fA-F]/.test(this.peek())) this.pos++;
      if (hexStart === this.pos) this.fail('Invalid hex number');
      return sign * parseInt(this.src.slice(hexStart, this.pos), 16);
    }
    const m = /^(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?/.exec(this.src.slice(this.pos));
    if (!m) {
      this.pos = start;
      this.fail('Invalid number');
    }
    this.pos += m[0].length;
    return sign * Number(m[0]);
  }

  readQuotedString(): string {
    const quote = this.peek();
    this.pos++;
    let out = '';
    for (;;) {
      if (this.atEnd()) this.fail('Unterminated string');
      const c = this.peek();
      if (c === quote) {
        this.pos++;
        return out;
      }
      if (c === '\n') this.fail('Unterminated string');
      if (c !== '\\') {
        out += c;
        this.pos++;
        continue;
      }
      // escape sequence
      this.pos++;
      const e = this.peek();
      this.pos++;
      switch (e) {
        case 'n':
          out += '\n';
          break;
        case 't':
          out += '\t';
          break;
        case 'r':
          out += '\r';
          break;
        case 'a':
          out += '\x07';
          break;
        case 'b':
          out += '\b';
          break;
        case 'f':
          out += '\f';
          break;
        case 'v':
          out += '\v';
          break;
        case '\\':
        case '"':
        case "'":
          out += e;
          break;
        case '\n':
          out += '\n';
          break;
        case '\r':
          out += '\n';
          if (this.peek() === '\n') this.pos++;
          break;
        default:
          if (e >= '0' && e <= '9') {
            // \ddd: up to three decimal digits, a byte value
            let digits = e;
            while (digits.length < 3 && this.peek() >= '0' && this.peek() <= '9') {
              digits += this.peek();
              this.pos++;
            }
            const code = Number(digits);
            if (code > 255) this.fail('Invalid escape sequence');
            out += String.fromCharCode(code);
          } else {
            this.pos -= 2;
            this.fail(`Invalid escape sequence '\\${e}'`);
          }
      }
    }
  }

  /** If at `[` followed by `=`* and `[`, return the level (number of `=`), else -1. */
  longBracketLevel(): number {
    if (this.peek() !== '[') return -1;
    let i = 1;
    while (this.peek(i) === '=') i++;
    return this.peek(i) === '[' ? i - 1 : -1;
  }

  readLongBracket(level: number): string {
    this.pos += level + 2;
    // a newline directly after the opening bracket is skipped
    if (this.peek() === '\r') this.pos++;
    if (this.peek() === '\n') this.pos++;
    const close = ']' + '='.repeat(level) + ']';
    const end = this.src.indexOf(close, this.pos);
    if (end < 0) this.fail('Unterminated long string or comment');
    const s = this.src.slice(this.pos, end);
    this.pos = end + close.length;
    return s;
  }

  readTable(): LuaValue {
    this.expect('{');
    const entries: [string | number, LuaValue][] = [];
    let nextIndex = 1;
    for (;;) {
      this.skipTrivia();
      if (this.peek() === '}') {
        this.pos++;
        break;
      }
      let key: string | number;
      let value: LuaValue;
      if (this.peek() === '[' && this.longBracketLevel() < 0) {
        // [expr] = value
        this.pos++;
        const k = this.readValue();
        if (typeof k !== 'string' && typeof k !== 'number') this.fail('Unsupported table key type');
        if (typeof k === 'number' && Number.isNaN(k)) this.fail('Table key is NaN');
        key = k;
        this.skipTrivia();
        this.expect(']');
        this.skipTrivia();
        this.expect('=');
        value = this.readValue();
      } else if (IDENT_START.test(this.peek()) && this.isNameAssignment()) {
        key = this.readIdentifier();
        this.skipTrivia();
        this.expect('=');
        value = this.readValue();
      } else {
        key = nextIndex++;
        value = this.readValue();
      }
      // In Lua, assigning nil leaves no entry.
      if (value !== null) entries.push([key, value]);
      this.skipTrivia();
      const sep = this.peek();
      if (sep === ',' || sep === ';') {
        this.pos++;
      } else if (sep !== '}') {
        this.fail(`Expected ',' or '}' but found ${this.describeNext()}`);
      }
    }
    return toJs(entries);
  }

  /** Lookahead: is this `name =` (and not `name == …` or a bare `true`)? */
  isNameAssignment(): boolean {
    const save = this.pos;
    this.readIdentifier();
    this.skipTrivia();
    const ok = this.peek() === '=' && this.peek(1) !== '=';
    this.pos = save;
    return ok;
  }
}

function toJs(entries: [string | number, LuaValue][]): LuaValue {
  if (entries.length === 0) return {};
  const isSequence =
    entries.every(([k]) => typeof k === 'number') &&
    (() => {
      const keys = new Set(entries.map(([k]) => k as number));
      if (keys.size !== entries.length) return false;
      for (let i = 1; i <= entries.length; i++) if (!keys.has(i)) return false;
      return true;
    })();
  if (isSequence) {
    const arr: LuaValue[] = new Array(entries.length);
    for (const [k, v] of entries) arr[(k as number) - 1] = v;
    return arr;
  }
  const obj: { [key: string]: LuaValue } = {};
  for (const [k, v] of entries) obj[String(k)] = v;
  return obj;
}
