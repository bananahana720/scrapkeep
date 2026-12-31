import { Buffer } from "node:buffer";

export const L20_STRICT_TYPED_FILES = new Set([
  "src/presentation/synth.gd",
  "src/presentation/harmony.gd",
  "src/presentation/sfx_bank.gd",
  "src/presentation/music_engine.gd",
]);

const TK_EOF = 0;
const TK_NEWLINE = 1;
const TK_INDENT = 2;
const TK_DEDENT = 3;
const TK_IDENT = 4;
const TK_AT = 5;
const TK_LPAREN = 6;
const TK_RPAREN = 7;
const TK_LBRACKET = 8;
const TK_RBRACKET = 9;
const TK_LBRACE = 10;
const TK_RBRACE = 11;
const TK_COLON = 12;
const TK_EQ = 13;
const TK_COMMA = 14;
const TK_SEMI = 15;
const TK_ARROW = 16;
const TK_DOT = 17;
const TK_ELLIPSIS = 18;
const TK_LITERAL = 19;
const TK_OTHER = 20;
const TK_RESERVED = 21;
const TK_VALUE_KW = 22;
const TK_EXTENDS = 23;
const TK_IN = 24;

const TK_FUNC = 25;
const TK_VAR = 26;
const TK_CONST = 27;
const TK_STATIC = 28;
const TK_CLASS = 29;
const TK_IF = 30;
const TK_ELIF = 31;
const TK_ELSE = 32;
const TK_FOR = 33;
const TK_WHILE = 34;
const TK_MATCH = 35;
const TK_WHEN = 36;
const TK_SET = 37;
const TK_GET = 38;

const IDENT_START = new Uint8Array(256);
const IDENT_PART = new Uint8Array(256);
for (let c = 65; c <= 90; c += 1) {
  IDENT_START[c] = 1;
  IDENT_PART[c] = 1;
}
for (let c = 97; c <= 122; c += 1) {
  IDENT_START[c] = 1;
  IDENT_PART[c] = 1;
}
IDENT_START[95] = 1;
IDENT_PART[95] = 1;
for (let c = 48; c <= 57; c += 1) IDENT_PART[c] = 1;
for (let c = 128; c <= 255; c += 1) {
  IDENT_START[c] = 1;
  IDENT_PART[c] = 1;
}

const SINGLE_TOK = new Uint8Array(256);
SINGLE_TOK[64] = TK_AT;
SINGLE_TOK[40] = TK_LPAREN;
SINGLE_TOK[41] = TK_RPAREN;
SINGLE_TOK[91] = TK_LBRACKET;
SINGLE_TOK[93] = TK_RBRACKET;
SINGLE_TOK[123] = TK_LBRACE;
SINGLE_TOK[125] = TK_RBRACE;
SINGLE_TOK[58] = TK_COLON;
SINGLE_TOK[44] = TK_COMMA;
SINGLE_TOK[59] = TK_SEMI;

const DQ_STOP = new Uint8Array(256);
DQ_STOP[34] = 1;
DQ_STOP[92] = 1;
DQ_STOP[10] = 1;

const SQ_STOP = new Uint8Array(256);
SQ_STOP[39] = 1;
SQ_STOP[92] = 1;
SQ_STOP[10] = 1;

const KW_FIRST = new Uint8Array(256);
for (const c of [99, 101, 102, 105, 109, 115, 118, 119]) KW_FIRST[c] = 1;

const RESERVED_FIRST = new Uint8Array(256);
for (const c of [97, 98, 99, 101, 102, 105, 110, 111, 112, 114, 115, 116, 118, 119, 121])
  RESERVED_FIRST[c] = 1;

const EXPR_TBL_NONE = new Uint8Array(256);
EXPR_TBL_NONE[10] = 1;
EXPR_TBL_NONE[34] = 2;
EXPR_TBL_NONE[39] = 3;
EXPR_TBL_NONE[35] = 4;
EXPR_TBL_NONE[92] = 5;
EXPR_TBL_NONE[40] = 6;
EXPR_TBL_NONE[91] = 6;
EXPR_TBL_NONE[123] = 6;
EXPR_TBL_NONE[41] = 7;
EXPR_TBL_NONE[93] = 7;
EXPR_TBL_NONE[125] = 7;
EXPR_TBL_NONE[59] = 8;
EXPR_TBL_NONE[36] = 11;

const EXPR_TBL_COLON = new Uint8Array(EXPR_TBL_NONE);
EXPR_TBL_COLON[58] = 9;

const EXPR_TBL_COMMA = new Uint8Array(EXPR_TBL_NONE);
EXPR_TBL_COMMA[44] = 10;

const EXPR_TBL_COLON_COMMA = new Uint8Array(EXPR_TBL_COLON);
EXPR_TBL_COLON_COMMA[44] = 10;

const SCRATCH_SIZE = 1024 * 1024;
const SCRATCH = Buffer.allocUnsafe(SCRATCH_SIZE);
const SCRATCH_U8 = new Uint8Array(SCRATCH.buffer, SCRATCH.byteOffset, SCRATCH_SIZE);
const FUNC_NEEDLE = Buffer.from("func");

function isNameToken(kind) {
  return kind === TK_IDENT || kind >= TK_MATCH;
}

function isWordToken(kind) {
  return kind === TK_IDENT || kind >= TK_RESERVED;
}

function isValueEndToken(kind) {
  return (
    kind === TK_IDENT ||
    kind === TK_LITERAL ||
    kind === TK_VALUE_KW ||
    kind === TK_RPAREN ||
    kind === TK_RBRACKET ||
    kind === TK_RBRACE ||
    kind >= TK_MATCH
  );
}

function makeFinding(file, line, message, unconditional) {
  return unconditional
    ? { rule: "L20", path: file, line, message, unconditional: true }
    : { rule: "L20", path: file, line, message };
}

function classifyKw(u8, start, end) {
  const n = end - start;
  const c0 = u8[start];
  switch (n) {
    case 2:
      if (c0 === 105) {
        const c1 = u8[start + 1];
        if (c1 === 102) return TK_IF;
        if (c1 === 110) return TK_IN;
        if (c1 === 115) return TK_RESERVED;
      }
      if (c0 === 97 && u8[start + 1] === 115) return TK_RESERVED;
      if (c0 === 111 && u8[start + 1] === 114) return TK_RESERVED;
      return TK_IDENT;
    case 3:
      if (c0 === 118 && u8[start + 1] === 97 && u8[start + 2] === 114) return TK_VAR;
      if (c0 === 102 && u8[start + 1] === 111 && u8[start + 2] === 114) return TK_FOR;
      if (c0 === 115 && u8[start + 1] === 101 && u8[start + 2] === 116) return TK_SET;
      if (c0 === 103 && u8[start + 1] === 101 && u8[start + 2] === 116) return TK_GET;
      if (c0 === 97 && u8[start + 1] === 110 && u8[start + 2] === 100) return TK_RESERVED;
      if (c0 === 110 && u8[start + 1] === 111 && u8[start + 2] === 116) return TK_RESERVED;
      return TK_IDENT;
    case 4:
      if (c0 === 102 && u8[start + 1] === 117 && u8[start + 2] === 110 && u8[start + 3] === 99)
        return TK_FUNC;
      if (c0 === 101) {
        if (u8[start + 1] === 108) {
          if (u8[start + 2] === 105 && u8[start + 3] === 102) return TK_ELIF;
          if (u8[start + 2] === 115 && u8[start + 3] === 101) return TK_ELSE;
        }
        if (u8[start + 1] === 110 && u8[start + 2] === 117 && u8[start + 3] === 109)
          return TK_RESERVED;
      }
      if (c0 === 119 && u8[start + 1] === 104 && u8[start + 2] === 101 && u8[start + 3] === 110)
        return TK_WHEN;
      if (c0 === 116 && u8[start + 1] === 114 && u8[start + 2] === 117 && u8[start + 3] === 101)
        return TK_VALUE_KW;
      if (c0 === 110 && u8[start + 1] === 117 && u8[start + 2] === 108 && u8[start + 3] === 108)
        return TK_VALUE_KW;
      if (c0 === 115 && u8[start + 1] === 101 && u8[start + 2] === 108 && u8[start + 3] === 102)
        return TK_VALUE_KW;
      if (c0 === 112 && u8[start + 1] === 97 && u8[start + 2] === 115 && u8[start + 3] === 115)
        return TK_RESERVED;
      return TK_IDENT;
    case 5:
      if (c0 === 99) {
        if (
          u8[start + 1] === 111 &&
          u8[start + 2] === 110 &&
          u8[start + 3] === 115 &&
          u8[start + 4] === 116
        )
          return TK_CONST;
        if (
          u8[start + 1] === 108 &&
          u8[start + 2] === 97 &&
          u8[start + 3] === 115 &&
          u8[start + 4] === 115
        )
          return TK_CLASS;
      }
      if (
        c0 === 109 &&
        u8[start + 1] === 97 &&
        u8[start + 2] === 116 &&
        u8[start + 3] === 99 &&
        u8[start + 4] === 104
      )
        return TK_MATCH;
      if (
        c0 === 119 &&
        u8[start + 1] === 104 &&
        u8[start + 2] === 105 &&
        u8[start + 3] === 108 &&
        u8[start + 4] === 101
      )
        return TK_WHILE;
      if (
        c0 === 102 &&
        u8[start + 1] === 97 &&
        u8[start + 2] === 108 &&
        u8[start + 3] === 115 &&
        u8[start + 4] === 101
      )
        return TK_VALUE_KW;
      if (
        c0 === 115 &&
        u8[start + 1] === 117 &&
        u8[start + 2] === 112 &&
        u8[start + 3] === 101 &&
        u8[start + 4] === 114
      )
        return TK_VALUE_KW;
      if (
        c0 === 98 &&
        u8[start + 1] === 114 &&
        u8[start + 2] === 101 &&
        u8[start + 3] === 97 &&
        u8[start + 4] === 107
      )
        return TK_RESERVED;
      if (
        c0 === 97 &&
        u8[start + 1] === 119 &&
        u8[start + 2] === 97 &&
        u8[start + 3] === 105 &&
        u8[start + 4] === 116
      )
        return TK_RESERVED;
      if (
        c0 === 121 &&
        u8[start + 1] === 105 &&
        u8[start + 2] === 101 &&
        u8[start + 3] === 108 &&
        u8[start + 4] === 100
      )
        return TK_RESERVED;
      if (
        c0 === 116 &&
        u8[start + 1] === 114 &&
        u8[start + 2] === 97 &&
        u8[start + 3] === 105 &&
        u8[start + 4] === 116
      )
        return TK_RESERVED;
      return TK_IDENT;
    case 6:
      if (c0 === 115) {
        if (
          u8[start + 1] === 116 &&
          u8[start + 2] === 97 &&
          u8[start + 3] === 116 &&
          u8[start + 4] === 105 &&
          u8[start + 5] === 99
        )
          return TK_STATIC;
        if (
          u8[start + 1] === 105 &&
          u8[start + 2] === 103 &&
          u8[start + 3] === 110 &&
          u8[start + 4] === 97 &&
          u8[start + 5] === 108
        )
          return TK_RESERVED;
      }
      if (
        c0 === 114 &&
        u8[start + 1] === 101 &&
        u8[start + 2] === 116 &&
        u8[start + 3] === 117 &&
        u8[start + 4] === 114 &&
        u8[start + 5] === 110
      )
        return TK_RESERVED;
      if (
        c0 === 97 &&
        u8[start + 1] === 115 &&
        u8[start + 2] === 115 &&
        u8[start + 3] === 101 &&
        u8[start + 4] === 114 &&
        u8[start + 5] === 116
      )
        return TK_RESERVED;
      return TK_IDENT;
    case 7:
      if (
        c0 === 101 &&
        u8[start + 1] === 120 &&
        u8[start + 2] === 116 &&
        u8[start + 3] === 101 &&
        u8[start + 4] === 110 &&
        u8[start + 5] === 100 &&
        u8[start + 6] === 115
      )
        return TK_EXTENDS;
      if (
        c0 === 112 &&
        u8[start + 1] === 114 &&
        u8[start + 2] === 101 &&
        u8[start + 3] === 108 &&
        u8[start + 4] === 111 &&
        u8[start + 5] === 97 &&
        u8[start + 6] === 100
      )
        return TK_RESERVED;
      return TK_IDENT;
    case 8:
      if (
        c0 === 99 &&
        u8[start + 1] === 111 &&
        u8[start + 2] === 110 &&
        u8[start + 3] === 116 &&
        u8[start + 4] === 105 &&
        u8[start + 5] === 110 &&
        u8[start + 6] === 117 &&
        u8[start + 7] === 101
      )
        return TK_RESERVED;
      return TK_IDENT;
    case 9:
      if (
        c0 === 110 &&
        u8[start + 1] === 97 &&
        u8[start + 2] === 109 &&
        u8[start + 3] === 101 &&
        u8[start + 4] === 115 &&
        u8[start + 5] === 112 &&
        u8[start + 6] === 97 &&
        u8[start + 7] === 99 &&
        u8[start + 8] === 101
      )
        return TK_RESERVED;
      return TK_IDENT;
    case 10:
      if (
        c0 === 98 &&
        u8[start + 1] === 114 &&
        u8[start + 2] === 101 &&
        u8[start + 3] === 97 &&
        u8[start + 4] === 107 &&
        u8[start + 5] === 112 &&
        u8[start + 6] === 111 &&
        u8[start + 7] === 105 &&
        u8[start + 8] === 110 &&
        u8[start + 9] === 116
      )
        return TK_RESERVED;
      if (
        c0 === 99 &&
        u8[start + 1] === 108 &&
        u8[start + 2] === 97 &&
        u8[start + 3] === 115 &&
        u8[start + 4] === 115 &&
        u8[start + 5] === 95 &&
        u8[start + 6] === 110 &&
        u8[start + 7] === 97 &&
        u8[start + 8] === 109 &&
        u8[start + 9] === 101
      )
        return TK_RESERVED;
      return TK_IDENT;
    default:
      return TK_IDENT;
  }
}

function classifyStmtKw(u8, start, end) {
  const n = end - start;
  const c0 = u8[start];
  switch (n) {
    case 2:
      return c0 === 105 && u8[start + 1] === 102 ? TK_IF : TK_IDENT;
    case 3:
      if (c0 === 118 && u8[start + 1] === 97 && u8[start + 2] === 114) return TK_VAR;
      if (c0 === 102 && u8[start + 1] === 111 && u8[start + 2] === 114) return TK_FOR;
      return TK_IDENT;
    case 4:
      if (c0 === 102 && u8[start + 1] === 117 && u8[start + 2] === 110 && u8[start + 3] === 99)
        return TK_FUNC;
      if (c0 === 101 && u8[start + 1] === 108) {
        if (u8[start + 2] === 105 && u8[start + 3] === 102) return TK_ELIF;
        if (u8[start + 2] === 115 && u8[start + 3] === 101) return TK_ELSE;
      }
      return TK_IDENT;
    case 5:
      if (c0 === 99) {
        if (
          u8[start + 1] === 111 &&
          u8[start + 2] === 110 &&
          u8[start + 3] === 115 &&
          u8[start + 4] === 116
        )
          return TK_CONST;
        if (
          u8[start + 1] === 108 &&
          u8[start + 2] === 97 &&
          u8[start + 3] === 115 &&
          u8[start + 4] === 115
        )
          return TK_CLASS;
      }
      if (
        c0 === 109 &&
        u8[start + 1] === 97 &&
        u8[start + 2] === 116 &&
        u8[start + 3] === 99 &&
        u8[start + 4] === 104
      )
        return TK_MATCH;
      if (
        c0 === 119 &&
        u8[start + 1] === 104 &&
        u8[start + 2] === 105 &&
        u8[start + 3] === 108 &&
        u8[start + 4] === 101
      )
        return TK_WHILE;
      return TK_IDENT;
    case 6:
      if (
        c0 === 115 &&
        u8[start + 1] === 116 &&
        u8[start + 2] === 97 &&
        u8[start + 3] === 116 &&
        u8[start + 4] === 105 &&
        u8[start + 5] === 99
      )
        return TK_STATIC;
      return TK_IDENT;
    default:
      return TK_IDENT;
  }
}

function isNameSlice(u8, start, end) {
  const n = end - start;
  if (n < 2 || n > 10 || RESERVED_FIRST[u8[start]] === 0) return true;
  return isNameToken(classifyKw(u8, start, end));
}

function isGetOrSet(u8, start, end) {
  if (end - start !== 3) return false;
  const c0 = u8[start];
  return (c0 === 103 || c0 === 115) && u8[start + 1] === 101 && u8[start + 2] === 116;
}

function scanSimpleTypeEnd(u8, len, p) {
  if (p >= len || !IDENT_START[u8[p]]) return -1;
  const start = p;
  p += 1;
  while (p < len && IDENT_PART[u8[p]]) p += 1;
  if (!isNameSlice(u8, start, p)) return -1;
  while (p < len && u8[p] === 46) {
    p += 1;
    if (p >= len || !IDENT_START[u8[p]]) return -1;
    p += 1;
    while (p < len && IDENT_PART[u8[p]]) p += 1;
  }
  if (p < len && u8[p] === 91) {
    let d = 1;
    p += 1;
    while (p < len && d > 0) {
      const b = u8[p];
      if (b === 91) d += 1;
      else if (b === 93) d -= 1;
      else if (b === 10 || b === 34 || b === 39 || b === 35 || b === 92) return -1;
      p += 1;
    }
    if (d !== 0) return -1;
  }
  return p;
}

function isBackslashNewline(u8, len, p) {
  return (p + 1 < len && u8[p + 1] === 10) || (p + 2 < len && u8[p + 1] === 13 && u8[p + 2] === 10);
}

// quirk: Reusable monomorphic parser over UTF-8 Uint8Array mirrors Godot 4.7.2 GDScriptTokenizerText + GDScriptParser without ConsString or regex overhead.
class GdL20Parser {
  constructor() {
    this.file = "";
    this.strictFile = false;
    this.text = "";
    this.buf = SCRATCH;
    this.bufView = SCRATCH;
    this.u8 = SCRATCH_U8;
    this.len = 0;
    this.isAscii = true;
    this.pos = 0;
    this.line = 1;
    this.nextFunc = 0;

    this.tokKind = TK_EOF;
    this.tokStart = 0;
    this.tokEnd = 0;
    this.tokLine = 1;

    this.bracketDepth = 0;
    this.atLineStart = true;
    this.emittedEofNewline = false;
    this.pendingIndent = false;
    this.pendingDedents = 0;
    this.singleLineDepth = 0;

    this.indentStack = new Int32Array(256);
    this.indentTop = 0;
    this.baseIndentTop = 0;

    this.exprSavedBracket = new Int32Array(64);
    this.exprSavedBase = new Int32Array(64);
    this.exprSavedTop = new Int32Array(64);
    this.exprSavedPendingDedents = new Int32Array(64);
    this.exprSavedPendingIndent = new Uint8Array(64);
    this.exprTop = 0;

    this.results = [];
  }

  reset(file, strictFile, text) {
    this.file = file;
    this.strictFile = strictFile;
    this.text = text;
    const maxBytes = text.length * 3;
    if (maxBytes <= SCRATCH_SIZE) {
      this.buf = SCRATCH;
      this.u8 = SCRATCH_U8;
    } else {
      const big = Buffer.allocUnsafe(maxBytes);
      this.buf = big;
      this.u8 = new Uint8Array(big.buffer, big.byteOffset, big.byteLength);
    }
    const len = this.buf.utf8Write(text, 0);
    this.len = len;
    this.isAscii = len === text.length;
    if (!this.isAscii) this.bufView = this.buf.subarray(0, len);
    this.pos =
      len >= 3 && this.u8[0] === 0xef && this.u8[1] === 0xbb && this.u8[2] === 0xbf ? 3 : 0;
    this.line = 1;
    this.nextFunc = this.findNextFunc(this.pos);

    this.tokKind = TK_EOF;
    this.tokStart = this.pos;
    this.tokEnd = this.pos;
    this.tokLine = 1;

    this.bracketDepth = 0;
    this.atLineStart = true;
    this.emittedEofNewline = false;
    this.pendingIndent = false;
    this.pendingDedents = 0;
    this.singleLineDepth = 0;

    this.indentStack[0] = 0;
    this.indentTop = 0;
    this.baseIndentTop = 0;
    this.exprTop = 0;

    this.results = [];
  }

  decodeSlice(start, end) {
    return this.isAscii ? this.text.slice(start, end) : this.buf.toString("utf8", start, end);
  }

  emitVar(line, start, end) {
    this.results.push(
      makeFinding(
        this.file,
        line,
        `untyped var ${this.decodeSlice(start, end)}; add an explicit type or := inference`,
        this.strictFile,
      ),
    );
  }

  emitConst(line, start, end) {
    this.results.push(
      makeFinding(
        this.file,
        line,
        `untyped const ${this.decodeSlice(start, end)}; use := inference or an explicit type`,
        true,
      ),
    );
  }

  emitParam(line, start, end, fnName) {
    this.results.push(
      makeFinding(
        this.file,
        line,
        `untyped parameter ${this.decodeSlice(start, end)} on func ${fnName}; add an explicit type or := default`,
        this.strictFile,
      ),
    );
  }

  emitReturn(line, fnName) {
    this.results.push(
      makeFinding(
        this.file,
        line,
        `untyped return type on func ${fnName}; add -> ReturnType (or -> void)`,
        true,
      ),
    );
  }

  findNextFunc(from) {
    const len = this.len;
    if (from >= len) return len;
    const idx = this.isAscii
      ? this.text.indexOf("func", from)
      : this.bufView.indexOf(FUNC_NEEDLE, from);
    return idx < 0 || idx >= len ? len : idx;
  }

  ensureIndentCapacity() {
    if (this.indentTop + 2 < this.indentStack.length) return;
    const next = new Int32Array(this.indentStack.length * 2);
    next.set(this.indentStack);
    this.indentStack = next;
  }

  ensureExprCapacity() {
    if (this.exprTop + 1 < this.exprSavedBracket.length) return;
    const nextSize = this.exprSavedBracket.length * 2;
    const growI32 = (arr) => {
      const next = new Int32Array(nextSize);
      next.set(arr);
      return next;
    };
    this.exprSavedBracket = growI32(this.exprSavedBracket);
    this.exprSavedBase = growI32(this.exprSavedBase);
    this.exprSavedTop = growI32(this.exprSavedTop);
    this.exprSavedPendingDedents = growI32(this.exprSavedPendingDedents);
    const pi = new Uint8Array(nextSize);
    pi.set(this.exprSavedPendingIndent);
    this.exprSavedPendingIndent = pi;
  }

  pushExpressionBlock() {
    this.ensureExprCapacity();
    const idx = this.exprTop;
    this.exprSavedBracket[idx] = this.bracketDepth;
    this.exprSavedBase[idx] = this.baseIndentTop;
    this.exprSavedTop[idx] = this.indentTop;
    this.exprSavedPendingDedents[idx] = this.pendingDedents;
    this.exprSavedPendingIndent[idx] = this.pendingIndent ? 1 : 0;
    this.exprTop = idx + 1;
    this.baseIndentTop = this.indentTop;
    this.bracketDepth = 0;
    this.pendingDedents = 0;
    this.pendingIndent = false;
  }

  popExpressionBlock() {
    if (this.exprTop === 0) return;
    const idx = this.exprTop - 1;
    this.exprTop = idx;
    this.indentTop = this.exprSavedTop[idx];
    this.baseIndentTop = this.exprSavedBase[idx];
    this.bracketDepth = this.exprSavedBracket[idx];
    this.pendingDedents = this.exprSavedPendingDedents[idx];
    this.pendingIndent = this.exprSavedPendingIndent[idx] !== 0;
    this.atLineStart = false;
    if (this.tokKind === TK_NEWLINE || this.tokKind === TK_INDENT || this.tokKind === TK_DEDENT) {
      this.readNext();
    }
  }

  scanString(p, quote) {
    const u8 = this.u8;
    const len = this.len;
    const isTriple = p + 2 < len && u8[p + 1] === quote && u8[p + 2] === quote;
    p += isTriple ? 3 : 1;
    const tbl = quote === 34 ? DQ_STOP : SQ_STOP;
    while (p < len) {
      while (p < len && tbl[u8[p]] === 0) p += 1;
      if (p >= len) return len;
      const b = u8[p];
      if (b === 92) {
        if (p + 1 < len) {
          if (u8[p + 1] === 10) this.line += 1;
          p += 2;
        } else {
          p += 1;
        }
        continue;
      }
      if (b === 10) {
        this.line += 1;
        p += 1;
        continue;
      }
      if (isTriple) {
        if (p + 2 < len && u8[p + 1] === quote && u8[p + 2] === quote) return p + 3;
        p += 1;
        continue;
      }
      return p + 1;
    }
    return len;
  }

  skipNodePathWs(p, bd) {
    const u8 = this.u8;
    const len = this.len;
    while (p < len) {
      const b = u8[p];
      if (b === 32 || b === 9 || b === 13) {
        p += 1;
        continue;
      }
      if (b === 92 && isBackslashNewline(u8, len, p)) {
        p = this.skipBackslash(p);
        continue;
      }
      if (bd > 0) {
        if (b === 10) {
          this.line += 1;
          p += 1;
          continue;
        }
        if (b === 35) {
          p += 1;
          while (p < len && u8[p] !== 10) p += 1;
          continue;
        }
      }
      break;
    }
    return p;
  }

  scanNodePathSegment(p, bd, allowPercent) {
    const u8 = this.u8;
    const len = this.len;
    if (allowPercent && p < len && u8[p] === 37) {
      p = this.skipNodePathWs(p + 1, bd);
    }
    if (p >= len) return -1;
    const b = u8[p];
    if (b === 34 || b === 39) return this.scanString(p, b);
    if (b === 114 && p + 1 < len && (u8[p + 1] === 34 || u8[p + 1] === 39)) {
      return this.scanString(p + 1, u8[p + 1]);
    }
    if (IDENT_START[b]) {
      p += 1;
      while (p < len && IDENT_PART[u8[p]]) p += 1;
      return p;
    }
    return -1;
  }

  scanNodePathTail(p, bd) {
    const u8 = this.u8;
    const len = this.len;
    while (p < len) {
      const savedP = p;
      const savedLine = this.line;
      let q = this.skipNodePathWs(p, bd);
      if (q >= len || u8[q] !== 47) {
        this.line = savedLine;
        return savedP;
      }
      q = this.skipNodePathWs(q + 1, bd);
      const segEnd = this.scanNodePathSegment(q, bd, true);
      if (segEnd < 0) {
        this.line = savedLine;
        return savedP;
      }
      p = segEnd;
    }
    return p;
  }

  scanNodePath(p, bd) {
    const u8 = this.u8;
    const len = this.len;
    const savedLine = this.line;
    let q = this.skipNodePathWs(p + 1, bd);
    if (q < len && u8[q] === 47) {
      q = this.skipNodePathWs(q + 1, bd);
    }
    const firstEnd = this.scanNodePathSegment(q, bd, true);
    if (firstEnd < 0) {
      this.line = savedLine;
      return p + 1;
    }
    return this.scanNodePathTail(firstEnd, bd);
  }

  scanPercentNodePath(p, bd) {
    const savedLine = this.line;
    const q = this.skipNodePathWs(p + 1, bd);
    const firstEnd = this.scanNodePathSegment(q, bd, false);
    if (firstEnd < 0) {
      this.line = savedLine;
      return p + 1;
    }
    return this.scanNodePathTail(firstEnd, bd);
  }

  skipBackslash(p) {
    const u8 = this.u8;
    const len = this.len;
    p += 1;
    if (p < len && u8[p] === 13) p += 1;
    if (p < len && u8[p] === 10) {
      p += 1;
      this.line += 1;
    }
    while (p < len) {
      while (p < len && (u8[p] === 32 || u8[p] === 9 || u8[p] === 13)) p += 1;
      if (p >= len) break;
      const b = u8[p];
      if (b === 10) {
        p += 1;
        this.line += 1;
        continue;
      }
      if (b === 35) {
        p += 1;
        while (p < len && u8[p] !== 10) p += 1;
        if (p < len) {
          p += 1;
          this.line += 1;
        }
        continue;
      }
      if (b === 92 && isBackslashNewline(u8, len, p)) {
        p += 1;
        if (u8[p] === 13) p += 1;
        p += 1;
        this.line += 1;
        continue;
      }
      break;
    }
    return p;
  }

  updateAfterDot(segStart, end, prevAfterDot) {
    const u8 = this.u8;
    let i = end - 1;
    while (i >= segStart) {
      const b = u8[i];
      if (b === 32 || b === 9 || b === 13) {
        i -= 1;
        continue;
      }
      return b === 46 && (i === 0 || u8[i - 1] !== 46);
    }
    return prevAfterDot;
  }

  scanNextCodeLineIndent(p) {
    const u8 = this.u8;
    const len = this.len;
    while (true) {
      let ind = 0;
      while (p < len) {
        const c = u8[p];
        if (c === 9) {
          ind += 4;
          p += 1;
        } else if (c === 32) {
          ind += 1;
          p += 1;
        } else if (c === 13) {
          p += 1;
        } else {
          break;
        }
      }
      if (p >= len) {
        this.pos = len;
        return -1;
      }
      const c = u8[p];
      if (c === 10) {
        p += 1;
        this.line += 1;
        continue;
      }
      if (c === 35) {
        p += 1;
        while (p < len && u8[p] !== 10) p += 1;
        if (p < len) {
          p += 1;
          this.line += 1;
          continue;
        }
        this.pos = len;
        return -1;
      }
      this.pos = p;
      return ind;
    }
  }

  finishNewlineAt(p) {
    const nlLine = this.line;
    this.line += 1;
    const ind = this.scanNextCodeLineIndent(p + 1);
    this.atLineStart = true;
    if (ind < 0) {
      this.emittedEofNewline = true;
      while (this.indentTop > this.baseIndentTop) {
        this.indentTop -= 1;
        this.pendingDedents += 1;
      }
    } else {
      const curInd = this.indentStack[this.indentTop];
      if (ind > curInd) {
        this.ensureIndentCapacity();
        this.indentTop += 1;
        this.indentStack[this.indentTop] = ind;
        this.pendingIndent = true;
      } else if (ind < curInd) {
        while (this.indentTop > this.baseIndentTop && ind < this.indentStack[this.indentTop]) {
          this.indentTop -= 1;
          this.pendingDedents += 1;
        }
      }
    }
    this.tokKind = TK_NEWLINE;
    this.tokStart = this.pos;
    this.tokEnd = this.pos;
    this.tokLine = nlLine;
  }

  finishScanEof(bd, nf) {
    const len = this.len;
    this.pos = len;
    this.bracketDepth = bd;
    this.nextFunc = nf;
    this.atLineStart = true;
    this.emittedEofNewline = true;
    if (bd === 0 && this.indentTop > this.baseIndentTop) {
      this.indentTop -= 1;
      while (this.indentTop > this.baseIndentTop) {
        this.indentTop -= 1;
        this.pendingDedents += 1;
      }
      this.tokKind = TK_DEDENT;
    } else {
      this.tokKind = TK_EOF;
    }
    this.tokStart = len;
    this.tokEnd = len;
    this.tokLine = this.line;
  }

  advance() {
    const prev = this.tokKind;
    if (prev === TK_LPAREN || prev === TK_LBRACKET || prev === TK_LBRACE) {
      this.bracketDepth += 1;
    } else if (prev === TK_RPAREN || prev === TK_RBRACKET || prev === TK_RBRACE) {
      if (this.bracketDepth > 0) this.bracketDepth -= 1;
    }
    this.readNext();
  }

  readNext() {
    const prevKind = this.tokKind;
    if (this.pendingIndent) {
      this.pendingIndent = false;
      this.tokKind = TK_INDENT;
      this.tokStart = this.pos;
      this.tokEnd = this.pos;
      this.tokLine = this.line;
      return;
    }
    if (this.pendingDedents > 0) {
      this.pendingDedents -= 1;
      this.tokKind = TK_DEDENT;
      this.tokStart = this.pos;
      this.tokEnd = this.pos;
      this.tokLine = this.line;
      return;
    }

    const u8 = this.u8;
    const len = this.len;
    let p = this.pos;

    while (true) {
      while (p < len && (u8[p] === 32 || u8[p] === 9 || u8[p] === 13)) p += 1;
      if (p >= len) {
        this.pos = len;
        if (this.bracketDepth === 0) {
          if (!this.atLineStart && !this.emittedEofNewline) {
            this.emittedEofNewline = true;
            this.atLineStart = true;
            while (this.indentTop > this.baseIndentTop) {
              this.indentTop -= 1;
              this.pendingDedents += 1;
            }
            this.tokKind = TK_NEWLINE;
            this.tokStart = len;
            this.tokEnd = len;
            this.tokLine = this.line;
            return;
          }
          if (this.indentTop > this.baseIndentTop) {
            this.indentTop -= 1;
            this.tokKind = TK_DEDENT;
            this.tokStart = len;
            this.tokEnd = len;
            this.tokLine = this.line;
            return;
          }
        }
        this.tokKind = TK_EOF;
        this.tokStart = len;
        this.tokEnd = len;
        this.tokLine = this.line;
        return;
      }

      const b = u8[p];
      if (b === 35) {
        p += 1;
        while (p < len && u8[p] !== 10) p += 1;
        continue;
      }
      if (b === 92) {
        if (isBackslashNewline(u8, len, p)) {
          p = this.skipBackslash(p);
          continue;
        }
        this.atLineStart = false;
        this.tokKind = TK_OTHER;
        this.tokStart = p;
        this.tokEnd = p + 1;
        this.tokLine = this.line;
        this.pos = p + 1;
        return;
      }
      if (b === 10) {
        if (this.bracketDepth > 0 || this.atLineStart) {
          p += 1;
          this.line += 1;
          continue;
        }
        this.finishNewlineAt(p);
        return;
      }

      this.atLineStart = false;
      const start = p;
      const startLine = this.line;

      if (IDENT_START[b]) {
        if (b === 114 && p + 1 < len && (u8[p + 1] === 34 || u8[p + 1] === 39)) {
          p = this.scanString(p + 1, u8[p + 1]);
          this.tokKind = TK_LITERAL;
        } else {
          p += 1;
          while (p < len && IDENT_PART[u8[p]]) p += 1;
          this.tokKind = prevKind === TK_DOT ? TK_IDENT : classifyKw(u8, start, p);
        }
      } else if (b === 34 || b === 39) {
        p = this.scanString(p, b);
        this.tokKind = TK_LITERAL;
      } else if (b >= 48 && b <= 57) {
        if (b === 48 && p + 1 < len && (u8[p + 1] === 120 || u8[p + 1] === 88)) {
          p += 2;
          while (p < len) {
            const h = u8[p];
            if ((h >= 48 && h <= 57) || (h >= 65 && h <= 70) || (h >= 97 && h <= 102) || h === 95) {
              p += 1;
            } else {
              break;
            }
          }
        } else if (b === 48 && p + 1 < len && (u8[p + 1] === 98 || u8[p + 1] === 66)) {
          p += 2;
          while (p < len && (u8[p] === 48 || u8[p] === 49 || u8[p] === 95)) p += 1;
        } else {
          p += 1;
          while (p < len && ((u8[p] >= 48 && u8[p] <= 57) || u8[p] === 95)) p += 1;
          if (p < len && u8[p] === 46 && (p + 1 >= len || u8[p + 1] !== 46)) {
            p += 1;
            while (p < len && ((u8[p] >= 48 && u8[p] <= 57) || u8[p] === 95)) p += 1;
          }
          if (p < len && (u8[p] === 101 || u8[p] === 69)) {
            let q = p + 1;
            if (q < len && (u8[q] === 43 || u8[q] === 45)) q += 1;
            if (q < len && u8[q] >= 48 && u8[q] <= 57) {
              p = q + 1;
              while (p < len && ((u8[p] >= 48 && u8[p] <= 57) || u8[p] === 95)) p += 1;
            }
          }
        }
        this.tokKind = TK_LITERAL;
      } else if (b === 36) {
        p = this.scanNodePath(p, this.bracketDepth);
        this.tokKind = TK_LITERAL;
      } else if (b === 37) {
        if (p + 1 < len && u8[p + 1] === 61) {
          p += 2;
          this.tokKind = TK_OTHER;
        } else if (!isValueEndToken(prevKind)) {
          const nextP = this.scanPercentNodePath(p, this.bracketDepth);
          p = nextP;
          this.tokKind = nextP > start + 1 ? TK_LITERAL : TK_OTHER;
        } else {
          p += 1;
          this.tokKind = TK_OTHER;
        }
      } else {
        const single = SINGLE_TOK[b];
        if (single !== 0) {
          this.tokKind = single;
          p += 1;
        } else if (b === 61) {
          if (p + 1 < len && u8[p + 1] === 61) {
            this.tokKind = TK_OTHER;
            p += 2;
          } else {
            this.tokKind = TK_EQ;
            p += 1;
          }
        } else if (b === 45) {
          if (p + 1 < len && u8[p + 1] === 62) {
            this.tokKind = TK_ARROW;
            p += 2;
          } else {
            this.tokKind = TK_OTHER;
            p += p + 1 < len && u8[p + 1] === 61 ? 2 : 1;
          }
        } else if (b === 46) {
          if (p + 2 < len && u8[p + 1] === 46 && u8[p + 2] === 46) {
            this.tokKind = TK_ELLIPSIS;
            p += 3;
          } else if (p + 1 < len && u8[p + 1] === 46) {
            this.tokKind = TK_OTHER;
            p += 2;
          } else if (p + 1 < len && u8[p + 1] >= 48 && u8[p + 1] <= 57) {
            p += 2;
            while (p < len && ((u8[p] >= 48 && u8[p] <= 57) || u8[p] === 95)) p += 1;
            if (p < len && (u8[p] === 101 || u8[p] === 69)) {
              let q = p + 1;
              if (q < len && (u8[q] === 43 || u8[q] === 45)) q += 1;
              if (q < len && u8[q] >= 48 && u8[q] <= 57) {
                p = q + 1;
                while (p < len && ((u8[p] >= 48 && u8[p] <= 57) || u8[p] === 95)) p += 1;
              }
            }
            this.tokKind = TK_LITERAL;
          } else {
            this.tokKind = TK_DOT;
            p += 1;
          }
        } else {
          this.tokKind = TK_OTHER;
          if (
            (b === 42 || b === 60 || b === 62) &&
            p + 2 < len &&
            u8[p + 1] === b &&
            u8[p + 2] === 61
          ) {
            p += 3;
          } else if (
            (b === 33 ||
              b === 37 ||
              b === 38 ||
              b === 42 ||
              b === 43 ||
              b === 47 ||
              b === 60 ||
              b === 62 ||
              b === 94 ||
              b === 124) &&
            p + 1 < len &&
            u8[p + 1] === 61
          ) {
            p += 2;
          } else {
            p += 1;
          }
        }
      }
      this.tokStart = start;
      this.tokEnd = p;
      this.tokLine = startLine;
      this.pos = p;
      return;
    }
  }

  skipExprTail(baseBd, stopColon, stopComma) {
    const u8 = this.u8;
    const len = this.len;
    const tbl = stopColon
      ? stopComma
        ? EXPR_TBL_COLON_COMMA
        : EXPR_TBL_COLON
      : stopComma
        ? EXPR_TBL_COMMA
        : EXPR_TBL_NONE;
    let p = this.pos;
    let bd = this.bracketDepth;
    let nf = this.nextFunc;
    if (nf < p) nf = this.findNextFunc(p);
    let limit = nf < len ? nf : len;
    let afterDot = false;

    while (p < len) {
      const segStart = p;
      while (p < limit && tbl[u8[p]] === 0) p += 1;
      if (p === nf) {
        const beforeOk = p === 0 || IDENT_PART[u8[p - 1]] === 0;
        const afterOk = p + 4 >= len || IDENT_PART[u8[p + 4]] === 0;
        if (beforeOk && afterOk && !this.updateAfterDot(segStart, p, afterDot)) {
          this.pos = p;
          this.bracketDepth = bd;
          this.nextFunc = nf;
          this.atLineStart = false;
          this.readNext();
          return;
        }
        afterDot = false;
        nf = this.findNextFunc(p + 1);
        limit = nf < len ? nf : len;
        continue;
      }
      if (p >= len) break;
      const b = u8[p];
      switch (tbl[b]) {
        case 1:
          if (bd > 0) {
            if (nf < len) afterDot = this.updateAfterDot(segStart, p, afterDot);
            this.line += 1;
            p += 1;
            continue;
          }
          this.bracketDepth = 0;
          this.nextFunc = nf;
          this.finishNewlineAt(p);
          return;
        case 2:
        case 3:
          p = this.scanString(p, b);
          afterDot = false;
          break;
        case 4:
          if (nf < len) afterDot = this.updateAfterDot(segStart, p, afterDot);
          p += 1;
          while (p < len && u8[p] !== 10) p += 1;
          break;
        case 5:
          if (isBackslashNewline(u8, len, p)) {
            if (nf < len) afterDot = this.updateAfterDot(segStart, p, afterDot);
            p = this.skipBackslash(p);
          } else {
            afterDot = false;
            p += 1;
          }
          break;
        case 6:
          afterDot = false;
          bd += 1;
          p += 1;
          continue;
        case 7:
          if (bd > baseBd) {
            afterDot = false;
            bd -= 1;
            p += 1;
            continue;
          }
          this.tokKind = SINGLE_TOK[b];
          this.tokStart = p;
          this.tokEnd = p + 1;
          this.tokLine = this.line;
          this.pos = p + 1;
          this.bracketDepth = bd;
          this.nextFunc = nf;
          this.atLineStart = false;
          return;
        case 8:
        case 9:
        case 10:
          if (bd > baseBd) {
            afterDot = false;
            p += 1;
            continue;
          }
          this.tokKind = SINGLE_TOK[b];
          this.tokStart = p;
          this.tokEnd = p + 1;
          this.tokLine = this.line;
          this.pos = p + 1;
          this.bracketDepth = bd;
          this.nextFunc = nf;
          this.atLineStart = false;
          return;
        case 11:
          p = this.scanNodePath(p, bd);
          afterDot = false;
          break;
        default:
          afterDot = false;
          p += 1;
          continue;
      }
      if (nf < p) {
        nf = this.findNextFunc(p);
        limit = nf < len ? nf : len;
      }
    }
    this.pos = len;
    this.bracketDepth = bd;
    this.nextFunc = nf;
    this.atLineStart = false;
    this.readNext();
  }

  skipExprDirect(stopColon, stopComma, stopElse) {
    if (stopElse) {
      this.readNext();
      this.parseExprWithBase(this.bracketDepth, true, stopComma, true);
      return;
    }
    const baseBd = this.bracketDepth;
    this.skipExprTail(baseBd, stopColon, stopComma);
    const k = this.tokKind;
    if (
      k !== TK_NEWLINE &&
      k !== TK_SEMI &&
      k !== TK_EOF &&
      k !== TK_DEDENT &&
      !(stopColon && k === TK_COLON) &&
      !(stopComma && (k === TK_COMMA || k === TK_RPAREN || k === TK_RBRACKET || k === TK_RBRACE))
    ) {
      this.parseExprWithBase(baseBd, stopColon, stopComma, false);
    }
  }

  scanSameIndentStmtOrToken(inLambda) {
    const u8 = this.u8;
    const len = this.len;
    const tbl = inLambda ? EXPR_TBL_COLON_COMMA : EXPR_TBL_NONE;
    let p = this.pos;
    let nf = this.nextFunc;

    while (true) {
      if (p >= len) {
        this.finishScanEof(0, nf);
        return false;
      }

      let b0 = u8[p];
      if (b0 === 92 && isBackslashNewline(u8, len, p)) {
        while (p < len && u8[p] === 92 && isBackslashNewline(u8, len, p)) {
          p = this.skipBackslash(p);
        }
        if (p >= len) {
          this.finishScanEof(0, nf);
          return false;
        }
        b0 = u8[p];
      }
      if (b0 === 64) {
        this.atLineStart = false;
        this.tokKind = TK_AT;
        this.tokStart = p;
        this.tokEnd = p + 1;
        this.tokLine = this.line;
        this.pos = p + 1;
        this.nextFunc = nf;
        return false;
      }
      if (inLambda && (b0 === 41 || b0 === 93 || b0 === 125 || b0 === 44 || b0 === 58)) {
        this.atLineStart = false;
        this.tokKind = SINGLE_TOK[b0];
        this.tokStart = p;
        this.tokEnd = p + 1;
        this.tokLine = this.line;
        this.pos = p + 1;
        this.nextFunc = nf;
        return false;
      }
      if (KW_FIRST[b0] === 1) {
        let q = p + 1;
        while (q < len && IDENT_PART[u8[q]]) q += 1;
        const kw = classifyStmtKw(u8, p, q);
        if (kw !== TK_IDENT) {
          this.atLineStart = false;
          this.tokKind = kw;
          this.tokStart = p;
          this.tokEnd = q;
          this.tokLine = this.line;
          this.pos = q;
          this.nextFunc = nf;
          return false;
        }
        p = q;
      }

      let bd = 0;
      let afterDot = false;
      if (nf < p) nf = this.findNextFunc(p);
      let limit = nf < len ? nf : len;
      let lineDone = false;

      while (p < len) {
        const segStart = p;
        while (p < limit && tbl[u8[p]] === 0) p += 1;
        if (p === nf) {
          const beforeOk = p === 0 || IDENT_PART[u8[p - 1]] === 0;
          const afterOk = p + 4 >= len || IDENT_PART[u8[p + 4]] === 0;
          if (beforeOk && afterOk && !this.updateAfterDot(segStart, p, afterDot)) {
            this.pos = p;
            this.bracketDepth = bd;
            this.nextFunc = nf;
            this.atLineStart = false;
            this.readNext();
            return true;
          }
          afterDot = false;
          nf = this.findNextFunc(p + 1);
          limit = nf < len ? nf : len;
          continue;
        }
        if (p >= len) break;
        const b = u8[p];
        switch (tbl[b]) {
          case 1:
            if (bd > 0) {
              if (nf < len) afterDot = this.updateAfterDot(segStart, p, afterDot);
              this.line += 1;
              p += 1;
              continue;
            }
            p += 1;
            this.line += 1;
            lineDone = true;
            break;
          case 2:
          case 3:
            p = this.scanString(p, b);
            afterDot = false;
            break;
          case 4:
            if (nf < len) afterDot = this.updateAfterDot(segStart, p, afterDot);
            p += 1;
            while (p < len && u8[p] !== 10) p += 1;
            break;
          case 5:
            if (isBackslashNewline(u8, len, p)) {
              if (nf < len) afterDot = this.updateAfterDot(segStart, p, afterDot);
              p = this.skipBackslash(p);
            } else {
              afterDot = false;
              p += 1;
            }
            break;
          case 6:
            afterDot = false;
            bd += 1;
            p += 1;
            continue;
          case 7:
            if (bd > 0) {
              afterDot = false;
              bd -= 1;
              p += 1;
              continue;
            }
            this.tokKind = SINGLE_TOK[b];
            this.tokStart = p;
            this.tokEnd = p + 1;
            this.tokLine = this.line;
            this.pos = p + 1;
            this.bracketDepth = 0;
            this.nextFunc = nf;
            this.atLineStart = false;
            return false;
          case 8:
            if (bd > 0) {
              afterDot = false;
              p += 1;
              continue;
            }
            this.tokKind = TK_SEMI;
            this.pos = p + 1;
            this.bracketDepth = 0;
            this.nextFunc = nf;
            this.atLineStart = false;
            this.readNext();
            return false;
          case 9:
          case 10:
            if (bd > 0) {
              afterDot = false;
              p += 1;
              continue;
            }
            this.tokKind = SINGLE_TOK[b];
            this.tokStart = p;
            this.tokEnd = p + 1;
            this.tokLine = this.line;
            this.pos = p + 1;
            this.bracketDepth = 0;
            this.nextFunc = nf;
            this.atLineStart = false;
            return false;
          case 11:
            p = this.scanNodePath(p, bd);
            afterDot = false;
            break;
          default:
            afterDot = false;
            p += 1;
            continue;
        }
        if (lineDone) break;
        if (nf < p) {
          nf = this.findNextFunc(p);
          limit = nf < len ? nf : len;
        }
      }

      if (!lineDone) {
        this.finishScanEof(bd, nf);
        return false;
      }

      const ind = this.scanNextCodeLineIndent(p);
      p = this.pos;
      this.atLineStart = true;
      if (ind < 0) {
        this.finishScanEof(0, nf);
        return false;
      }

      const curInd = this.indentStack[this.indentTop];
      if (ind === curInd) continue;
      if (ind > curInd) {
        this.ensureIndentCapacity();
        this.indentTop += 1;
        this.indentStack[this.indentTop] = ind;
        this.bracketDepth = 0;
        this.nextFunc = nf;
        this.tokKind = TK_INDENT;
        this.tokStart = p;
        this.tokEnd = p;
        this.tokLine = this.line;
        return false;
      }
      while (this.indentTop > this.baseIndentTop && ind < this.indentStack[this.indentTop]) {
        this.indentTop -= 1;
        this.pendingDedents += 1;
      }
      if (this.pendingDedents > 0) {
        this.pendingDedents -= 1;
        this.bracketDepth = 0;
        this.nextFunc = nf;
        this.tokKind = TK_DEDENT;
        this.tokStart = p;
        this.tokEnd = p;
        this.tokLine = this.line;
        return false;
      }
    }
  }

  parseFile() {
    this.readNext();
    while (this.tokKind !== TK_EOF) {
      const prevPos = this.pos;
      const prevKind = this.tokKind;
      this.parseBlock(false, true);
      if (this.tokKind === TK_DEDENT) {
        this.advance();
      } else if (this.tokKind !== TK_EOF && this.pos === prevPos && this.tokKind === prevKind) {
        this.advance();
      }
    }
    return this.results;
  }

  parseBlock(inLambda, inClass) {
    while (this.tokKind !== TK_EOF && this.tokKind !== TK_DEDENT) {
      if (
        inLambda &&
        (this.tokKind === TK_COMMA ||
          this.tokKind === TK_COLON ||
          this.tokKind === TK_RPAREN ||
          this.tokKind === TK_RBRACKET ||
          this.tokKind === TK_RBRACE)
      ) {
        break;
      }
      if (this.tokKind === TK_NEWLINE) {
        if (!this.pendingIndent && this.pendingDedents === 0 && this.bracketDepth === 0) {
          const midExpr = this.scanSameIndentStmtOrToken(inLambda);
          if (midExpr) this.parseExprWithBase(0, inLambda, inLambda, false);
          continue;
        }
        this.advance();
        continue;
      }
      if (this.tokKind === TK_SEMI || this.tokKind === TK_INDENT) {
        this.advance();
        continue;
      }
      const prevPos = this.pos;
      const prevKind = this.tokKind;
      this.parseStatement(inLambda, inClass);
      if (this.pos === prevPos && this.tokKind === prevKind) this.advance();
    }
  }

  parseSuiteAfterColon(inLambda, inClass) {
    if (this.bracketDepth === 0 && !this.pendingIndent && this.pendingDedents === 0) {
      const u8 = this.u8;
      const len = this.len;
      let p = this.pos;
      while (p < len && (u8[p] === 32 || u8[p] === 9 || u8[p] === 13)) p += 1;
      if (p < len && u8[p] === 35) {
        p += 1;
        while (p < len && u8[p] !== 10) p += 1;
      }
      if (p < len && u8[p] === 10) {
        this.line += 1;
        const ind = this.scanNextCodeLineIndent(p + 1);
        this.atLineStart = true;
        if (ind < 0) {
          this.emittedEofNewline = true;
          while (this.indentTop > this.baseIndentTop) {
            this.indentTop -= 1;
            this.pendingDedents += 1;
          }
          this.readNext();
          return;
        }
        const curInd = this.indentStack[this.indentTop];
        if (ind > curInd) {
          this.ensureIndentCapacity();
          this.indentTop += 1;
          this.indentStack[this.indentTop] = ind;
          const prevSingle = this.singleLineDepth;
          this.singleLineDepth = 0;
          const midExpr = this.scanSameIndentStmtOrToken(inLambda);
          if (midExpr) this.parseExprWithBase(0, inLambda, inLambda, false);
          this.parseBlock(inLambda, inClass);
          this.singleLineDepth = prevSingle;
          if (this.tokKind === TK_DEDENT) this.advance();
          return;
        }
        while (this.indentTop > this.baseIndentTop && ind < this.indentStack[this.indentTop]) {
          this.indentTop -= 1;
          this.pendingDedents += 1;
        }
        this.readNext();
        return;
      }
    }
    this.advance();
    this.parseSuite(inLambda, inClass);
  }

  parseSuite(inLambda, inClass) {
    if (this.tokKind === TK_NEWLINE) {
      this.advance();
      if (this.tokKind !== TK_INDENT) return;
      const prevSingle = this.singleLineDepth;
      this.singleLineDepth = 0;
      if (!this.pendingIndent && this.pendingDedents === 0 && this.bracketDepth === 0) {
        const midExpr = this.scanSameIndentStmtOrToken(inLambda);
        if (midExpr) this.parseExprWithBase(0, inLambda, inLambda, false);
      } else {
        this.advance();
      }
      this.parseBlock(inLambda, inClass);
      this.singleLineDepth = prevSingle;
      if (this.tokKind === TK_DEDENT) this.advance();
      return;
    }

    this.singleLineDepth += 1;
    while (true) {
      const k = this.tokKind;
      if (
        k === TK_EOF ||
        k === TK_NEWLINE ||
        k === TK_DEDENT ||
        k === TK_COLON ||
        k === TK_ELSE ||
        k === TK_ELIF ||
        (inLambda && (k === TK_COMMA || k === TK_RPAREN || k === TK_RBRACKET || k === TK_RBRACE))
      ) {
        break;
      }
      if (k === TK_SEMI) {
        this.advance();
        continue;
      }
      const prevPos = this.pos;
      const prevKind = k;
      this.parseStatement(inLambda, inClass);
      if (this.pos === prevPos && this.tokKind === prevKind) this.advance();
      if (this.tokKind !== TK_SEMI) break;
      this.advance();
    }
    this.singleLineDepth -= 1;
  }

  skipAnnotations() {
    while (this.tokKind === TK_AT) {
      this.advance();
      if (isWordToken(this.tokKind)) {
        this.tokKind = TK_OTHER;
        this.advance();
      }
      if (this.tokKind === TK_LPAREN) this.parseBracketGroup(TK_LPAREN, TK_RPAREN);
    }
  }

  parseStatement(inLambda, inClass) {
    if (this.tokKind === TK_AT) this.skipAnnotations();
    const k = this.tokKind;
    if (k === TK_EOF || k === TK_NEWLINE || k === TK_DEDENT || k === TK_SEMI) return;

    switch (k) {
      case TK_STATIC:
        this.advance();
        if (this.tokKind === TK_VAR) this.parseVarDecl(inLambda, inClass);
        else if (this.tokKind === TK_FUNC) this.parseFuncStmt(inLambda, inClass);
        else this.parseExpr(false, inLambda, this.singleLineDepth > 0);
        return;
      case TK_VAR:
        this.parseVarDecl(inLambda, inClass);
        return;
      case TK_CONST:
        this.parseConstDecl(inLambda);
        return;
      case TK_FUNC:
        this.parseFuncStmt(inLambda, inClass);
        return;
      case TK_CLASS:
        this.parseClassStmt(inLambda);
        return;
      case TK_MATCH:
        this.parseMatchStmt(inLambda);
        return;
      case TK_IF:
        this.parseIfStmt(inLambda);
        return;
      case TK_ELIF:
      case TK_WHILE:
        this.skipExprDirect(true, inLambda, false);
        if (this.tokKind === TK_COLON) this.parseSuiteAfterColon(inLambda, false);
        return;
      case TK_ELSE:
        this.advance();
        if (this.tokKind === TK_COLON) this.parseSuiteAfterColon(inLambda, false);
        return;
      case TK_FOR:
        this.parseForStmt(inLambda);
        return;
      default:
        this.parseExpr(inLambda || this.singleLineDepth > 0, inLambda, this.singleLineDepth > 0);
        return;
    }
  }

  parseType() {
    if (!isNameToken(this.tokKind)) return false;
    this.advance();
    while (this.tokKind === TK_DOT) {
      this.advance();
      if (isWordToken(this.tokKind)) this.advance();
    }
    if (this.tokKind === TK_LBRACKET) this.parseBracketGroup(TK_LBRACKET, TK_RBRACKET);
    return true;
  }

  parseConstDecl(inLambda) {
    const constLine = this.tokLine;
    if (this.singleLineDepth === 0) {
      const u8 = this.u8;
      const len = this.len;
      let p = this.pos;
      while (p < len && (u8[p] === 32 || u8[p] === 9)) p += 1;
      if (p < len && IDENT_START[u8[p]]) {
        const nameStart = p;
        p += 1;
        while (p < len && IDENT_PART[u8[p]]) p += 1;
        const nameEnd = p;
        if (isNameSlice(u8, nameStart, nameEnd)) {
          while (p < len && (u8[p] === 32 || u8[p] === 9)) p += 1;
          if (p < len) {
            const b = u8[p];
            if (b === 58) {
              if (p + 1 < len && u8[p + 1] === 61) {
                this.pos = p + 2;
                this.skipExprDirect(inLambda, inLambda, false);
                return;
              }
              let q = p + 1;
              while (q < len && (u8[q] === 32 || u8[q] === 9)) q += 1;
              const tEnd = scanSimpleTypeEnd(u8, len, q);
              if (tEnd > 0) {
                q = tEnd;
                while (q < len && (u8[q] === 32 || u8[q] === 9)) q += 1;
                if (q < len && u8[q] === 61 && (q + 1 >= len || u8[q + 1] !== 61)) {
                  this.pos = q + 1;
                  this.skipExprDirect(inLambda, inLambda, false);
                  return;
                }
              }
            } else if (b === 61 && (p + 1 >= len || u8[p + 1] !== 61)) {
              this.emitConst(constLine, nameStart, nameEnd);
              this.pos = p + 1;
              this.skipExprDirect(inLambda, inLambda, false);
              return;
            }
          }
        }
      }
    }

    this.advance();
    if (!isNameToken(this.tokKind)) return;
    const nameStart = this.tokStart;
    const nameEnd = this.tokEnd;
    this.advance();

    const stopCol = inLambda || this.singleLineDepth > 0;
    if (this.tokKind === TK_COLON) {
      this.advance();
      if (this.tokKind === TK_EQ) {
        this.skipExprDirect(stopCol, inLambda, this.singleLineDepth > 0);
        return;
      }
      if (!this.parseType()) this.emitConst(constLine, nameStart, nameEnd);
      if (this.tokKind === TK_EQ) this.skipExprDirect(stopCol, inLambda, this.singleLineDepth > 0);
      return;
    }

    if (this.tokKind === TK_EQ) {
      this.emitConst(constLine, nameStart, nameEnd);
      this.skipExprDirect(stopCol, inLambda, this.singleLineDepth > 0);
    }
  }

  parseVarDecl(inLambda, inClass) {
    const varLine = this.tokLine;
    const needColon = inClass && !inLambda;
    const stopColFast = needColon || inLambda;
    if (this.singleLineDepth === 0) {
      const u8 = this.u8;
      const len = this.len;
      let p = this.pos;
      while (p < len && (u8[p] === 32 || u8[p] === 9)) p += 1;
      if (p < len && IDENT_START[u8[p]]) {
        const nameStart = p;
        p += 1;
        while (p < len && IDENT_PART[u8[p]]) p += 1;
        const nameEnd = p;
        if (isNameSlice(u8, nameStart, nameEnd)) {
          while (p < len && (u8[p] === 32 || u8[p] === 9)) p += 1;
          if (p < len) {
            const b = u8[p];
            if (b === 58) {
              if (p + 1 < len && u8[p + 1] === 61) {
                this.pos = p + 2;
                this.skipExprDirect(stopColFast, inLambda, false);
                if (needColon && this.tokKind === TK_COLON) {
                  this.advance();
                  this.parsePropertyAccessors(inLambda);
                }
                return;
              }
              let q = p + 1;
              while (q < len && (u8[q] === 32 || u8[q] === 9)) q += 1;
              const tEnd = scanSimpleTypeEnd(u8, len, q);
              if (tEnd > 0 && !(needColon && isGetOrSet(u8, q, tEnd))) {
                q = tEnd;
                while (q < len && (u8[q] === 32 || u8[q] === 9)) q += 1;
                if (q < len && u8[q] === 61 && (q + 1 >= len || u8[q + 1] !== 61)) {
                  this.pos = q + 1;
                  this.skipExprDirect(stopColFast, inLambda, false);
                  if (needColon && this.tokKind === TK_COLON) {
                    this.advance();
                    this.parsePropertyAccessors(inLambda);
                  }
                  return;
                }
                if (q < len && u8[q] === 35) {
                  q += 1;
                  while (q < len && u8[q] !== 10) q += 1;
                }
                if (q < len && u8[q] === 10 && this.bracketDepth === 0) {
                  this.finishNewlineAt(q);
                  return;
                }
              }
            } else if (b === 61 && (p + 1 >= len || u8[p + 1] !== 61)) {
              this.emitVar(varLine, nameStart, nameEnd);
              this.pos = p + 1;
              this.skipExprDirect(stopColFast, inLambda, false);
              if (needColon && this.tokKind === TK_COLON) {
                this.advance();
                this.parsePropertyAccessors(inLambda);
              }
              return;
            } else if ((b === 10 || b === 35) && this.bracketDepth === 0) {
              let q = p;
              if (b === 35) {
                q += 1;
                while (q < len && u8[q] !== 10) q += 1;
              }
              if (q < len && u8[q] === 10) {
                this.emitVar(varLine, nameStart, nameEnd);
                this.finishNewlineAt(q);
                return;
              }
            }
          }
        }
      }
    }

    this.advance();
    if (!isNameToken(this.tokKind)) return;
    const nameStart = this.tokStart;
    const nameEnd = this.tokEnd;
    this.advance();

    const stopCol = stopColFast || this.singleLineDepth > 0;
    if (this.tokKind === TK_COLON) {
      this.advance();
      if (this.tokKind === TK_EQ) {
        this.skipExprDirect(stopCol, inLambda, this.singleLineDepth > 0);
        if (needColon && this.tokKind === TK_COLON) {
          this.advance();
          this.parsePropertyAccessors(inLambda);
        }
        return;
      }
      if (
        needColon &&
        (this.tokKind === TK_NEWLINE ||
          this.tokKind === TK_SET ||
          this.tokKind === TK_GET ||
          this.tokKind === TK_EOF ||
          this.tokKind === TK_DEDENT ||
          this.tokKind === TK_SEMI)
      ) {
        this.emitVar(varLine, nameStart, nameEnd);
        this.parsePropertyAccessors(inLambda);
        return;
      }
      if (!this.parseType()) this.emitVar(varLine, nameStart, nameEnd);
      if (this.tokKind === TK_EQ) this.skipExprDirect(stopCol, inLambda, this.singleLineDepth > 0);
      if (needColon && this.tokKind === TK_COLON) {
        this.advance();
        this.parsePropertyAccessors(inLambda);
      }
      return;
    }

    this.emitVar(varLine, nameStart, nameEnd);
    if (this.tokKind === TK_EQ) {
      this.skipExprDirect(stopCol, inLambda, this.singleLineDepth > 0);
      if (needColon && this.tokKind === TK_COLON) {
        this.advance();
        this.parsePropertyAccessors(inLambda);
      }
    }
  }

  parsePropertyAccessors(inLambda) {
    if (this.tokKind === TK_NEWLINE) {
      this.advance();
      if (this.tokKind !== TK_INDENT) return;
      this.advance();
      const prevSingle = this.singleLineDepth;
      this.singleLineDepth = 0;
      while (this.tokKind !== TK_EOF && this.tokKind !== TK_DEDENT) {
        if (this.tokKind === TK_NEWLINE || this.tokKind === TK_SEMI || this.tokKind === TK_COMMA) {
          this.advance();
          continue;
        }
        const prevPos = this.pos;
        const prevKind = this.tokKind;
        this.parseOnePropAccessor(inLambda);
        if (this.pos === prevPos && this.tokKind === prevKind) this.advance();
      }
      this.singleLineDepth = prevSingle;
      if (this.tokKind === TK_DEDENT) this.advance();
      return;
    }

    while (this.tokKind === TK_GET || this.tokKind === TK_SET) {
      this.parseOnePropAccessor(inLambda);
      if (this.tokKind !== TK_COMMA) break;
      this.advance();
    }
  }

  parseOnePropAccessor(inLambda) {
    if (this.tokKind === TK_GET) {
      this.advance();
      if (this.tokKind === TK_EQ) {
        this.advance();
        if (isNameToken(this.tokKind)) this.advance();
      } else {
        if (this.tokKind === TK_LPAREN) this.parseBracketGroup(TK_LPAREN, TK_RPAREN);
        if (this.tokKind === TK_COLON) this.parseSuiteAfterColon(inLambda, false);
      }
      return;
    }
    if (this.tokKind === TK_SET) {
      this.advance();
      if (this.tokKind === TK_EQ) {
        this.advance();
        if (isNameToken(this.tokKind)) this.advance();
      } else {
        if (this.tokKind === TK_LPAREN) this.parseBracketGroup(TK_LPAREN, TK_RPAREN);
        if (this.tokKind === TK_COLON) this.parseSuiteAfterColon(inLambda, false);
      }
      return;
    }
    this.parseStatement(inLambda, false);
  }

  tryFastCleanFuncHeader() {
    const u8 = this.u8;
    const len = this.len;
    let p = this.pos;
    while (p < len && (u8[p] === 32 || u8[p] === 9)) p += 1;
    if (p >= len || !IDENT_START[u8[p]]) return false;
    const fnStart = p;
    p += 1;
    while (p < len && IDENT_PART[u8[p]]) p += 1;
    if (!isNameSlice(u8, fnStart, p)) return false;
    while (p < len && (u8[p] === 32 || u8[p] === 9)) p += 1;
    if (p >= len || u8[p] !== 40) return false;
    p += 1;

    let nf = this.nextFunc;
    if (nf < p) {
      nf = this.findNextFunc(p);
      this.nextFunc = nf;
    }

    while (true) {
      while (p < len && (u8[p] === 32 || u8[p] === 9)) p += 1;
      if (p >= len || p >= nf) return false;
      if (u8[p] === 41) {
        p += 1;
        break;
      }
      if (!IDENT_START[u8[p]]) return false;
      const pStart = p;
      p += 1;
      while (p < len && IDENT_PART[u8[p]]) p += 1;
      if (!isNameSlice(u8, pStart, p)) return false;
      while (p < len && (u8[p] === 32 || u8[p] === 9)) p += 1;
      if (p >= len || u8[p] !== 58) return false;
      p += 1;
      while (p < len && (u8[p] === 32 || u8[p] === 9)) p += 1;
      if (p >= len) return false;

      let hasDefault = false;
      if (u8[p] === 61 && (p + 1 >= len || u8[p + 1] !== 61)) {
        hasDefault = true;
        p += 1;
      } else {
        const tEnd = scanSimpleTypeEnd(u8, len, p);
        if (tEnd < 0 || tEnd >= nf) return false;
        p = tEnd;
        while (p < len && (u8[p] === 32 || u8[p] === 9)) p += 1;
        if (p < len && u8[p] === 61 && (p + 1 >= len || u8[p + 1] !== 61)) {
          hasDefault = true;
          p += 1;
        }
      }

      if (hasDefault) {
        let d = 0;
        while (p < len) {
          if (p >= nf) return false;
          const b = u8[p];
          if (b === 10 || b === 34 || b === 39 || b === 35 || b === 92) return false;
          if (b === 40 || b === 91 || b === 123) {
            d += 1;
            p += 1;
            continue;
          }
          if (b === 41 || b === 93 || b === 125) {
            if (d === 0) break;
            d -= 1;
            p += 1;
            continue;
          }
          if (b === 44 && d === 0) break;
          p += 1;
        }
      }

      if (p >= len) return false;
      if (u8[p] === 44) {
        p += 1;
        continue;
      }
      if (u8[p] === 41) {
        p += 1;
        break;
      }
      return false;
    }

    while (p < len && (u8[p] === 32 || u8[p] === 9)) p += 1;
    if (p + 1 >= len || u8[p] !== 45 || u8[p + 1] !== 62) return false;
    p += 2;
    while (p < len && (u8[p] === 32 || u8[p] === 9)) p += 1;
    const rEnd = scanSimpleTypeEnd(u8, len, p);
    if (rEnd < 0) return false;
    p = rEnd;
    while (p < len && (u8[p] === 32 || u8[p] === 9)) p += 1;
    if (p >= len || u8[p] !== 58) return false;

    this.pos = p + 1;
    this.tokKind = TK_COLON;
    this.parseSuiteAfterColon(false, false);
    return true;
  }

  parseFuncStmt(inLambda, inClass) {
    if (inClass && !inLambda && this.singleLineDepth === 0 && this.bracketDepth === 0) {
      if (this.tryFastCleanFuncHeader()) return;
    }

    const fnLine = this.tokLine;
    this.advance();
    if (this.tokKind === TK_LPAREN) {
      this.parseLambdaFromParen();
      return;
    }
    if (!inClass) {
      if (isNameToken(this.tokKind)) this.advance();
      if (this.tokKind === TK_LPAREN) this.parseLambdaFromParen();
      return;
    }
    if (!isNameToken(this.tokKind)) return;
    const fnNameStart = this.tokStart;
    const fnNameEnd = this.tokEnd;
    let fnName = "";
    this.advance();
    if (this.tokKind !== TK_LPAREN) return;
    this.advance();

    const paramBase = this.bracketDepth;
    while (this.tokKind !== TK_RPAREN && this.tokKind !== TK_EOF) {
      if (this.tokKind === TK_COMMA || this.tokKind === TK_NEWLINE) {
        this.advance();
        continue;
      }
      const prevPos = this.pos;
      const prevKind = this.tokKind;
      if (this.tokKind === TK_ELLIPSIS) this.advance();
      if (!isNameToken(this.tokKind)) {
        this.advance();
        continue;
      }
      const pStart = this.tokStart;
      const pEnd = this.tokEnd;
      const pLine = this.tokLine;
      this.advance();
      if (this.tokKind === TK_COLON) {
        this.advance();
        if (this.tokKind === TK_EQ) {
          this.advance();
          this.parseExprWithBase(paramBase, true, true, false);
        } else {
          if (!this.parseType()) {
            if (!fnName) fnName = this.decodeSlice(fnNameStart, fnNameEnd);
            this.emitParam(pLine, pStart, pEnd, fnName);
          }
          if (this.tokKind === TK_EQ) {
            this.advance();
            this.parseExprWithBase(paramBase, true, true, false);
          }
        }
      } else {
        if (!fnName) fnName = this.decodeSlice(fnNameStart, fnNameEnd);
        this.emitParam(pLine, pStart, pEnd, fnName);
        if (this.tokKind === TK_EQ) {
          this.advance();
          this.parseExprWithBase(paramBase, true, true, false);
        }
      }
      if (this.tokKind === TK_COMMA) this.advance();
      else if (this.pos === prevPos && this.tokKind === prevKind) this.advance();
    }
    if (this.tokKind === TK_RPAREN) this.advance();

    let hasReturn = false;
    if (this.tokKind === TK_ARROW) {
      this.advance();
      hasReturn = this.parseType();
    }
    if (!hasReturn) {
      if (!fnName) fnName = this.decodeSlice(fnNameStart, fnNameEnd);
      this.emitReturn(fnLine, fnName);
    }
    if (this.tokKind === TK_COLON) this.parseSuiteAfterColon(inLambda, false);
  }

  parseClassStmt(inLambda) {
    this.advance();
    while (
      this.tokKind !== TK_COLON &&
      this.tokKind !== TK_NEWLINE &&
      this.tokKind !== TK_DEDENT &&
      this.tokKind !== TK_SEMI &&
      this.tokKind !== TK_EOF
    ) {
      this.advance();
    }
    if (this.tokKind === TK_COLON) this.parseSuiteAfterColon(inLambda, true);
  }

  parseIfStmt(inLambda) {
    this.skipExprDirect(true, inLambda, false);
    if (this.tokKind === TK_COLON) this.parseSuiteAfterColon(inLambda, false);
    while (this.tokKind === TK_ELIF) {
      this.skipExprDirect(true, inLambda, false);
      if (this.tokKind === TK_COLON) this.parseSuiteAfterColon(inLambda, false);
    }
    if (this.tokKind === TK_ELSE) {
      this.advance();
      if (this.tokKind === TK_COLON) this.parseSuiteAfterColon(inLambda, false);
    }
  }

  parseForStmt(inLambda) {
    if (this.singleLineDepth === 0) {
      const u8 = this.u8;
      const len = this.len;
      let p = this.pos;
      while (p < len && (u8[p] === 32 || u8[p] === 9)) p += 1;
      if (p < len && IDENT_START[u8[p]]) {
        p += 1;
        while (p < len && IDENT_PART[u8[p]]) p += 1;
        while (p < len && (u8[p] === 32 || u8[p] === 9)) p += 1;
        if (p < len && u8[p] === 58) {
          p += 1;
          while (p < len && (u8[p] === 32 || u8[p] === 9)) p += 1;
          const tEnd = scanSimpleTypeEnd(u8, len, p);
          if (tEnd > 0) {
            p = tEnd;
            while (p < len && (u8[p] === 32 || u8[p] === 9)) p += 1;
          } else {
            p = -1;
          }
        }
        if (
          p > 0 &&
          p + 2 < len &&
          u8[p] === 105 &&
          u8[p + 1] === 110 &&
          IDENT_PART[u8[p + 2]] === 0
        ) {
          this.pos = p + 2;
          this.skipExprDirect(true, inLambda, false);
          if (this.tokKind === TK_COLON) this.parseSuiteAfterColon(inLambda, false);
          return;
        }
      }
    }
    this.advance();
    if (isNameToken(this.tokKind)) {
      this.advance();
      if (this.tokKind === TK_COLON) {
        this.advance();
        this.parseType();
      }
    }
    if (this.tokKind === TK_IN) {
      this.skipExprDirect(true, inLambda, false);
    } else {
      this.parseExpr(true, inLambda, false);
    }
    if (this.tokKind === TK_COLON) this.parseSuiteAfterColon(inLambda, false);
  }

  parseMatchStmt(inLambda) {
    this.tokKind = TK_OTHER;
    this.skipExprDirect(true, inLambda, false);
    if (this.tokKind === TK_COLON) this.advance();
    if (this.tokKind === TK_NEWLINE) this.advance();
    if (this.tokKind !== TK_INDENT) return;
    this.advance();

    const prevSingle = this.singleLineDepth;
    this.singleLineDepth = 0;

    while (this.tokKind !== TK_DEDENT && this.tokKind !== TK_EOF) {
      if (
        inLambda &&
        (this.tokKind === TK_COMMA ||
          this.tokKind === TK_RPAREN ||
          this.tokKind === TK_RBRACKET ||
          this.tokKind === TK_RBRACE)
      ) {
        break;
      }
      if (this.tokKind === TK_NEWLINE || this.tokKind === TK_SEMI) {
        this.advance();
        continue;
      }
      const prevPos = this.pos;
      const prevKind = this.tokKind;
      this.parseMatchPattern(inLambda);
      if (this.tokKind === TK_WHEN) {
        this.tokKind = TK_OTHER;
        this.skipExprDirect(true, false, false);
      }
      if (this.tokKind === TK_COLON) this.parseSuiteAfterColon(inLambda, false);
      if (this.pos === prevPos && this.tokKind === prevKind) this.advance();
    }

    this.singleLineDepth = prevSingle;
    if (this.tokKind === TK_DEDENT) this.advance();
  }

  parseMatchPattern(inLambda) {
    let hasPatternTok = false;
    while (
      this.tokKind !== TK_COLON &&
      this.tokKind !== TK_NEWLINE &&
      this.tokKind !== TK_DEDENT &&
      this.tokKind !== TK_SEMI &&
      this.tokKind !== TK_EOF
    ) {
      if (this.tokKind === TK_WHEN && hasPatternTok) break;
      if (
        inLambda &&
        (this.tokKind === TK_RPAREN || this.tokKind === TK_RBRACKET || this.tokKind === TK_RBRACE)
      ) {
        break;
      }
      if (this.tokKind === TK_COMMA) {
        this.advance();
        hasPatternTok = false;
      } else if (this.tokKind === TK_VAR) {
        this.advance();
        if (isNameToken(this.tokKind)) this.advance();
        hasPatternTok = true;
      } else if (this.tokKind === TK_DOT) {
        this.advance();
        if (isWordToken(this.tokKind)) this.advance();
        hasPatternTok = true;
      } else if (this.tokKind === TK_LPAREN) {
        this.parsePatternGroup(TK_RPAREN);
        hasPatternTok = true;
      } else if (this.tokKind === TK_LBRACKET) {
        this.parsePatternGroup(TK_RBRACKET);
        hasPatternTok = true;
      } else if (this.tokKind === TK_LBRACE) {
        this.parsePatternGroup(TK_RBRACE);
        hasPatternTok = true;
      } else {
        hasPatternTok = isValueEndToken(this.tokKind);
        this.advance();
      }
    }
  }

  parsePatternGroup(closeKind) {
    this.advance();
    while (this.tokKind !== closeKind && this.tokKind !== TK_EOF) {
      if (this.tokKind === TK_LPAREN) this.parsePatternGroup(TK_RPAREN);
      else if (this.tokKind === TK_LBRACKET) this.parsePatternGroup(TK_RBRACKET);
      else if (this.tokKind === TK_LBRACE) this.parsePatternGroup(TK_RBRACE);
      else if (
        this.tokKind === TK_RPAREN ||
        this.tokKind === TK_RBRACKET ||
        this.tokKind === TK_RBRACE
      ) {
        break;
      } else {
        this.advance();
      }
    }
    if (this.tokKind === closeKind) this.advance();
  }

  parseBracketGroup(openKind, closeKind) {
    if (this.tokKind !== openKind) return;
    this.advance();
    const innerBase = this.bracketDepth;
    while (this.tokKind !== closeKind && this.tokKind !== TK_EOF) {
      const k = this.tokKind;
      if (
        k === TK_COMMA ||
        k === TK_COLON ||
        k === TK_NEWLINE ||
        k === TK_SEMI ||
        k === TK_DEDENT ||
        k === TK_INDENT
      ) {
        this.advance();
        continue;
      }
      if (k === TK_RPAREN || k === TK_RBRACKET || k === TK_RBRACE) break;
      const prevPos = this.pos;
      const prevKind = k;
      this.parseExprWithBase(innerBase, true, true, false);
      if (this.pos === prevPos && this.tokKind === prevKind) this.advance();
    }
    if (this.tokKind === closeKind) {
      if (this.bracketDepth > 0) this.bracketDepth -= 1;
      this.tokKind = TK_OTHER;
      this.readNext();
    }
  }

  parseExpr(stopColon, stopComma, stopElse) {
    this.parseExprWithBase(this.bracketDepth, stopColon, stopComma, stopElse);
  }

  parseExprWithBase(baseBd, stopColon, stopComma, stopElse) {
    let ternaryDepth = 0;
    while (true) {
      const k = this.tokKind;
      if (k === TK_EOF || k === TK_DEDENT || k === TK_INDENT) break;
      if (k === TK_NEWLINE) {
        if (this.bracketDepth === 0) break;
        this.advance();
        continue;
      }
      if (k === TK_COLON) {
        if (stopColon && this.bracketDepth === baseBd) break;
        this.advance();
        continue;
      }
      if (k === TK_SEMI || k === TK_ELIF) {
        if (this.bracketDepth === baseBd) break;
        this.advance();
        continue;
      }
      if (k === TK_COMMA) {
        if (stopComma && this.bracketDepth === baseBd) break;
        this.advance();
        continue;
      }
      if (k === TK_RPAREN || k === TK_RBRACKET || k === TK_RBRACE) {
        if (this.bracketDepth === baseBd) break;
        this.advance();
        continue;
      }
      if (k === TK_LPAREN || k === TK_LBRACKET || k === TK_LBRACE) {
        this.advance();
        continue;
      }
      if (k === TK_IF) {
        if (stopElse && this.bracketDepth === baseBd) ternaryDepth += 1;
        this.advance();
        continue;
      }
      if (k === TK_ELSE) {
        if (stopElse && this.bracketDepth === baseBd) {
          if (ternaryDepth === 0) break;
          ternaryDepth -= 1;
        }
        this.advance();
        continue;
      }
      if (k === TK_DOT) {
        this.advance();
        if (isWordToken(this.tokKind)) this.advance();
        continue;
      }
      if (k === TK_FUNC) {
        if (this.parseLambda()) break;
        continue;
      }
      if (!stopElse) {
        this.skipExprTail(baseBd, stopColon, stopComma);
      } else {
        this.advance();
      }
    }
  }

  parseLambda() {
    this.advance();
    if (isNameToken(this.tokKind)) this.advance();
    if (this.tokKind !== TK_LPAREN) return false;
    return this.parseLambdaFromParen();
  }

  parseLambdaFromParen() {
    this.parseBracketGroup(TK_LPAREN, TK_RPAREN);
    if (this.tokKind === TK_ARROW) {
      this.advance();
      this.parseType();
    }
    if (this.tokKind !== TK_COLON) return false;
    const colonLine = this.tokLine;
    const pushed = this.bracketDepth > 0;
    if (pushed) this.pushExpressionBlock();
    this.parseSuiteAfterColon(true, false);
    if (pushed) this.popExpressionBlock();
    return !pushed && this.tokLine > colonLine;
  }
}

const PARSER = new GdL20Parser();

export function lintL20(file, rel, text, _cachedLines = null) {
  PARSER.reset(file, L20_STRICT_TYPED_FILES.has(rel), text);
  return PARSER.parseFile();
}
