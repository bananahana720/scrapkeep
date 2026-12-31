import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { isMainThread, parentPort, workerData } from "node:worker_threads";
import { VIRTUALS } from "./dead-code-check.mjs";
import { REPO_ROOT, isMain } from "./lib/cli.mjs";
import { gitOptional } from "./lib/git.mjs";
import { walkFiles } from "./lib/fs-walk.mjs";

export const UNUSED_LIST = "scripts/unused-names.json";
const READ_ELSEWHERE = ["tests", "tools", "data", "native", "addons/terrain_3d/src"];
const READ_EXTENSIONS = new Set(
  ".gd .tscn .tres .json .mjs .js .py .sh .gdshader .gdshaderinc .cfg .gdextension .cpp .h .yml".split(
    " ",
  ),
);
const SCENES = new Set([".tscn", ".tres"]);
// quirk: these name what is wrong with the game's code, so a name in them is no use of it.
const RECORDS = /(?:ready-warnings|baseline|timings|unused-names)[^/]*$/;
const DECLARED =
  /^(?:@\w+(?:\([^)\n]*\))?\s+)*(?:static\s+)?(func|var|const|signal|enum)\s+([A-Za-z_]\w*)/gm;
const BLOCK_END = /\n(?=[^\n\t )\]}#])/g;
const BEFORE_WRITE = /^[ \t]*(?:\w+\.)?$/;
const AFTER_WRITE = /[ \t]*(?:(?:[-+*/%]|\*\*)?=(?!=)|\.(?:clear|append|push_back|resize)(?=\())/y;
// quirk: a list or node taken from elsewhere is changed for somebody else, so only a list born here is just written.
const OWN_LIST =
  /(?::\s*(?:Array|Dictionary|Packed\w+Array)(?:\[[^\n]*\])?|=\s*(?:\[\]|\{\}|\w+\(\)))\s*(?:#.*)?$/;
const HAS_SETTER = /:\s*(?:set|get)\b/;
const PURE =
  /\b(?:clamp|clampf|clampi|min|minf|mini|max|maxf|maxi|abs|absf|lerp|lerpf|move_toward|floor|ceil|round|float|int|bool|String|Vector[23]i?|Color)\(/g;
const CALLS = /\w\s*\(/;
const ASKED = String.raw`(?:\bCallable\([^,()\n]+, |\b(?:call|callv|call_deferred|get|set|set_deferred|has_method|has_signal|emit_signal)\()`;
const NAME_PARTS = [
  { mark: '_" + ', part: new RegExp(`${ASKED}&?["'](\\w+_)["'] \\+`, "g"), start: true },
  { mark: "_%s", part: new RegExp(`${ASKED}&?["'](\\w+_)%s`, "g"), start: true },
  { mark: '+ "_', part: new RegExp(`${ASKED}[\\w.()]+ \\+ ["'](_\\w+)["']`, "g"), start: false },
  { mark: "%s_", part: new RegExp(`${ASKED}&?["']%s(_\\w+)["']`, "g"), start: false },
];
// quirk: a script that asks itself for a name it works out may mean any of its own.
const LITERAL = String.raw`\s*&?["'][^"'\n%]*["']\s*[,)]`;
const ASKS_ITSELF = {
  func: new RegExp(
    String.raw`(?:(?<![\w.]|func )(?:self\.)?call(?:v|_deferred)?\(|\bCallable\(self,)(?!${LITERAL})`,
    "g",
  ),
  var: new RegExp(
    String.raw`(?<![\w.]|func )(?:self\.)?[gs]et(?:_deferred)?\((?!\w+\):|${LITERAL})`,
    "g",
  ),
};
const KEPT = /#\s*quirk: unused: \S/;
const ENGINE_CALLS = new Set([
  ...VIRTUALS,
  "_get_configuration_warnings",
  "_iter_init",
  "_iter_next",
  "_iter_get",
  "_process_custom_fx",
  "_process_modification",
  "_process_modification_with_delta",
]);

const isGd = (file) => file.rel.endsWith(".gd");
const HASH = 35;
const DOUBLE = 34;
const SINGLE = 39;
const BACKSLASH = 92;
const NEWLINE = 10;
const OTHER = 0;
const WORD = 1;
const MARK = 2;
const KIND = new Uint8Array(256);
for (let c = 0; c < 256; c++) KIND[c] = /\w/.test(String.fromCharCode(c)) ? WORD : OTHER;
for (const c of [HASH, DOUBLE, SINGLE, BACKSLASH, NEWLINE]) KIND[c] = MARK;

const lineAt = (text, index) => text.slice(0, index).split("\n").length;

function hashOf(name) {
  let hash = 0;
  for (let i = 0; i < name.length; i++) hash = (Math.imul(hash, 31) + name.charCodeAt(i)) | 0;
  return hash;
}

function writeAt(text, start, end) {
  if (!" \t=+-*/%.".includes(text[end])) return null;
  AFTER_WRITE.lastIndex = end;
  const after = AFTER_WRITE.exec(text)?.[0];
  if (!after || !BEFORE_WRITE.test(text.slice(text.lastIndexOf("\n", start) + 1, start)))
    return null;
  return after.includes("=") ? "sets" : "changes";
}

function* builtNames(text) {
  for (const { mark, part, start } of NAME_PARTS) {
    for (let at = text.indexOf(mark); at >= 0; at = text.indexOf(mark, at + 1)) {
      const end = text.indexOf("\n", at);
      const line = text.slice(text.lastIndexOf("\n", at) + 1, end < 0 ? text.length : end);
      for (const match of line.matchAll(part)) yield { text: match[1], start };
    }
  }
}

class Uses {
  constructor(names) {
    this.ids = new Map();
    this.names = [...new Set(names)];
    this.names.forEach((name, id) => this.ids.set(name, id));
    this.slots = new Int32Array(4 << Math.ceil(Math.log2(this.ids.size + 1))).fill(-1);
    this.hashes = new Int32Array(this.ids.size);
    for (const [name, id] of this.ids) {
      this.hashes[id] = hashOf(name);
      let slot = this.hashes[id] & (this.slots.length - 1);
      while (this.slots[slot] >= 0) slot = (slot + 1) & (this.slots.length - 1);
      this.slots[slot] = id;
    }
    this.all = new Int32Array(this.ids.size);
    this.sets = new Int32Array(this.ids.size);
    this.changes = new Int32Array(this.ids.size);
  }

  idOf(hash, text, start, end) {
    let slot = hash & (this.slots.length - 1);
    for (; this.slots[slot] >= 0; slot = (slot + 1) & (this.slots.length - 1)) {
      const id = this.slots[slot];
      const name = this.names[id];
      if (this.hashes[id] === hash && name.length === end - start && text.startsWith(name, start))
        return id;
    }
    return -1;
  }

  add(text, { gd = false, from = 0, to = text.length, step = 1, seen = null } = {}) {
    const { slots } = this;
    const mask = slots.length - 1;
    let quote = 0;
    let triple = false;
    let i = from;
    while (i < to) {
      const c = text.charCodeAt(i);
      if (KIND[c] === OTHER) {
        i++;
        continue;
      }
      if (KIND[c] === WORD) {
        const start = i;
        let hash = c;
        for (i++; i < to; i++) {
          const w = text.charCodeAt(i);
          if (KIND[w] !== WORD) break;
          hash = (Math.imul(hash, 31) + w) | 0;
        }
        if (slots[hash & mask] < 0) continue;
        const id = this.idOf(hash, text, start, i);
        if (id < 0) continue;
        this.all[id] += step;
        const write = writeAt(text, start, i);
        if (write) this[write][id] += step;
        seen?.(id, start);
        continue;
      }
      i++;
      if (!gd) continue;
      if (quote) {
        if (c === BACKSLASH) i++;
        else if (c === NEWLINE && !triple) quote = 0;
        else if (c === quote && !triple) quote = 0;
        else if (c === quote && text.charCodeAt(i) === c && text.charCodeAt(i + 1) === c) {
          quote = 0;
          i += 2;
        }
      } else if (c === HASH) {
        const end = text.indexOf("\n", i);
        i = end < 0 ? to : end;
      } else if (c === DOUBLE || c === SINGLE) {
        quote = c;
        triple = text.charCodeAt(i) === c && text.charCodeAt(i + 1) === c;
        if (triple) i += 2;
      }
    }
  }

  addUsesOf(others) {
    for (const [name, id] of others.ids) {
      for (const kind of ["all", "sets", "changes"])
        this[kind][this.ids.get(name)] += others[kind][id];
    }
  }

  copy() {
    const copy = Object.assign(Object.create(Uses.prototype), this);
    for (const kind of ["all", "sets", "changes"]) copy[kind] = this[kind].slice();
    return copy;
  }
}

function blocksOf(file) {
  const { text } = file;
  const blocks = [];
  file.hasReason = text.includes("quirk: unused:");
  for (const match of text.matchAll(DECLARED)) {
    BLOCK_END.lastIndex = match.index + match[0].length;
    const end = BLOCK_END.exec(text)?.index ?? text.length;
    blocks.push({ file, kind: match[1], name: match[2], start: match.index, end, own: 0 });
  }
  return blocks;
}

function saysWhyItStays({ file, start }) {
  const { text } = file;
  if (!file.hasReason) return false;
  const lineEnd = text.indexOf("\n", start);
  if (KEPT.test(text.slice(start, lineEnd < 0 ? text.length : lineEnd))) return true;
  const above = text.slice(0, start).split("\n").slice(0, -1);
  while (/^[#@]/.test(above.at(-1) ?? "")) if (KEPT.test(above.pop())) return true;
  return false;
}

function asksItself({ file: { text }, kind }) {
  for (const { index } of text.matchAll(ASKS_ITSELF[kind]))
    if (!text.slice(text.lastIndexOf("\n", index) + 1, index).includes("#")) return true;
  return false;
}

function writtenIn({ file, start, end }) {
  const names = [];
  for (const line of file.text.slice(start, end).split("\n").slice(1)) {
    if (!line.trim() || line.trim()[0] === "#") continue;
    const name = /^[ \t]*(?:self\.)?([A-Za-z_]\w*)/.exec(line);
    const write = name && writeAt(line, name[0].length - name[1].length, name[0].length);
    if (!write) return [];
    const given = line.slice(name[0].length).replace(write === "changes" ? /^\.\w+\(/ : "", "");
    if (CALLS.test(given.replace(PURE, ""))) return [];
    names.push(name[1]);
  }
  return names;
}

function isNeverRead({ file, own, start, end }, uses, id) {
  if (uses.all[id] !== own + uses.sets[id] + uses.changes[id]) return false;
  const declared = file.text.slice(start, end);
  if (declared.includes("\n\t") || HAS_SETTER.test(declared)) return false;
  return uses.changes[id] === 0 || (uses.sets[id] === 0 && OWN_LIST.test(declared.split("\n")[0]));
}

function whyUnused(block, uses, unread) {
  const { kind, name, own } = block;
  const id = uses.ids.get(name);
  if (uses.all[id] <= own) return "nothing uses it";
  if (kind === "var" && isNeverRead(block, uses, id)) return "it is written and never read";
  if (kind === "func" && unread.size) {
    block.written ??= writtenIn(block);
    if (block.written.length && block.written.every((written) => unread.has(written)))
      return "it only writes what nothing reads";
  }
  return null;
}

function leads(blocks, uses, stays = () => false) {
  const found = new Map();
  const unread = new Set();
  let before;
  do {
    before = found.size;
    for (const block of blocks) {
      if (found.has(block)) continue;
      const why = whyUnused(block, uses, unread);
      if (!why || (block.stays ??= stays(block))) continue;
      found.set(block, why);
      if (block.kind === "var") unread.add(block.name);
      if (why === "nothing uses it")
        uses.add(block.file.text, { gd: true, from: block.start, to: block.end, step: -1 });
    }
  } while (found.size > before);
  return found;
}

export function findUnused({ srcFiles, otherFiles }) {
  const read = srcFiles.map((file) => ({ file, blocks: isGd(file) ? blocksOf(file) : [] }));
  const blocks = read.flatMap((entry) => entry.blocks);
  const uses = new Uses(blocks.map((block) => block.name));
  for (const { file, blocks: inFile } of read) {
    for (const block of inFile) block.id = uses.ids.get(block.name);
    let at = 0;
    uses.add(file.text, {
      gd: isGd(file),
      seen(id, start) {
        while (at < inFile.length && inFile[at].end <= start) at++;
        if (inFile[at]?.id === id && start >= inFile[at].start) inFile[at].own++;
      },
    });
  }
  const parts = srcFiles.filter(isGd).flatMap((file) => [...builtNames(file.text)]);
  const isBuilt = (name, known) =>
    known.some(({ text, start }) => (start ? name.startsWith(text) : name.endsWith(text)));
  const stays = (block) =>
    ENGINE_CALLS.has(block.name) ||
    isBuilt(block.name, parts) ||
    saysWhyItStays(block) ||
    (block.kind in ASKS_ITSELF && (block.file[`asks_${block.kind}`] ??= asksItself(block)));
  // quirk: a use elsewhere only ever takes a lead away, so the other files are read for these names alone.
  let maybe = [...leads(blocks, uses.copy(), stays).keys()];
  const elsewhere = new Uses(maybe.map((block) => block.name));
  const partsElsewhere = [];
  for (const file of otherFiles) {
    // quirk: a Python tool that opens no script cannot use a name of one, and most of them only build models.
    if (file.rel.endsWith(".py") && !file.text.includes(".gd")) continue;
    elsewhere.add(file.text, { gd: isGd(file) });
    if (isGd(file)) partsElsewhere.push(...builtNames(file.text));
  }
  maybe = maybe.filter((block) => !isBuilt(block.name, partsElsewhere));
  uses.addUsesOf(elsewhere);
  return [...leads(maybe, uses)].map(([block, why]) => ({
    rel: block.file.rel,
    name: block.name,
    line: lineAt(block.file.text, block.start),
    why,
  }));
}

export function addedByHand(listed, before) {
  const known = new Set(Object.values(before).flat());
  return Object.entries(listed).flatMap(([rel, names]) =>
    names
      .filter((name) => !known.has(name))
      .map((name) => ({
        rule: "L75",
        rel,
        line: 1,
        message: `${name} was put on ${UNUSED_LIST}, which may only shrink: take the name out of the game, or say in the line above it why it stays: # quirk: unused: <reason>`,
      })),
  );
}

export function unusedFindings(found, listed) {
  const listedIn = (rel, name) => (listed[rel] ?? []).includes(name);
  const now = new Set(found.map(({ rel, name }) => `${rel} ${name}`));
  return [
    ...found
      .filter(({ rel, name }) => !listedIn(rel, name))
      .map(({ rel, name, line, why }) => ({
        rule: "L75",
        rel,
        line,
        message: `${name}: ${why}. Take it out, or say in the line above why it stays: # quirk: unused: <reason>`,
      })),
    ...Object.entries(listed).flatMap(([rel, names]) =>
      names
        .filter((name) => !now.has(`${rel} ${name}`))
        .map((name) => ({
          rule: "BASELINE",
          rel,
          line: 1,
          message: `L75 ${name} is gone or used again: take it off ${UNUSED_LIST} (npm run sketch:lint -- --sync-baseline)`,
        })),
    ),
  ];
}

export function shrunkList(found, listed) {
  const now = new Set(found.map(({ rel, name }) => `${rel} ${name}`));
  return Object.fromEntries(
    Object.entries(listed)
      .map(([rel, names]) => [rel, names.filter((name) => now.has(`${rel} ${name}`))])
      .filter(([, names]) => names.length > 0),
  );
}

function* filesIn(directory, prefix, extensions = READ_EXTENSIONS) {
  for (const { rel, full } of walkFiles(directory, { extensions }))
    if (!RECORDS.test(rel)) yield { rel: `${prefix}/${rel}`, text: readFileSync(full, "latin1") };
}

function* readElsewhere(root, sketchDir) {
  for (const rel of ["project.godot", "main.tscn"])
    yield { rel, text: readFileSync(path.join(sketchDir, rel), "latin1") };
  yield* filesIn(path.join(sketchDir, "assets"), "assets", SCENES);
  for (const folder of READ_ELSEWHERE) yield* filesIn(path.join(sketchDir, folder), folder);
  yield* filesIn(path.join(root, "scripts"), "scripts");
}

export function unusedInSketch(root, sketchDir) {
  return findUnused({
    srcFiles: [...filesIn(path.join(sketchDir, "src"), "src")],
    otherFiles: readElsewhere(root, sketchDir),
  });
}

export function readUnusedList(root) {
  const file = path.join(root, UNUSED_LIST);
  return existsSync(file) ? JSON.parse(readFileSync(file, "utf8")) : {};
}

// quirk: GitHub's checkout has no trunk, but its merge commit has the trunk as its first parent.
export function listBefore(root) {
  const git = (...args) => gitOptional(args, { cwd: root });
  const base = git("merge-base", "HEAD", "origin/t3/trunk") ?? git("rev-parse", "HEAD^1");
  const text = base && git("show", `${base}:${UNUSED_LIST}`);
  return text ? JSON.parse(text) : null;
}

export const unusedPart = (root, sketchDir) => ({
  findings: [],
  unused: unusedInSketch(root, sketchDir),
  trunkList: listBefore(root),
});

export const partFindings = ({ unused, trunkList }, listed) => [
  ...unusedFindings(unused, listed),
  ...(trunkList ? addedByHand(listed, trunkList) : []),
];

if (!isMainThread && workerData?.lintPart === "unused") {
  const part = unusedPart(REPO_ROOT, path.join(REPO_ROOT, "sketches", workerData.sketch));
  // oxlint-disable-next-line unicorn/require-post-message-target-origin -- Node worker_threads MessagePort, not window.postMessage
  parentPort.postMessage(part);
} else if (isMain(import.meta.url)) {
  const sketch = "sketches/core-loop";
  const root = path.resolve(process.argv[2] ?? REPO_ROOT);
  const part = unusedPart(root, path.join(root, sketch));
  const found = partFindings(part, readUnusedList(root));
  for (const { rule, rel, line, message } of found)
    console.log(`${rule} ${sketch}/${rel}:${line} ${message}`);
  console.log(`unused-names ${found.length ? "fail" : "pass"}: ${found.length} findings`);
  process.exitCode = found.length ? 1 : 0;
}
