import { spawnSync } from "node:child_process";
import { writeFileSync } from "node:fs";
import { REPO_ROOT, isMain } from "./lib/cli.mjs";
import { gitExec, gitOptional } from "./lib/git.mjs";

const SRC = "sketches/core-loop/src/";
const TOOLS = "sketches/core-loop/tools/";
const WIDE_PARAMS = 6;
const WIDE_BOOLS = 3;
const GIANT_LINES = 1500;
const GIANT_GROWTH = 100;
const LEAK_FILES = 3;
const KEY_OWNERS = [`${SRC}core/event_kinds.gd`];
const CAT_FILE_MAX_BUFFER = 64 * 1024 * 1024;

const git = (...args) => gitExec(args, { trim: false, maxBuffer: 256 * 1024 * 1024 });

export function parseCatFileBatch(buf, keys) {
  const raw = Buffer.isBuffer(buf) ? buf : Buffer.from(buf);
  const out = new Map();
  let pos = 0;
  for (const key of keys) {
    if (pos >= raw.length) {
      throw new Error(`git cat-file --batch output ended early before "${key}"`);
    }
    const nl = raw.indexOf(0x0a, pos);
    if (nl === -1) {
      throw new Error(`git cat-file --batch missing header newline for "${key}"`);
    }
    const header = raw.subarray(pos, nl).toString("utf8");
    pos = nl + 1;
    if (header.endsWith(" missing")) {
      out.set(key, null);
      continue;
    }
    const parts = header.split(" ");
    if (parts.length !== 3 || !/^\d+$/.test(parts[2])) {
      throw new Error(`git cat-file --batch malformed header "${header}" for "${key}"`);
    }
    const sizeBytes = Number(parts[2]);
    if (pos + sizeBytes + 1 > raw.length || raw[pos + sizeBytes] !== 0x0a) {
      throw new Error(`git cat-file --batch truncated body for "${key}"`);
    }
    out.set(key, raw.subarray(pos, pos + sizeBytes).toString("utf8"));
    pos += sizeBytes + 1;
  }
  if (pos !== raw.length) {
    throw new Error(`git cat-file --batch trailing bytes: ${raw.length - pos}`);
  }
  return out;
}

export function readGitBlobs(
  ref,
  files,
  { cwd = REPO_ROOT, spawn = spawnSync, maxBuffer = CAT_FILE_MAX_BUFFER } = {},
) {
  if (files.length === 0) return new Map();
  const input = `${files.map((file) => `${ref}:${file}`).join("\n")}\n`;
  const ran = spawn("git", ["cat-file", "--batch"], {
    cwd,
    input,
    maxBuffer,
  });
  if (ran.error || ran.status !== 0) {
    const stderr = Buffer.isBuffer(ran.stderr)
      ? ran.stderr.toString("utf8")
      : String(ran.stderr ?? "");
    const detail = ran.error?.message || stderr.trim() || `exit ${ran.status}`;
    throw new Error(`git cat-file --batch failed: ${detail}`.trim());
  }
  return parseCatFileBatch(ran.stdout ?? Buffer.alloc(0), files);
}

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

function findKeyUsers(allSrc, read, unownedKeys) {
  const keySet = new Set(unownedKeys);
  const usersByKey = new Map(unownedKeys.map((key) => [key, []]));
  let minLen = Infinity;
  let maxLen = 0;
  for (const key of unownedKeys) {
    if (key.length < minLen) minLen = key.length;
    if (key.length > maxLen) maxLen = key.length;
  }
  for (const file of allSrc) {
    const text = read(file) ?? "";
    let i = text.indexOf('"');
    while (i !== -1) {
      const j = text.indexOf('"', i + 1);
      if (j === -1) break;
      const len = j - i - 1;
      if (len >= minLen && len <= maxLen) {
        const candidate = text.slice(i + 1, j);
        if (keySet.has(candidate)) {
          const users = usersByKey.get(candidate);
          if (users[users.length - 1] !== file) users.push(file);
        }
      }
      i = j;
    }
  }
  return usersByKey;
}

export function sweep({ base, read, diff, listSrc, linesAt, preload = null }) {
  const added = addedLines(diff);
  const findings = [];
  const add = (rule, file, item) => findings.push({ rule, path: file, ...item });
  const leaks = new Map();
  const addedSrc = [];
  for (const [file, lines] of added) {
    if (file.endsWith(".gd") && lines.length > 0 && file.startsWith(SRC)) addedSrc.push(file);
  }
  if (preload && addedSrc.length > 1) preload(addedSrc);
  const giantCandidates = [];
  for (const [file, lines] of added) {
    if (!file.endsWith(".gd") || lines.length === 0) continue;
    if (file.startsWith(TOOLS)) {
      reachIns(lines).forEach((item) => add("D2", file, item));
      continue;
    }
    if (!file.startsWith(SRC)) continue;
    const text = read(file);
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
    if (now >= GIANT_LINES) giantCandidates.push({ file, now });
  }
  if (giantCandidates.length > 0) {
    if (preload && giantCandidates.length > 1)
      preload(
        giantCandidates.map((c) => c.file),
        base,
      );
    for (const { file, now } of giantCandidates) {
      const before = linesAt(base, file);
      if (now - before >= GIANT_GROWTH)
        add("D5", file, {
          line: 1,
          message: `${before} -> ${now} lines; look for a module to split out`,
        });
    }
  }
  if (leaks.size > 0) {
    const owned = KEY_OWNERS.map((f) => read(f));
    const unowned = [...leaks].filter(([key]) => !owned.some((text) => text.includes(`"${key}"`)));
    if (unowned.length > 0) {
      const allSrc = listSrc();
      if (preload) preload(allSrc);
      const usersByKey = findKeyUsers(
        allSrc,
        read,
        unowned.map(([key]) => key),
      );
      for (const [key, origins] of unowned) {
        const users = usersByKey.get(key);
        if (users.length >= LEAK_FILES)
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
  const head = git("rev-parse", opt("--head") ?? "HEAD").trim();
  const base = git("rev-parse", opt("--base") ?? defaultBase(head)).trim();
  const caches = new Map();
  const cacheFor = (ref) => {
    if (!caches.has(ref)) caches.set(ref, new Map());
    return caches.get(ref);
  };
  const preload = (files, ref = head) => {
    const map = cacheFor(ref);
    const missing = [...new Set(files)].filter((file) => !map.has(file));
    if (missing.length === 0) return;
    for (const [file, content] of readGitBlobs(ref, missing)) map.set(file, content);
  };
  const read = (file) => {
    const map = cacheFor(head);
    if (!map.has(file)) {
      try {
        map.set(file, git("show", `${head}:${file}`));
      } catch {
        map.set(file, null);
      }
    }
    return map.get(file) ?? "";
  };
  const linesAt = (ref, file) => {
    const map = cacheFor(ref);
    if (map.has(file)) {
      const cached = map.get(file);
      return cached === null ? 0 : cached.replace(/\r?\n$/, "").split("\n").length;
    }
    const shown = gitOptional(["show", `${ref}:${file}`], {
      trim: false,
      maxBuffer: 256 * 1024 * 1024,
    });
    return shown === null ? 0 : shown.split("\n").length;
  };
  const listSrc = () =>
    git("ls-tree", "-r", "--name-only", head, SRC)
      .split("\n")
      .filter((f) => f.endsWith(".gd"));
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
