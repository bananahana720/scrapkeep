import { writeFileSync } from "node:fs";
import { isMain } from "./lib/cli.mjs";
import { gitCatFileBatch, gitExec } from "./lib/git.mjs";

const SRC = "sketches/core-loop/src/";
const TOOLS = "sketches/core-loop/tools/";
const WIDE_PARAMS = 6;
const WIDE_BOOLS = 3;
const GIANT_LINES = 1500;
const GIANT_GROWTH = 100;
const LEAK_FILES = 3;
const KEY_OWNERS = [`${SRC}core/event_kinds.gd`];

const git = (...args) => gitExec(args, { trim: false, maxBuffer: 256 * 1024 * 1024 });

const strip = (line) => line.replace(/#.*$/, "").trimEnd();

export function parseFuncs(text) {
  const lines = text.split("\n");
  const funcs = [];
  for (let i = 0; i < lines.length; i++) {
    const head = lines[i].match(/^(\s*)(?:static\s+)?func\s+(\w+)\s*\(/);
    if (!head) continue;
    const indent = head[1].length;
    let sig = lines[i];
    let j = i;
    while (!/\)\s*(->\s*[\w[\], .]+)?\s*:\s*(#.*)?$/.test(strip(sig)) && j + 1 < lines.length)
      sig += " " + lines[++j].trim();
    const inside = sig.slice(sig.indexOf("(") + 1, sig.lastIndexOf(")"));
    const params = splitTop(inside)
      .map((p) => p.trim())
      .filter(Boolean)
      .map((p) => {
        const name = p.match(/^(\w+)/)?.[1] ?? p;
        return { name, bool: /:\s*bool\b/.test(p) || /:?=\s*(true|false)\s*$/.test(p) };
      });
    const body = [];
    let k = j + 1;
    for (; k < lines.length; k++) {
      const raw = lines[k];
      if (raw.trim() === "" || raw.trim().startsWith("#")) continue;
      if (raw.match(/^(\s*)/)[1].length <= indent) break;
      body.push(strip(raw).trim());
    }
    funcs.push({ name: head[2], params, line: i + 1, body });
    i = j;
  }
  return funcs;
}

function splitTop(text) {
  const out = [];
  let depth = 0;
  let cur = "";
  let quote = null;
  for (const ch of text) {
    if (quote) {
      cur += ch;
      if (ch === quote) quote = null;
      continue;
    }
    if (ch === '"' || ch === "'") {
      quote = ch;
      cur += ch;
      continue;
    }
    if ("([{".includes(ch)) depth++;
    if (")]}".includes(ch)) depth--;
    if (ch === "," && depth === 0) {
      out.push(cur);
      cur = "";
      continue;
    }
    cur += ch;
  }
  if (cur.trim()) out.push(cur);
  return out;
}

export function passThroughs(funcs) {
  return funcs
    .filter((f) => {
      if (f.body.length !== 1 || f.name.startsWith("_")) return false;
      const call = f.body[0].match(/^(?:return\s+)?([\w.]+)\((.*)\)$/);
      if (!call || !call[1].includes(".")) return false;
      const args = splitTop(call[2])
        .map((a) => a.trim())
        .filter(Boolean);
      return args.length === f.params.length && args.every((a, n) => a === f.params[n].name);
    })
    .map((f) => ({
      line: f.line,
      message: `${f.name}() only forwards to ${f.body[0].replace(/^return\s+/, "")}`,
    }));
}

export function wideSignatures(funcs) {
  return funcs
    .filter(
      (f) => f.params.length >= WIDE_PARAMS || f.params.filter((p) => p.bool).length >= WIDE_BOOLS,
    )
    .map((f) => ({
      line: f.line,
      message: `${f.name}() takes ${f.params.length} params (${f.params.filter((p) => p.bool).length} bool)`,
    }));
}

const reachIn =
  /(?<![\w.])(?!super\._)(?:self\.)?(?!self\b)((?:_?[a-z]\w*\.)*_?[a-z]\w*)\.(_[a-z]\w*)\b|\.(?:get|set|call)\(\s*"(_[a-z]\w*)"/;

export function reachIns(lines) {
  const out = [];
  for (const [number, raw] of lines) {
    const code = strip(raw);
    const hit = code.match(reachIn);
    if (hit)
      out.push({
        line: number,
        message: `reaches into ${hit[1] ? `${hit[1]}.${hit[2]}` : hit[3]}`,
      });
  }
  return out;
}

export function stringKeys(lines) {
  const keys = new Set();
  for (const [, raw] of lines) {
    for (const m of strip(raw).matchAll(/"([a-z][a-z0-9]*(?:_[a-z0-9]+)+)"/g)) keys.add(m[1]);
  }
  return keys;
}

export function addedLines(diff) {
  const files = new Map();
  let file = null;
  let number = 0;
  for (const line of diff.split("\n")) {
    if (line.startsWith("+++ ")) {
      file = line.slice(4).replace(/^b\//, "");
      if (!files.has(file)) files.set(file, []);
      continue;
    }
    const hunk = line.match(/^@@ -\d+(?:,\d+)? \+(\d+)(?:,\d+)? @@/);
    if (hunk) {
      number = Number(hunk[1]);
      continue;
    }
    if (file && line.startsWith("+")) files.get(file).push([number++, line.slice(1)]);
  }
  return files;
}

function defaultBase(head) {
  const parents = git("rev-list", "--parents", "-n", "1", head).trim().split(" ");
  if (parents.length < 3)
    throw new Error(`${head} is not a merge; pass --base <last promoted main>`);
  return parents[1];
}

export function blobLineCount(text) {
  return text === null ? 0 : text.replace(/\r?\n$/, "").split("\n").length;
}

export function quotedKeysIn(text, keys, minLen = 0, maxLen = Infinity) {
  const found = new Set();
  if (keys.size === 0) return found;
  let quote = text.indexOf('"');
  while (quote !== -1) {
    const next = text.indexOf('"', quote + 1);
    if (next === -1) break;
    const len = next - quote - 1;
    if (len >= minLen && len <= maxLen) {
      const candidate = text.slice(quote + 1, next);
      if (keys.has(candidate)) {
        found.add(candidate);
        if (found.size === keys.size) break;
      }
    }
    quote = next;
  }
  return found;
}

function keyLengthBounds(keys) {
  let minLen = Infinity;
  let maxLen = 0;
  for (const key of keys) {
    if (key.length < minLen) minLen = key.length;
    if (key.length > maxLen) maxLen = key.length;
  }
  return { minLen, maxLen };
}

export function sweep({ base, head, read, diff, listSrc, linesAt, preload }) {
  const added = addedLines(diff);
  const findings = [];
  const add = (rule, file, item) => findings.push({ rule, path: file, ...item });
  const leaks = new Map();
  const changedSrc = [];
  for (const [file, lines] of added) {
    if (file.endsWith(".gd") && lines.length > 0 && file.startsWith(SRC)) {
      changedSrc.push(file);
    }
  }
  if (changedSrc.length > 0) {
    preload?.(head, [...new Set([...changedSrc, ...KEY_OWNERS])]);
  }
  const changedTexts = new Map();
  const giantFiles = [];
  for (const file of changedSrc) {
    const text = read(file);
    changedTexts.set(file, text);
    if (text.split("\n").length >= GIANT_LINES) giantFiles.push(file);
  }
  if (giantFiles.length > 0) {
    preload?.(base, giantFiles);
  }
  for (const [file, lines] of added) {
    if (!file.endsWith(".gd") || lines.length === 0) continue;
    if (file.startsWith(TOOLS)) {
      reachIns(lines).forEach((item) => add("D2", file, item));
      continue;
    }
    if (!file.startsWith(SRC)) continue;
    const text = changedTexts.get(file);
    const changed = new Set(lines.map(([n]) => n));
    const funcs = parseFuncs(text).filter((f) => changed.has(f.line));
    passThroughs(funcs).forEach((item) => add("D1", file, item));
    reachIns(lines).forEach((item) => add("D2", file, item));
    wideSignatures(funcs).forEach((item) => add("D3", file, item));
    for (const key of stringKeys(lines)) {
      if (!leaks.has(key)) leaks.set(key, new Set());
      leaks.get(key).add(file);
    }
    const now = text.split("\n").length;
    if (now >= GIANT_LINES) {
      const before = linesAt(base, file);
      if (now - before >= GIANT_GROWTH)
        add("D5", file, {
          line: 1,
          message: `${before} -> ${now} lines; look for a module to split out`,
        });
    }
  }
  if (leaks.size > 0) {
    const allLeakKeys = new Set(leaks.keys());
    const leakBounds = keyLengthBounds(allLeakKeys);
    const ownedKeys = new Set();
    for (const ownerFile of KEY_OWNERS) {
      const ownerText = changedTexts.get(ownerFile) ?? read(ownerFile);
      for (const key of quotedKeysIn(
        ownerText,
        allLeakKeys,
        leakBounds.minLen,
        leakBounds.maxLen,
      )) {
        ownedKeys.add(key);
      }
    }
    const unownedKeys = new Set();
    for (const key of leaks.keys()) {
      if (!ownedKeys.has(key)) unownedKeys.add(key);
    }
    if (unownedKeys.size > 0) {
      const allSrc = listSrc();
      preload?.(head, allSrc);
      const unownedBounds = keyLengthBounds(unownedKeys);
      const usersByKey = new Map([...unownedKeys].map((key) => [key, []]));
      for (const file of allSrc) {
        const text = changedTexts.get(file) ?? read(file);
        for (const key of quotedKeysIn(
          text,
          unownedKeys,
          unownedBounds.minLen,
          unownedBounds.maxLen,
        )) {
          usersByKey.get(key).push(file);
        }
      }
      for (const [key, origins] of leaks) {
        const users = usersByKey.get(key);
        if (!users || users.length < LEAK_FILES) continue;
        add("D4", [...origins][0], {
          line: 0,
          message: `"${key}" is spelled in ${users.length} src files: ${users
            .map((u) => u.slice(SRC.length))
            .slice(0, 6)
            .join(", ")}${users.length > 6 ? ", ..." : ""}`,
        });
      }
    }
  }
  return findings;
}

export function report({ base, head, findings }) {
  const names = {
    D1: "Pass-through wrappers",
    D2: "Private reach-ins",
    D3: "Wide signatures",
    D4: "String keys spelled in 3+ files",
    D5: "Giant files still growing",
  };
  const out = [
    `# Deep-modules sweep ${base.slice(0, 8)}..${head.slice(0, 8)}`,
    "",
    `${findings.length} candidates. Each is a lead for a reader, not a defect; triage with project-guide/handoff/DEEP-SWEEP.md.`,
    "",
  ];
  for (const rule of Object.keys(names)) {
    const rows = findings.filter((f) => f.rule === rule);
    out.push(`## ${rule} ${names[rule]} (${rows.length})`, "");
    rows.forEach((f) => out.push(`- ${f.path}${f.line ? `:${f.line}` : ""} ${f.message}`));
    if (rows.length) out.push("");
  }
  return out.join("\n").trimEnd() + "\n";
}

function main(argv) {
  const opt = (name) => {
    const i = argv.indexOf(name);
    return i >= 0 ? argv[i + 1] : undefined;
  };
  const headArg = opt("--head") ?? "HEAD";
  const baseArg = opt("--base");
  let head;
  let base;
  if (baseArg) {
    [head, base] = git("rev-parse", headArg, baseArg).trim().split("\n");
  } else {
    head = git("rev-parse", headArg).trim();
    base = git("rev-parse", defaultBase(head)).trim();
  }
  const headOids = new Map();
  const blobCache = new Map();
  const preload = (ref, files) => {
    const fileToSpec = [];
    const specs = [];
    for (const file of files) {
      const cacheKey = `${ref}:${file}`;
      if (blobCache.has(cacheKey)) continue;
      const spec = ref === head && headOids.has(file) ? headOids.get(file) : cacheKey;
      fileToSpec.push([cacheKey, spec]);
      specs.push(spec);
    }
    if (specs.length === 0) return;
    const batch = gitCatFileBatch(specs);
    for (const [cacheKey, spec] of fileToSpec) {
      blobCache.set(cacheKey, batch.get(spec) ?? null);
    }
  };
  const fetchBlob = (ref, file) => {
    const cacheKey = `${ref}:${file}`;
    if (!blobCache.has(cacheKey)) {
      const spec = ref === head && headOids.has(file) ? headOids.get(file) : cacheKey;
      const batch = gitCatFileBatch([spec]);
      blobCache.set(cacheKey, batch.get(spec) ?? null);
    }
    return blobCache.get(cacheKey);
  };
  const read = (file) => fetchBlob(head, file) ?? "";
  const linesAt = (ref, file) => blobLineCount(fetchBlob(ref, file));
  const listSrc = () => {
    const out = [];
    for (const line of git("ls-tree", "-r", head, SRC).split("\n")) {
      if (!line) continue;
      const tab = line.indexOf("\t");
      if (tab === -1) continue;
      const file = line.slice(tab + 1);
      if (!file.endsWith(".gd")) continue;
      const parts = line.slice(0, tab).split(" ");
      if (parts[1] === "blob" && parts[2]) headOids.set(file, parts[2]);
      out.push(file);
    }
    return out;
  };
  const diff = git("diff", "--unified=0", "--no-color", base, head, "--", SRC, TOOLS);
  const text = report({
    base,
    head,
    findings: sweep({ base, head, read, diff, listSrc, linesAt, preload }),
  });
  const out = opt("--out");
  if (out) writeFileSync(out, text);
  else process.stdout.write(text);
}

if (isMain(import.meta.url)) main(process.argv.slice(2));
