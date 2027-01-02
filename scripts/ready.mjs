#!/usr/bin/env node
import { spawn, spawnSync } from "node:child_process";
import {
  closeSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  openSync,
  readFileSync,
  readSync,
  rmSync,
  statSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { StringDecoder } from "node:string_decoder";
import { DEFAULT_SKETCH, checkImportStamp } from "./import-stamp.mjs";
import { REPO_ROOT, isMain, parseCliArgs, writeJsonAtomic } from "./lib/cli.mjs";
import { godotStateEnv, resolveGodotBinary, testGodot } from "./lib/godot-runtime.mjs";
import { enterQueue } from "./lib/queue.mjs";
import { quietFile, quietUntil } from "./lib/quiet.mjs";
import { gitOptional } from "./lib/git.mjs";
import { withoutTeardownNoise } from "./lib/exit-noise.mjs";
import {
  keyNow,
  keyOf,
  readReceipt,
  rowsNow,
  trunkBase,
  writeReceipt,
} from "./lib/ready-state.mjs";
import {
  atRisk,
  changedSince as changedSinceBase,
  listScripts,
  loadedAlone,
  scriptsToLoad,
  slowdown,
  textsAt,
} from "./load-check.mjs";

const HELP = `Usage: npm run sketch:ready [-- --full | --again | --only <part> | --unfinished "<why>" | --shrink]

The check every piece of work that changed the game passes before it is called done. It plays the files as they
lie there, committed or not, in headless games side by side. Every run does this:
  game     every .gd file under src/ compiles, and none has a GDScript warning that scripts/ready-warnings.json does
           not list; every table of the game still has the fingerprint written down for it
  changed  the tests and tools you changed, and those that use a name you changed, compile the same way; every .tscn
           and .tres loads and instantiates, and stored node paths, UIDs and exports lead somewhere; no signal lost
           its last listener through your change
It starts no fight, so a null, a freed object or a missing node that only shows in play passes it.
With --full, as the pull request and a push to the trunk need it, also:
  game     the real game starts and fights ten seconds of game time in its first park against one machine of every
           kind but the Wardens, the same fight each time
  places   the screens open, and every other park of the run stands with the player in it
  tests    every other script compiles
A SCRIPT ERROR or an engine error in any of them is red, whatever the exit code says.

Ends with 0 when all of it passes, 1 when the game is broken, 3 when the check itself did not work (then nothing is
said about the game), 4 while this computer is measuring. A pass is kept for exactly these files; the same files
are not played twice.

  --base <ref>         the trunk your work is compared with (default: origin/t3/trunk)
  --full               everything, not only what every task needs
  --again              play it even when these files have passed
  --only <part>        only the parts whose name begins with this; gives no pass
  --unfinished "<why>" let a turn end with work that has no pass; it is then reported as NOT DONE
  --shrink             take warnings that are gone out of the list, move those of a script that moved (git add it first),
                       and seed warnings newly turned on (0 -> 1); plays everything and adds no other rows;
                       the list may not grow for existing warnings, nor may warning settings be weakened`;

export const BROKEN = 3;
export const MEASURING = 4;
const SKETCH = DEFAULT_SKETCH;
const WARNINGS = "scripts/ready-warnings.json";
const PLAYER = "res://tests/support/ready_play.gd";
export const FILES_READ = /\.(?:tscn|tres|gdshader)$/;
const FPS = 30;
const FIGHT_S = 10;
const OTHER_PARKS = [2, 3, 4, 5, 6];
const SCRIPTS_IN_ONE = 1000;
const PART_S = 180;
const GRACE_MS = 1500;
const GB = 2 ** 30;
const PART_GB = 2.5;
// quirk: the queue stops a job at 3 GB over what it asked for; a short run reached 7.0 GB and a full one 15.0 GB.
const QUEUE_PLACE = { quick: { cores: 2, gb: 8 }, full: { cores: 5, gb: 15 } };
const TARGET_S = { quick: 20, full: 75 };

// quirk: GDScript is read in millions of small pieces, and with this allocator that takes a quarter less time. The check
// quirk: says the same without it.
const ALLOCATORS = [
  "/usr/lib/x86_64-linux-gnu/libjemalloc.so.2",
  "/usr/lib/libjemalloc.so.2",
  "/usr/lib64/libjemalloc.so.2",
];

const EXIT_LEFTOVERS =
  /^(?:\d+ (?:resources still in use|RID allocations of type .* were leaked) at exit|\d+ shaders of type \w+ were never freed)/;

export function warningKey({ file, message }) {
  return `${file}: ${message.replace(/\bline \d+/g, "line N")}`;
}

const HEAD =
  /^\s*(USER SCRIPT ERROR|SCRIPT ERROR|SHADER ERROR|USER ERROR|ERROR|USER WARNING|WARNING): (.*)$/;

// quirk: Every complaint in a log with the first place in our own files that its lines name.
export function readLog(log) {
  const lines = log.split("\n");
  const found = [];
  for (let at = 0; at < lines.length; at += 1) {
    const [, kind, message] = HEAD.exec(lines[at]) ?? [];
    if (!kind) continue;
    const under = [];
    for (let next = at + 1; next < lines.length && /^\s+\S/.test(lines[next]); next += 1) {
      if (HEAD.test(lines[next])) break;
      under.push(lines[next]);
    }
    const [, file = "", line = 0] = /\(?res:\/\/([^:()"']+):(\d+)/.exec(under.join("\n")) ?? [];
    const reload = /at: GDScript::reload \(res:\/\//.test(under[0] ?? "");
    found.push({ kind: kind.replace("USER ", ""), message, file, line: Number(line), reload });
  }
  return found;
}

const place = ({ file, line, message }) =>
  file ? `${SKETCH}/${file}:${line}  ${message}` : message;

// quirk: our native helper is built for the C library of the players' computers. An older one, as in the cloud, refuses it
// quirk: with these words, and the game then runs the same steps in GDScript. Any other reason is a fault.
export function olderLibrary(rows) {
  const refused = rows.flatMap(
    ({ message }) =>
      /Can't open dynamic library: .*\/(lib[\w-]+?)\.[^/]*\. Error: .*version `GLIBC_[\d.]+' not found/.exec(
        message,
      )?.[1] ?? [],
  );
  const names = refused.map((name) => name.replace(/^lib/, ""));
  const about = (message) =>
    names.some(
      (name) =>
        message.includes(`/lib${name}.`) ||
        (message.includes(`/${name}.gdextension'`) &&
          /^(?:Can't open GDExtension dynamic library|Error loading extension)/.test(message)),
    );
  return { names: [...new Set(names)], about };
}

// quirk: What one game said: its faults, its GDScript warnings, and whether it came to its end.
export function judge({ part, log, code, signal, timedOut, platform = process.platform }) {
  const faults = [];
  const warnings = [];
  const rows = readLog(withoutTeardownNoise(log, platform));
  const native = olderLibrary(rows);
  for (const row of rows) {
    if (row.kind === "WARNING") {
      if (row.reload) warnings.push(row);
      else if (/invalid UID|Unrecognized UID/i.test(row.message)) faults.push(place(row));
      else if (!part.reads && /\bObjectDB instances? (?:was|were) leaked at exit/.test(row.message))
        faults.push(row.message);
    } else if (native.about(row.message)) continue;
    else if (!(part.reads && EXIT_LEFTOVERS.test(row.message)))
      faults.push(`${row.kind}: ${place(row)}`);
  }
  for (const [, said] of log.matchAll(/^READY FAIL (.*)$/gm))
    faults.push(said.startsWith("res://") ? said : `this does not hold: ${said}`);
  let broken = null;
  // quirk: a game that hangs is the game's fault, an engine that never got so far is not.
  if (!faults.length && timedOut && /^READY done: scripts$/m.test(log))
    faults.push(`the game hung: it did not end within ${Math.round(timedOut)} s`);
  else if (!faults.length && timedOut) broken = `it did not end within ${Math.round(timedOut)} s`;
  else if (!faults.length && (!/^READY end, \d+ failed$/m.test(log) || code !== 0)) {
    // quirk: an engine that never began says something about this computer, one that crashed on the way about the game.
    const how = signal ? `signal ${signal}` : `exit ${code}`;
    if (/^READY begins/m.test(log)) faults.push(`the game ended early (${how})`);
    else broken = `the engine did not start the check (${how})`;
  }
  return { name: part.name, faults: [...new Set(faults)], warnings, broken, without: native.names };
}

const isValidCount = (count) => typeof count === "number" && Number.isInteger(count) && count >= 0;

export function compareWarnings(warnings, listed) {
  const seen = new Map();
  for (const row of new Map(
    warnings.map((one) => [`${one.file}:${one.line}:${one.message}`, one]),
  ).values()) {
    const key = warningKey(row);
    let bucket = seen.get(key);
    if (!bucket) {
      bucket = [];
      seen.set(key, bucket);
    }
    bucket.push(row);
  }
  const fresh = [...seen].flatMap(([key, rows]) => {
    const allowed = Object.hasOwn(listed, key) && isValidCount(listed[key]) ? listed[key] : 0;
    return rows.length > allowed
      ? [`WARNING: ${place(rows.at(-1))} (${rows.length} here, ${allowed} listed)`]
      : [];
  });
  const counts = Object.fromEntries(
    [...seen].map(([key, rows]) => [key, rows.length]).toSorted(([a], [b]) => (a < b ? -1 : 1)),
  );
  const gone = Object.entries(listed).reduce((sum, [key, count]) => {
    const seenCount = Object.hasOwn(counts, key) ? counts[key] : 0;
    return sum + Math.max(0, (isValidCount(count) ? count : 0) - seenCount);
  }, 0);
  return { fresh, counts, gone };
}

// quirk: authoritative Godot 4.7.2 debug/gdscript/warnings/* enum defaults (0=Ignore, 1=Warn, 2=Error).
export const WARNING_DEFAULTS = Object.freeze({
  untyped_declaration: 0,
  inferred_declaration: 0,
  unsafe_property_access: 0,
  unsafe_method_access: 0,
  unsafe_cast: 0,
  unsafe_call_argument: 0,
  return_value_discarded: 0,
  missing_await: 0,
  unassigned_variable: 1,
  unassigned_variable_op_assign: 1,
  unused_variable: 1,
  unused_local_constant: 1,
  unused_private_class_variable: 1,
  unused_parameter: 1,
  unused_signal: 1,
  shadowed_variable: 1,
  shadowed_variable_base_class: 1,
  shadowed_global_identifier: 1,
  unreachable_code: 1,
  unreachable_pattern: 1,
  standalone_expression: 1,
  standalone_ternary: 1,
  incompatible_ternary: 1,
  unsafe_void_return: 1,
  static_called_on_instance: 1,
  missing_tool: 1,
  redundant_static_unload: 1,
  redundant_await: 1,
  assert_always_true: 1,
  assert_always_false: 1,
  integer_division: 1,
  narrowing_conversion: 1,
  int_as_enum_without_cast: 1,
  int_as_enum_without_match: 1,
  enum_variable_without_default: 1,
  empty_file: 1,
  deprecated_keyword: 1,
  confusable_identifier: 1,
  confusable_local_declaration: 1,
  confusable_local_usage: 1,
  confusable_capture_reassignment: 1,
  confusable_temporary_modification: 1,
  property_used_as_function: 1,
  constant_used_as_function: 1,
  function_used_as_property: 1,
  inference_on_variant: 2,
  native_method_override: 2,
  get_node_default_without_onready: 2,
  onready_with_export: 2,
});

const DEFAULT_ZERO_WARNING_PATTERNS = [
  [
    "untyped_declaration",
    /^(?:Variable|Parameter|Constant|"for" iterator variable) "[^"]+" has no static type\.$/,
  ],
  ["untyped_declaration", /^(?:Function|Lambda) "[^"]+\(\)" has no static return type\.$/],
  [
    "inferred_declaration",
    /^(?:Variable|Parameter|Constant|"for" iterator variable) "[^"]+" has an implicitly inferred static type\.$/,
  ],
  [
    "unsafe_property_access",
    /^The property "[^"]+" is not present on the inferred type "[^"]+" \(but may be present on a subtype\)\.$/,
  ],
  [
    "unsafe_method_access",
    /^The method "[^"]+\(\)" is not present on the inferred type "[^"]+" \(but may be present on a subtype\)\.$/,
  ],
  ["unsafe_cast", /^Casting "Variant" to "[^"]+" is unsafe\.$/],
  [
    "unsafe_call_argument",
    /^The argument \d+ of the (?:built-in |utility |native |static )?(?:function|constructor|method|lambda) "[^"]+\(\)" requires the subtype "[^"]+"(?:(?:, "[^"]+")*,? or "[^"]+")? but the supertype "[^"]+" was provided\.$/,
  ],
  [
    "return_value_discarded",
    /^The function "[^"]+\(\)" returns a value that will be discarded if not used\.$/,
  ],
  ["missing_await", /^"await" keyword might be desired because the expression is a coroutine\.$/],
];

export function warningCodeOf(key) {
  const sep = key.indexOf(": ");
  const message = sep >= 0 ? key.slice(sep + 2) : key;
  for (const [code, pattern] of DEFAULT_ZERO_WARNING_PATTERNS) {
    if (pattern.test(message)) return code;
  }
  return null;
}

const OVERRIDE_KEY_RE = /^application\/config\/project_settings_override(?:\.|$)/;
const BARE_VALUE_KEYWORDS = new Set(["true", "false", "null", "nil", "inf", "inf_neg", "nan"]);

const isAsciiDigit = (b) => b >= 48 && b <= 57;
const isAsciiHexDigit = (b) => isAsciiDigit(b) || (b >= 65 && b <= 70) || (b >= 97 && b <= 102);
const isAsciiIdentStart = (b) => (b >= 65 && b <= 90) || (b >= 97 && b <= 122) || b === 95;
const isAsciiIdentCont = (b) => isAsciiIdentStart(b) || isAsciiDigit(b);

const stripGodotEdges = (str) => {
  let start = 0;
  let end = str.length;
  while (start < end && str.charCodeAt(start) <= 32) start += 1;
  while (end > start && str.charCodeAt(end - 1) <= 32) end -= 1;
  return str.slice(start, end);
};

const decodeGodotUtf8 = (byteList) => {
  let end = byteList.indexOf(0);
  if (end < 0) end = byteList.length;
  let start = 0;
  if (end >= 3 && byteList[0] === 0xef && byteList[1] === 0xbb && byteList[2] === 0xbf) {
    start = 3;
  }
  return Buffer.from(byteList.slice(start, end)).toString("utf8");
};

// quirk: byte-level mirror of Godot 4.7.2 StreamFile + VariantParser::parse_tag_assign_eof(..., p_simple_tag=true)
// quirk: and VariantParser::parse_value() so tags, keys, escapes, numbers, keywords, and BOMs match the engine 1-to-1.
export function parseWarningSettings(text) {
  const bytes = Buffer.from(String(text ?? ""), "utf8");
  const len = bytes.length;
  let pos = 0;
  let scratch = null;
  const entries = new Map();
  const overrides = new Map();
  const duplicates = [];
  const misplaced = [];
  let section = "";
  let aborted = false;

  const skipWsAndComments = (stopOnNul = false) => {
    while (pos < len) {
      const b = bytes[pos];
      if (stopOnNul && b === 0) {
        pos = len;
        aborted = true;
        return true;
      }
      if (b <= 32) {
        pos += 1;
        continue;
      }
      if (b === 59) {
        while (pos < len && bytes[pos] !== 10) pos += 1;
        if (pos < len) pos += 1;
        continue;
      }
      break;
    }
    return false;
  };

  const readHex = (count) => {
    if (pos + count > len) return -1;
    let val = 0;
    for (let k = 0; k < count; k += 1) {
      const c = bytes[pos + k];
      let d = -1;
      if (c >= 48 && c <= 57) d = c - 48;
      else if (c >= 65 && c <= 70) d = c - 55;
      else if (c >= 97 && c <= 102) d = c - 87;
      else return -1;
      val = val * 16 + d;
    }
    pos += count;
    return val;
  };

  const readQuotedString = () => {
    const start = pos;
    pos += 1;
    const decoded = [];
    while (pos < len) {
      const b = bytes[pos];
      pos += 1;
      if (b === 0) {
        pos = len;
        aborted = true;
        return {
          raw: bytes.subarray(start, pos).toString("utf8"),
          value: decodeGodotUtf8(decoded),
          error: true,
        };
      }
      if (b === 34) {
        return {
          raw: bytes.subarray(start, pos).toString("utf8"),
          value: decodeGodotUtf8(decoded),
          error: false,
        };
      }
      if (b === 92) {
        if (pos >= len) break;
        const esc = bytes[pos];
        pos += 1;
        if (esc === 0) {
          pos = len;
          aborted = true;
          return {
            raw: bytes.subarray(start, pos).toString("utf8"),
            value: decodeGodotUtf8(decoded),
            error: true,
          };
        }
        if (esc === 98) decoded.push(8);
        else if (esc === 102) decoded.push(12);
        else if (esc === 110) decoded.push(10);
        else if (esc === 114) decoded.push(13);
        else if (esc === 116) decoded.push(9);
        else if (esc === 117) {
          let cp = readHex(4);
          if (cp >= 0) {
            if (
              cp >= 0xd800 &&
              cp <= 0xdbff &&
              pos + 6 <= len &&
              bytes[pos] === 92 &&
              bytes[pos + 1] === 117
            ) {
              const saved = pos;
              pos += 2;
              const lo = readHex(4);
              if (lo >= 0xdc00 && lo <= 0xdfff) {
                cp = 0x10000 + ((cp - 0xd800) << 10) + (lo - 0xdc00);
              } else {
                pos = saved;
              }
            }
            decoded.push(cp >= 1 && cp <= 0xff ? cp : 32);
          } else {
            decoded.push(117);
          }
        } else if (esc === 85) {
          const cp = readHex(6);
          if (cp >= 0) decoded.push(cp >= 1 && cp <= 0xff ? cp : 32);
          else decoded.push(85);
        } else {
          decoded.push(esc);
        }
      } else {
        decoded.push(b);
      }
    }
    return {
      raw: bytes.subarray(start, pos).toString("utf8"),
      value: decodeGodotUtf8(decoded),
      error: true,
    };
  };

  const readBalanced = (openByte, closeByte) => {
    if (!scratch) scratch = Buffer.allocUnsafe(len);
    let outLen = 0;
    scratch[outLen] = openByte;
    outLen += 1;
    let depth = 1;
    pos += 1;
    while (pos < len && depth > 0) {
      const b = bytes[pos];
      if (b === 0) {
        if (pos > 0 && (isAsciiIdentCont(bytes[pos - 1]) || bytes[pos - 1] === 46)) {
          pos += 1;
          continue;
        }
        pos = len;
        aborted = true;
        break;
      }
      if (b === 34) {
        const start = pos;
        readQuotedString();
        bytes.copy(scratch, outLen, start, pos);
        outLen += pos - start;
        continue;
      }
      if (b === 59) {
        while (outLen > 0 && (scratch[outLen - 1] === 32 || scratch[outLen - 1] === 9)) {
          outLen -= 1;
        }
        while (pos < len && bytes[pos] !== 10) pos += 1;
        continue;
      }
      if (b === 13) {
        pos += 1;
        continue;
      }
      if (b === openByte) depth += 1;
      else if (b === closeByte) depth -= 1;
      scratch[outLen] = b;
      outLen += 1;
      pos += 1;
    }
    return scratch.subarray(0, outLen).toString("utf8");
  };

  const readNumber = () => {
    const start = pos;
    if (bytes[pos] === 45) pos += 1;
    let state = 0;
    let expBeg = false;
    while (pos < len) {
      const b = bytes[pos];
      if (state === 0) {
        if (isAsciiDigit(b)) pos += 1;
        else if (b === 46) {
          pos += 1;
          state = 1;
        } else if (b === 101 || b === 69) {
          pos += 1;
          state = 2;
          expBeg = true;
        } else break;
      } else if (state === 1) {
        if (isAsciiDigit(b)) pos += 1;
        else if (b === 101 || b === 69) {
          pos += 1;
          state = 2;
          expBeg = true;
        } else break;
      } else if (expBeg && (b === 43 || b === 45)) {
        pos += 1;
        expBeg = false;
      } else if (isAsciiDigit(b)) {
        pos += 1;
        expBeg = false;
      } else break;
    }
    return bytes.subarray(start, pos).toString("latin1");
  };

  const readValue = () => {
    skipWsAndComments(true);
    if (pos >= len) return "";
    const b = bytes[pos];
    if (b === 34) return readQuotedString().raw;
    if ((b === 38 || b === 64) && pos + 1 < len && bytes[pos + 1] === 34) {
      pos += 1;
      return String.fromCharCode(b) + readQuotedString().raw;
    }
    if (b === 123) return readBalanced(123, 125);
    if (b === 91) return readBalanced(91, 93);
    if (b === 35) {
      const start = pos;
      pos += 1;
      while (pos < len && isAsciiHexDigit(bytes[pos])) pos += 1;
      return bytes.subarray(start, pos).toString("latin1");
    }
    if (isAsciiDigit(b)) return readNumber();
    if (b === 45) {
      if (pos + 1 < len && isAsciiDigit(bytes[pos + 1])) return readNumber();
      if (pos + 1 < len && isAsciiIdentStart(bytes[pos + 1])) {
        const start = pos;
        pos += 2;
        while (pos < len && isAsciiIdentCont(bytes[pos])) pos += 1;
        return bytes.subarray(start, pos).toString("latin1");
      }
      pos += 1;
      return "-";
    }
    if (isAsciiIdentStart(b)) {
      const start = pos;
      pos += 1;
      while (pos < len && isAsciiIdentCont(bytes[pos])) pos += 1;
      const id = bytes.subarray(start, pos).toString("latin1");
      if (BARE_VALUE_KEYWORDS.has(id)) return id;
      const afterId = pos;
      if (pos < len && bytes[pos] === 0) pos += 1;
      if (skipWsAndComments(true)) return id;
      if (id === "Array" || id === "Dictionary") {
        if (pos < len && bytes[pos] === 91) {
          const typeArg = readBalanced(91, 93);
          if (pos < len && bytes[pos] === 0) pos += 1;
          if (skipWsAndComments(true)) return `${id}${typeArg}`;
          if (pos < len && bytes[pos] === 40) return `${id}${typeArg}${readBalanced(40, 41)}`;
        }
        pos = afterId;
        return id;
      }
      if (pos < len && bytes[pos] === 40) return `${id}${readBalanced(40, 41)}`;
      pos = afterId;
      return id;
    }
    const start = pos;
    while (pos < len) {
      const c = bytes[pos];
      if (
        c <= 32 ||
        c === 59 ||
        c === 61 ||
        c === 123 ||
        c === 125 ||
        c === 91 ||
        c === 93 ||
        c === 40 ||
        c === 41 ||
        c === 34 ||
        c === 44
      )
        break;
      pos += 1;
    }
    return bytes.subarray(start, pos).toString("utf8");
  };

  const recordSetting = (sec, key, value) => {
    if (!key) return;
    const fullKey = sec ? `${sec}/${key}` : key;
    if (fullKey.startsWith("debug/gdscript/warnings/")) {
      const subkey = fullKey.slice("debug/gdscript/warnings/".length);
      if (sec !== "debug" && sec !== "") misplaced.push(`[${sec}] ${key}`);
      if (entries.has(subkey)) duplicates.push(subkey);
      entries.set(subkey, value);
      return;
    }
    if (key.startsWith("gdscript/warnings/") && sec !== "debug") {
      misplaced.push(sec ? `[${sec}] ${key}` : key);
      return;
    }
    if (key.startsWith("debug/gdscript/warnings/") && sec !== "") {
      misplaced.push(`[${sec}] ${key}`);
      return;
    }
    if (OVERRIDE_KEY_RE.test(fullKey)) {
      if (overrides.has(fullKey)) duplicates.push(fullKey);
      overrides.set(fullKey, value);
    }
  };

  while (pos < len) {
    skipWsAndComments();
    if (pos >= len) break;
    if (bytes[pos] === 91) {
      pos += 1;
      const tagBytes = [];
      let closed = false;
      while (pos < len) {
        const b = bytes[pos];
        pos += 1;
        if (b === 93 && (tagBytes.length === 0 || tagBytes[tagBytes.length - 1] !== 92)) {
          closed = true;
          break;
        }
        tagBytes.push(b);
      }
      if (!closed) break;
      const tagName = stripGodotEdges(decodeGodotUtf8(tagBytes));
      if (tagName) section = tagName;
      continue;
    }
    let key = "";
    let foundEq = false;
    let keyErr = false;
    while (pos < len) {
      const b = bytes[pos];
      if (b === 61) {
        pos += 1;
        foundEq = true;
        break;
      }
      if (b <= 32) {
        pos += 1;
        continue;
      }
      if (b === 59) {
        while (pos < len && bytes[pos] !== 10) pos += 1;
        if (pos < len) pos += 1;
        continue;
      }
      if (b === 34) {
        const q = readQuotedString();
        if (q.error) {
          keyErr = true;
          break;
        }
        key = q.value;
        continue;
      }
      key += String.fromCharCode(b);
      pos += 1;
    }
    if (keyErr || !foundEq) break;
    const value = stripGodotEdges(readValue());
    if (aborted) break;
    recordSetting(section, key, value);
  }
  return { entries, overrides, duplicates, misplaced, hasNul: bytes.includes(0) };
}

const normalizeSettingValue = (value) => {
  if (value === undefined) return undefined;
  let out = "";
  let inString = false;
  let pendingSpace = false;
  for (let i = 0; i < value.length; i += 1) {
    const ch = value[i];
    if (inString) {
      out += ch;
      if (ch === "\\" && i + 1 < value.length) {
        i += 1;
        out += value[i];
      } else if (ch === '"') {
        inString = false;
      }
      continue;
    }
    if (ch.charCodeAt(0) <= 32) {
      if (out.length > 0) pendingSpace = true;
      continue;
    }
    if (pendingSpace) {
      out += " ";
      pendingSpace = false;
    }
    out += ch;
    if (ch === '"') inString = true;
  }
  return out;
};

// quirk: the list is part of the work it judges, so it counts only as far as the trunk's own list goes,
// quirk: except for warning codes newly turned on from 0 -> 1 in project.godot. Before the trunk has one,
// quirk: the list as it stands is the first.
export function allowedWarnings(listed, trunk, newlyEnabled = new Set()) {
  if (!trunk) {
    return Object.fromEntries(
      Object.entries(listed).map(([key, count]) => [key, isValidCount(count) ? count : 0]),
    );
  }
  return Object.fromEntries(
    Object.entries(listed).map(([key, count]) => {
      if (!isValidCount(count)) return [key, 0];
      const code = newlyEnabled.size ? warningCodeOf(key) : null;
      if (code && newlyEnabled.has(code)) return [key, count];
      const trunkCount = Object.hasOwn(trunk, key) && isValidCount(trunk[key]) ? trunk[key] : 0;
      return [key, Math.min(count, trunkCount)];
    }),
  );
}

export function addedRows(listed, trunk, newlyEnabled = new Set()) {
  const faults = [];
  for (const [key, count] of Object.entries(listed)) {
    if (!isValidCount(count)) {
      faults.push(`${WARNINGS}  has an invalid warning count for: ${key}`);
      continue;
    }
    if (!trunk) continue;
    const trunkCount = Object.hasOwn(trunk, key) && isValidCount(trunk[key]) ? trunk[key] : 0;
    if (count <= trunkCount) continue;
    const code = newlyEnabled.size ? warningCodeOf(key) : null;
    if (code && newlyEnabled.has(code)) continue;
    faults.push(
      `${WARNINGS}  has a row the trunk's list does not have; repair the warning instead: ${key}`,
    );
  }
  return faults;
}

export function inflatedSeeds(listed, trunk, counts, newlyEnabled = new Set()) {
  if (!trunk || !newlyEnabled.size) return [];
  const faults = [];
  for (const [key, count] of Object.entries(listed)) {
    if (!isValidCount(count)) {
      faults.push(`${WARNINGS}  has an invalid warning count for: ${key}`);
      continue;
    }
    const trunkCount = Object.hasOwn(trunk, key) && isValidCount(trunk[key]) ? trunk[key] : 0;
    if (count <= trunkCount) continue;
    const code = warningCodeOf(key);
    if (!code || !newlyEnabled.has(code)) continue;
    const seen = Object.hasOwn(counts, key) ? counts[key] : 0;
    if (count > seen)
      faults.push(
        `${WARNINGS}  lists ${count} for newly enabled warning (${seen} seen); shrink to observed count: ${key}`,
      );
  }
  return faults;
}

// quirk: a script that moved takes its old warnings with it.
export const movedRows = (list, moves) =>
  !list || !moves.size
    ? list
    : Object.fromEntries(
        Object.entries(list).map(([key, count]) => {
          const file = key.slice(0, key.indexOf(": "));
          return [moves.has(file) ? moves.get(file) + key.slice(file.length) : key, count];
        }),
      );

function movedSince(root, base) {
  const moved = gitOptional(
    ["diff", "--name-status", "-M", "--diff-filter=R", base, "--", SKETCH],
    {
      cwd: root,
    },
  );
  const short = (file) => file.slice(SKETCH.length + 1);
  return new Map(
    (moved ?? "")
      .split("\n")
      .filter(Boolean)
      .map((line) => line.split("\t"))
      .map(([, from, to]) => [short(from), short(to)]),
  );
}

export function changedSettings(now, trunk) {
  const here = parseWarningSettings(now);
  const there = parseWarningSettings(trunk);
  const faults = [];
  if (here.hasNul && !there.hasNul) {
    faults.push(`${SKETCH}/project.godot  contains a raw NUL byte`);
  }
  for (const bad of here.misplaced)
    faults.push(`${SKETCH}/project.godot  places a warning setting outside [debug]: ${bad}`);
  for (const dup of new Set(here.duplicates)) {
    const label = OVERRIDE_KEY_RE.test(dup) ? dup : `gdscript/warnings/${dup}`;
    faults.push(`${SKETCH}/project.godot  repeats a warning setting: ${label}`);
  }
  const overrideKeys = [
    ...new Set([...here.overrides.keys(), ...there.overrides.keys()]),
  ].toSorted();
  for (const key of overrideKeys) {
    if (
      normalizeSettingValue(here.overrides.get(key)) !==
      normalizeSettingValue(there.overrides.get(key))
    ) {
      const detail = here.overrides.has(key) ? key : `without ${key}`;
      faults.push(`${SKETCH}/project.godot  changes project settings override: ${detail}`);
    }
  }
  const keys = [...new Set([...here.entries.keys(), ...there.entries.keys()])].toSorted();
  for (const subkey of keys) {
    const rawHere = here.entries.get(subkey);
    const rawThere = there.entries.get(subkey);
    if (subkey === "enable") {
      if (rawHere !== undefined && rawHere !== "true" && rawHere !== "false") {
        faults.push(
          `${SKETCH}/project.godot  has invalid value for gdscript/warnings/enable: ${rawHere}`,
        );
        continue;
      }
      const hereOn = rawHere !== "false";
      const thereOn = rawThere !== "false";
      if (thereOn && !hereOn)
        faults.push(
          `${SKETCH}/project.godot  turns engine warnings off: gdscript/warnings/enable=false`,
        );
      continue;
    }
    if (Object.hasOwn(WARNING_DEFAULTS, subkey)) {
      if (rawHere !== undefined && !/^[012]$/.test(rawHere)) {
        faults.push(
          `${SKETCH}/project.godot  has invalid level for gdscript/warnings/${subkey}: ${rawHere}`,
        );
        continue;
      }
      const def = WARNING_DEFAULTS[subkey];
      const nowLevel = rawHere === undefined ? def : Number(rawHere);
      const baseLevel = rawThere !== undefined && /^[012]$/.test(rawThere) ? Number(rawThere) : def;
      if (nowLevel < baseLevel) {
        const how = rawHere === undefined ? `, removed` : "";
        faults.push(
          `${SKETCH}/project.godot  weakens engine warning gdscript/warnings/${subkey} (${baseLevel} -> ${nowLevel}${how})`,
        );
      }
      continue;
    }
    if (normalizeSettingValue(rawHere) !== normalizeSettingValue(rawThere)) {
      const detail =
        rawHere === undefined
          ? `without gdscript/warnings/${subkey}`
          : `gdscript/warnings/${subkey}`;
      faults.push(`${SKETCH}/project.godot  changes what the engine warns about: ${detail}`);
    }
  }
  return faults;
}

export function overrideSettings(overrideNow, overrideTrunk = "") {
  const here = parseWarningSettings(overrideNow);
  const there = parseWarningSettings(overrideTrunk);
  const faults = [];
  if (here.hasNul && !there.hasNul) {
    faults.push(`${SKETCH}/override.cfg  contains a raw NUL byte`);
  }
  for (const bad of here.misplaced)
    faults.push(`${SKETCH}/override.cfg  places a warning setting outside [debug]: ${bad}`);
  for (const dup of new Set(here.duplicates)) {
    const label = OVERRIDE_KEY_RE.test(dup) ? dup : `gdscript/warnings/${dup}`;
    faults.push(`${SKETCH}/override.cfg  repeats a warning setting: ${label}`);
  }
  const warningKeys = [...new Set([...here.entries.keys(), ...there.entries.keys()])].toSorted();
  for (const subkey of warningKeys) {
    if (
      normalizeSettingValue(here.entries.get(subkey)) !==
      normalizeSettingValue(there.entries.get(subkey))
    ) {
      const detail = here.entries.has(subkey)
        ? `gdscript/warnings/${subkey}`
        : `without gdscript/warnings/${subkey}`;
      faults.push(`${SKETCH}/override.cfg  overrides engine warning setting: ${detail}`);
    }
  }
  const overrideKeys = [
    ...new Set([...here.overrides.keys(), ...there.overrides.keys()]),
  ].toSorted();
  for (const key of overrideKeys) {
    if (
      normalizeSettingValue(here.overrides.get(key)) !==
      normalizeSettingValue(there.overrides.get(key))
    ) {
      const detail = here.overrides.has(key) ? key : `without ${key}`;
      faults.push(`${SKETCH}/override.cfg  changes project settings override: ${detail}`);
    }
  }
  return faults;
}

export function binaryProjectFault(presentNow, presentTrunk = false) {
  return presentNow && !presentTrunk
    ? [`${SKETCH}/project.binary  overrides ${SKETCH}/project.godot and may not be added`]
    : [];
}

export function newlyEnabledWarnings(now, trunk) {
  if (changedSettings(now, trunk).length > 0) return new Set();
  const here = parseWarningSettings(now);
  const there = parseWarningSettings(trunk);
  if (here.entries.get("enable") === "false") return new Set();
  const thereOff = there.entries.get("enable") === "false";
  const enabled = new Set();
  for (const [subkey, def] of Object.entries(WARNING_DEFAULTS)) {
    const rawHere = here.entries.get(subkey);
    const rawThere = there.entries.get(subkey);
    const nowLevel = rawHere === undefined ? def : Number(rawHere);
    const baseLevel = thereOff
      ? 0
      : rawThere !== undefined && /^[012]$/.test(rawThere)
        ? Number(rawThere)
        : def;
    if (baseLevel === 0 && nowLevel === 1) enabled.add(subkey);
  }
  return enabled;
}

export function shrunk(listed, counts, newlyEnabled = new Set()) {
  const merged = new Map();
  for (const [key, count] of Object.entries(listed)) {
    const base = isValidCount(count) ? count : 0;
    const next = Math.min(base, Object.hasOwn(counts, key) ? counts[key] : 0);
    if (next > 0) merged.set(key, next);
  }
  if (newlyEnabled.size) {
    for (const [key, count] of Object.entries(counts)) {
      if (count <= 0) continue;
      const code = warningCodeOf(key);
      if (code && newlyEnabled.has(code)) merged.set(key, count);
    }
  }
  return Object.fromEntries([...merged].toSorted(([a], [b]) => (a < b ? -1 : 1)));
}

const uidOf = (file) => {
  const read = (name) => (existsSync(name) ? readFileSync(name, "utf8") : "");
  if (/\.(?:tscn|tres)$/.test(file)) return /^\[gd_\w+[^\]]*\buid="([^"]+)"/m.exec(read(file))?.[1];
  return read(`${file}.uid`).trim() || /^uid="([^"]+)"/m.exec(read(`${file}.import`))?.[1];
};

// quirk: the engine takes the path when a UID is wrong and may know a stale one from its cache, so both are read here.
export function brokenReferences(sketchDir, files) {
  const faults = [];
  const uids = new Map();
  const cachedUid = (file) => {
    if (!uids.has(file)) uids.set(file, uidOf(file));
    return uids.get(file);
  };
  for (const rel of files) {
    const text = readFileSync(path.join(sketchDir, rel), "utf8");
    for (const [line] of text.matchAll(/^\[ext_resource .*\]$/gm)) {
      const target = /\bpath="res:\/\/([^"]+)"/.exec(line)?.[1];
      const uid = /\buid="([^"]+)"/.exec(line)?.[1];
      if (!target) continue;
      const file = path.join(sketchDir, target);
      if (!uids.has(file) && !existsSync(file))
        faults.push(`${SKETCH}/${rel}  names res://${target}, which is not there`);
      else if (uid) {
        const actual = cachedUid(file);
        if (actual && uid !== actual)
          faults.push(`${SKETCH}/${rel}  names ${uid} for res://${target}, whose UID is ${actual}`);
      }
    }
  }
  return faults;
}

const isSource = (rel) => rel.startsWith("src/");

// quirk: Longest first, so that a computer with few cores ends them close together. `asked` are the scripts outside src/
// quirk: that a quick run reads; a full run reads all of them.
export function planParts(work, { scripts, scenes, asked, alone = [], full }) {
  const list = (name, files) => {
    const file = path.join(work, `${name}.txt`);
    writeFileSync(file, files.map((rel) => `res://${rel}`).join("\n"));
    return file;
  };
  const part = (name, args, reads = false) => ({
    name,
    reads,
    args: ["--fixed-fps", String(FPS), "-d", "--ignore-error-breaks", "-s", PLAYER].concat([
      "--",
      "--table=park",
      ...args,
    ]),
  });
  const source = `--scripts=${list("source", scripts.filter(isSource))}`;
  const others = full ? scripts.filter((rel) => !isSource(rel)) : asked;
  const shards = Math.max(1, Math.ceil(others.length / SCRIPTS_IN_ONE));
  const reading = Array.from({ length: shards }, (_, shard) => {
    const name = full ? `tests-${shard + 1}` : `changed-${shard + 1}`;
    const own = others.filter((_rel, at) => at % shards === shard);
    const files = shard ? [] : [`--files=${list("scenes", scenes)}`];
    return part(name, [`--scripts=${list(name, own)}`, ...files], true);
  });
  const places = part("places", [source, "--screens", `--stages=${OTHER_PARKS.join(",")}`]);
  const isolated = alone.map((rel, at) =>
    part(`alone-${at + 1}`, [`--scripts=${list(`alone-${at + 1}`, [rel])}`], true),
  );
  return [
    part("game", [source, ...(full ? [`--fight=${FIGHT_S}`] : [])]),
    ...(full ? [places] : []),
    ...reading,
    ...isolated,
  ];
}

const LISTENS = [
  /\b(\w+)\.connect\s*\(/g,
  /\bconnect\s*\(\s*&?"(\w+)"/g,
  /\bawait\s+(?:[\w.()]+\.)?(\w+)\s*$/gm,
];
const withoutComments = (text) =>
  text.replace(/("(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*')|#.*$/gm, (_all, quoted) => quoted ?? "");
const listened = (code) => {
  if (!code.includes("connect") && !code.includes("await")) return new Set();
  const clean = code.includes("#") ? withoutComments(code) : code;
  const found = new Set();
  for (const how of LISTENS) for (const [, name] of clean.matchAll(how)) found.add(name);
  return found;
};

// quirk: a signal that lost its last listener is no error to the engine, the thing it announces just stops happening.
// quirk: Told by name only: two signals of one name count as one.
export function lostListeners(texts, earlier) {
  const before = new Set(earlier.flatMap(([, text]) => [...listened(text)]));
  if (!before.size) return [];
  const source = [...texts].filter(([rel]) => isSource(rel));
  const now = new Set(source.flatMap(([, text]) => [...listened(text)]));
  return source.flatMap(([rel, text]) =>
    [...text.matchAll(/^signal\s+(\w+)/gm)]
      .filter(([, name]) => before.has(name) && !now.has(name))
      .map(
        ([, name]) =>
          `${SKETCH}/${rel}  the signal ${name} is still there, but the last script that listened to it no longer does`,
      ),
  );
}

// quirk: What this work did since the trunk, which was itself played whole when it was pushed: the scripts outside src/ that
// quirk: differ and those that use a name whose declaration differs, and the signals that lost their listener.
export function workSince(root, sketchDir, base, { full = false } = {}) {
  const changed = changedSinceBase(root, base, SKETCH)
    .filter((file) => file.endsWith(".gd"))
    .map((file) => file.slice(SKETCH.length + 1));
  if (!changed.length) return { asked: [], lost: [], alone: [] };
  if (full) {
    const changedSource = changed.filter(isSource);
    const earlier = changedSource.length ? textsAt(root, base, changedSource, SKETCH) : [];
    const texts = new Map(
      listScripts(sketchDir).map((rel) => [rel, readFileSync(path.join(sketchDir, rel), "utf8")]),
    );
    return {
      asked: [],
      lost: earlier.length ? lostListeners(texts, earlier) : [],
      alone: loadedAlone(texts, changed),
    };
  }
  const { first, users, texts } = scriptsToLoad(sketchDir, changed);
  const earlier = textsAt(root, base, changed, SKETCH);
  return {
    asked: [...first, ...atRisk(users, texts, earlier)].filter((rel) => !isSource(rel)),
    lost: lostListeners(
      texts,
      earlier.filter(([rel]) => isSource(rel)),
    ),
    alone: loadedAlone(texts, changed),
  };
}

export const allocator = (env = process.env, platform = process.platform, exists = existsSync) => {
  const found = platform === "linux" && !env.LD_PRELOAD && ALLOCATORS.find((file) => exists(file));
  return found ? { LD_PRELOAD: found } : {};
};

const playing = new Set();

// quirk: a game whose check was stopped would play on by itself, with nobody left to end it.
function stopWith(work) {
  for (const signal of ["SIGINT", "SIGTERM", "SIGHUP"])
    process.once(signal, () => {
      for (const child of playing) child.kill("SIGKILL");
      rmSync(work, { recursive: true, force: true });
      process.exit(BROKEN);
    });
}

function runPart(part, { work, folder, sketchDir, engine, limitS }) {
  const logFile = path.join(work, `${part.name}.log`);
  const out = openSync(logFile, "w");
  const started = performance.now();
  return new Promise((resolve) => {
    const child = spawn(
      engine.binary,
      ["--headless", "--audio-driver", "Dummy", "--path", sketchDir, ...part.args],
      {
        stdio: ["ignore", out, out],
        env: godotStateEnv(path.join(work, `state-${part.name}`), {
          baseEnv: { ...process.env, ...engine.env, ...allocator() },
        }),
      },
    );
    closeSync(out);
    playing.add(child);
    let timedOut = 0;
    let erred = false;
    let read = 0;
    let doneScripts = false;
    let carry = "";
    const decoder = new StringDecoder("utf8");
    const stop = setTimeout(() => {
      timedOut = limitS;
      child.kill("SIGKILL");
    }, limitS * 1000);
    // quirk: a script error ends the function it is in, so a game would wait for its end until the time is up. While the
    // quirk: scripts are still being read there is no game, and all their errors are wanted.
    const watch = setInterval(() => {
      const size = statSync(logFile).size;
      if (erred || size <= read) return;
      const fd = openSync(logFile, "r");
      let chunk;
      try {
        const buf = Buffer.allocUnsafe(size - read);
        const got = readSync(fd, buf, 0, buf.length, read);
        read += got;
        chunk = carry + decoder.write(buf.subarray(0, got));
      } finally {
        closeSync(fd);
      }
      const lastNl = chunk.lastIndexOf("\n");
      carry = lastNl >= 0 ? chunk.slice(lastNl + 1) : chunk;
      const complete = lastNl >= 0 ? chunk.slice(0, lastNl + 1) : "";
      if (!doneScripts) {
        const after = complete.split(/^READY done: scripts$/m);
        if (after.length < 2) return;
        doneScripts = true;
        if (!/^(?:SCRIPT ERROR|USER SCRIPT ERROR)\b/m.test(after.slice(1).join("\n"))) return;
      } else if (!/^(?:SCRIPT ERROR|USER SCRIPT ERROR)\b/m.test(complete)) {
        return;
      }
      erred = true;
      setTimeout(() => child.kill("SIGKILL"), GRACE_MS).unref();
    }, 250);
    const done = (code, signal) => {
      playing.delete(child);
      clearTimeout(stop);
      clearInterval(watch);
      const log = readFileSync(logFile, "utf8");
      if (folder) writeFileSync(path.join(folder, `${part.name}.log`), log);
      const course = part.name === "game" ? / course (\w+)$/m.exec(log)?.[1] : undefined;
      const fight = part.name === "game" ? /^READY fight .*$/m.exec(log)?.[0] : undefined;
      const seconds = (performance.now() - started) / 1000;
      resolve({ ...judge({ part, log, code, signal, timedOut }), course, fight, seconds });
    };
    child.on("error", (error) => {
      writeFileSync(logFile, `${error.message}\n`);
      done(error.code, null);
    });
    child.on("exit", done);
  });
}

export function widthFor({ cores, free, parts, platform = process.platform }) {
  // quirk: macOS counts only unused pages as free, so there the whole memory is the measure.
  const room = platform === "linux" ? free : os.totalmem() * 0.6;
  return Math.max(1, Math.min(parts, cores, Math.floor(room / (PART_GB * GB))));
}

async function runParts(parts, width, options) {
  const waiting = [...parts];
  const results = [];
  const lane = async () => {
    while (waiting.length) results.push(await runPart(waiting.shift(), options));
  };
  await Promise.all(Array.from({ length: width }, lane));
  return results;
}

// quirk: a stamp speaks for a commit. With uncommitted edits the import is good as long as nothing it reads has changed:
// quirk: of a script only its class lines, of every other file all of it.
export function importDigest(root, rows = rowsNow(root)) {
  const lines = rows
    .filter(({ file }) => file.startsWith(SKETCH))
    .map(({ oid, file }) => {
      if (!file.endsWith(".gd")) return `${oid} ${file}`;
      const text = readFileSync(path.join(root, file), "utf8");
      return `${(text.match(/^\s*(?:@tool|@abstract|@icon|class_name|extends)\b.*$/gm) ?? []).join("|")} ${file}`;
    });
  return lines.toSorted().join("\n");
}

function bringImportUpToDate(root) {
  const kept = path.join(root, SKETCH, ".godot", "scrapkeep-ready-import.txt");
  if (checkImportStamp(root, SKETCH, { restoreSidecars: true }).ok) return null;
  if (existsSync(kept)) {
    const rows = rowsNow(root);
    if (readFileSync(kept, "utf8") === importDigest(root, rows)) return { rows };
  }
  const from = performance.now();
  if (!existsSync(path.join(root, SKETCH, ".godot", "imported")))
    console.log(
      "ready: the first import of this checkout; on four cores it takes about 20 minutes",
    );
  const ran = spawnSync(process.execPath, [path.join(root, "scripts/import-stamp.mjs"), "import"], {
    cwd: root,
    encoding: "utf8",
    env: { ...process.env, CPUQ_HELD: process.env.CPUQ_HELD || "ready" },
  });
  if (ran.status !== 0) return { error: `${ran.stdout}${ran.stderr}`.trim().slice(-2000) };
  const rows = rowsNow(root);
  writeFileSync(kept, importDigest(root, rows));
  return { seconds: (performance.now() - from) / 1000, rows };
}

export function verdictOf(results, extra) {
  const faults = [
    ...extra.map((text) => ({ name: "files", text })),
    ...results.flatMap(({ name, faults: own }) => own.map((text) => ({ name, text }))),
  ];
  const broken = results.filter((result) => result.broken);
  if (faults.length) return { verdict: "red", faults, broken };
  return { verdict: broken.length ? "broken" : "pass", faults, broken };
}

// quirk: one broken script makes many others complain. The complaints that only follow from it come last.
const FOLLOWS =
  /Failed to compile depended|Could not (?:resolve|preload)|Failed to load script|does not compile$/;

function show({ verdict, faults, broken }, { seconds, width, partial, folder, full }) {
  const unique = [...new Map(faults.map((fault) => [fault.text, fault])).values()].toSorted(
    (a, b) => FOLLOWS.test(a.text) - FOLLOWS.test(b.text),
  );
  for (const { name, text } of unique.slice(0, 40)) console.error(`  [${name}] ${text}`);
  if (unique.length > 40) console.error(`  and ${unique.length - 40} more`);
  for (const { name, broken: why } of broken) console.error(`  [${name}] NO VERDICT: ${why}`);
  const took = `${seconds.toFixed(1)} s, ${width} games at once`;
  if (verdict === "pass")
    console.log(
      `ready: ${partial ? "these parts pass, which is NO pass for the work" : full ? "PASS, full" : "PASS, scripts and scenes; no fight was played"} (${took})`,
    );
  else if (verdict === "red")
    console.error(
      `ready: RED, ${unique.length} faults (${took}). The work is not done. Logs: ${folder}`,
    );
  else
    console.error(
      `ready: THE CHECK IS BROKEN and says nothing about the game (${took}). Logs: ${folder}\nStart it once more. If it stays broken, report that, with: npm run sketch:ready -- --unfinished "the check is broken: ..."`,
    );
}

// quirk: a full run finds what a quick one does not look at, so what it found red stays until another full run passes.
export function record(key, receipt, folder) {
  const was = Boolean(readReceipt(key, folder)?.fullRed);
  const fullRed = receipt.full && receipt.verdict !== "broken" ? receipt.verdict === "red" : was;
  writeReceipt(key, { ...receipt, ...(fullRed ? { fullRed } : {}) }, folder);
}

export async function main(
  argv,
  { root = REPO_ROOT, godot, receiptDir, quiet = quietFile() } = {},
) {
  const { values } = parseCliArgs(argv, {
    flags: ["help", "full", "again", "shrink"],
    values: ["only", "unfinished", "base"],
  });
  if (values.help) return console.log(HELP) ?? 0;
  const before = keyNow(root);
  const kept = readReceipt(before, receiptDir);
  if (values.unfinished) {
    if (kept?.verdict === "pass") return console.log("ready: these files have passed.") ?? 0;
    record(
      before,
      { verdict: "unfinished", why: values.unfinished, was: kept?.verdict },
      receiptDir,
    );
    console.log(`ready: NOT DONE, without a pass (${values.unfinished}). Say so in the report.`);
    return 0;
  }
  const writes = values.shrink;
  const full = Boolean(values.full || writes);
  if (
    kept?.verdict === "pass" &&
    (kept.full || !full) &&
    !values.again &&
    !values.only &&
    !writes
  ) {
    console.log(`ready: PASS, these files were played at ${kept.at}`);
    return 0;
  }
  const until = quietUntil(quiet);
  if (until) {
    console.error(
      `ready: NOT RUN, this computer is measuring until ${until.toTimeString().slice(0, 5)}.`,
    );
    return MEASURING;
  }
  await enterQueue({
    ...QUEUE_PLACE[full ? "full" : "quick"],
    kind: "headless",
    label: "ready",
  });

  const imported = bringImportUpToDate(root);
  if (imported?.error) {
    console.error(
      `${imported.error}\nready: THE CHECK IS BROKEN, the import did not end well. This says nothing about the game's scripts.`,
    );
    record(before, { verdict: "broken" }, receiptDir);
    return BROKEN;
  }
  if (imported?.seconds !== undefined)
    console.log(`ready: imported first (${imported.seconds.toFixed(1)} s)`);

  // quirk: an import writes missing .uid files, so what is played is named after it.
  const rows = imported?.rows ?? rowsNow(root);
  const key = keyOf(rows);
  const started = performance.now();
  const sketchDir = path.join(root, SKETCH);
  const files = rows.map(({ file }) => file);
  const inSketch = (ending) =>
    files
      .filter((file) => file.startsWith(`${SKETCH}/`) && ending.test(file))
      .map((file) => file.slice(SKETCH.length + 1));
  const scripts = listScripts(sketchDir);
  const scenes = inSketch(FILES_READ);
  const folder = path.join(root, "artifacts", "local", "ready-check");
  mkdirSync(folder, { recursive: true });
  const work = mkdtempSync(path.join(folder, "run-"));
  stopWith(work);
  const slower = slowdown(os.loadavg()[0], os.availableParallelism());
  const base = trunkBase(root, values.base);
  if (!base)
    throw new Error(
      "there is no trunk to compare with; git fetch origin t3/trunk, or name one with --base",
    );
  const { asked, lost, alone } = workSince(root, sketchDir, base, { full });
  let results;
  let width;
  try {
    const parts = planParts(work, { scripts, scenes, asked, alone, full }).filter(
      ({ name }) => !values.only || name.startsWith(values.only),
    );
    if (!parts.length) throw new Error(`no part begins with ${values.only}`);
    width = widthFor({
      cores: os.availableParallelism(),
      free: os.freemem(),
      parts: parts.length,
    });
    results = await runParts(parts, width, {
      work,
      folder,
      sketchDir,
      engine: testGodot(godot ?? resolveGodotBinary()),
      limitS: PART_S * slower * (width < parts.length ? 2 : 1),
    });
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
  const atTrunk = (file) => gitOptional(["show", `${base}:${file}`], { cwd: root });
  const moves = movedSince(root, base);
  const trunkList = movedRows(JSON.parse(atTrunk(WARNINGS) ?? "null"), moves);
  const mine = JSON.parse(readFileSync(path.join(root, WARNINGS), "utf8"));
  const written = writes ? movedRows(mine, moves) : mine;
  const projectNow = readFileSync(path.join(sketchDir, "project.godot"), "utf8");
  const projectTrunk = atTrunk(`${SKETCH}/project.godot`) ?? "";
  const overrideFile = path.join(sketchDir, "override.cfg");
  const overrideNow = existsSync(overrideFile) ? readFileSync(overrideFile, "utf8") : "";
  const overrideTrunk = atTrunk(`${SKETCH}/override.cfg`) ?? "";
  const binaryNow = existsSync(path.join(sketchDir, "project.binary"));
  const binaryTrunk = atTrunk(`${SKETCH}/project.binary`) !== null;
  const settings = [
    ...changedSettings(projectNow, projectTrunk),
    ...overrideSettings(overrideNow, overrideTrunk),
    ...binaryProjectFault(binaryNow, binaryTrunk),
  ];
  const enabled = settings.length ? new Set() : newlyEnabledWarnings(projectNow, projectTrunk);
  const listed = allowedWarnings(written, trunkList, enabled);
  if (
    !writes &&
    moves.size > 0 &&
    Object.keys(mine).some((row) => moves.has(row.slice(0, row.indexOf(": "))))
  )
    console.log(
      "  scripts with listed warnings moved: npm run sketch:ready -- --shrink moves their rows along",
    );
  const { fresh, counts, gone } = compareWarnings(
    results.flatMap(({ warnings }) => warnings),
    listed,
  );
  // quirk: against another commit than the trunk's the run may have left out what this work changed.
  const elsewhere = Boolean(values.base) && ![null, base].includes(trunkBase(root));
  const partial = Boolean(values.only) || elsewhere;
  const moved = movedRows(mine, moves);
  const extra = [
    ...brokenReferences(sketchDir, scenes),
    ...lost,
    ...settings,
    ...(writes ? [] : addedRows(moved, trunkList, enabled)),
    ...(writes || partial || !full ? [] : inflatedSeeds(moved, trunkList, counts, enabled)),
    ...(writes ? [] : fresh),
  ];
  // quirk: the same files give the same fight on the same computer. When they do not, something in it runs by the clock.
  const gameResult = results.find(({ name }) => name === "game");
  const course = gameResult?.course;
  const earlier = readReceipt(key, receiptDir)?.course;
  if (course && earlier && course !== earlier)
    extra.push(
      `the fight took another course (${course}) than before with these files (${earlier})`,
    );
  const outcome = verdictOf(results, extra);
  const seconds = (performance.now() - started) / 1000;
  for (const { name, seconds: own } of results) console.log(`  ${name} ${own.toFixed(1)} s`);
  const fight = gameResult?.fight;
  if (fight) console.log(`  ${fight.slice(6)}`);
  const without = [...new Set(results.flatMap((result) => result.without))];
  if (without.length)
    console.log(
      `  played without ${without.join(", ")}: this computer's C library is too old for it`,
    );
  if (writes) {
    if (partial || outcome.verdict !== "pass") {
      show(outcome, { seconds, width, partial, folder, full });
      console.error(
        "ready: the list of warnings stays as it is; it is written only from a whole, clean run.",
      );
      return outcome.verdict === "red" ? 1 : BROKEN;
    }
    writeJsonAtomic(
      path.join(root, WARNINGS),
      trunkList ? shrunk(listed, counts, enabled) : counts,
    );
    console.log(
      `ready: ${WARNINGS} written; the list is part of the check, so run it again for a pass.`,
    );
    return 0;
  }
  if (gone && !partial && full)
    console.log(
      `  ${gone} listed warnings are gone: npm run sketch:ready -- --shrink takes them out`,
    );
  if (keyNow(root) !== key) {
    console.error("ready: NO VERDICT, files changed while the check ran. Run it again.");
    return BROKEN;
  }
  if (!partial && !full && outcome.verdict === "pass" && readReceipt(key, receiptDir)?.fullRed) {
    console.error(
      "ready: RED still. A full run of these files was red: npm run sketch:ready -- --full",
    );
    return 1;
  }
  if (!partial) record(key, { verdict: outcome.verdict, full, seconds, course }, receiptDir);
  show(outcome, { seconds, width, partial, folder, full });
  const target = TARGET_S[full ? "full" : "quick"];
  if (outcome.verdict === "pass" && seconds > target)
    console.log(`  over the ${target} s it should take`);
  return { pass: 0, red: 1, broken: BROKEN }[outcome.verdict];
}

// quirk: GitHub asks the commit messages for these lines after minutes of waiting; here it is a reminder, never a red.
function remindOfMissingLines(root) {
  const asked = spawnSync(process.execPath, ["scripts/prove-check.mjs", "--ask"], {
    cwd: root,
    encoding: "utf8",
  });
  if (asked.status === 1)
    console.log(
      `GitHub will refuse this until a commit message says more:\n${asked.stdout.trim()}`,
    );
}

if (isMain(import.meta.url)) {
  try {
    process.exitCode = await main(process.argv.slice(2));
    if (process.exitCode === 0 && !process.env.GITHUB_ACTIONS) remindOfMissingLines(REPO_ROOT);
  } catch (error) {
    console.error(`ready: THE CHECK IS BROKEN and says nothing about the game: ${error.message}`);
    process.exitCode = BROKEN;
  }
}
