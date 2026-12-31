import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { VIRTUALS } from "./dead-code-check.mjs";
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
const AFTER_WRITE = /[ \t]*(?:(?:[-+*/%]|\*\*)?=(?!=)|\.(?:clear|append|push_back|resize)\()/y;
const KEPT = /#\s*quirk: unused: \S/;
const ENGINE_CALLS = new Set([
  ...VIRTUALS,
  "_get_configuration_warnings",
  "_process_modification",
  "_process_modification_with_delta",
]);

const isGd = (file) => file.rel.endsWith(".gd");
const HASH = 35;
const DOUBLE = 34;
const SINGLE = 39;
const BACKSLASH = 92;
const NEWLINE = 10;
const IN_WORD = new Uint8Array(256);
for (let c = 0; c < 256; c++) IN_WORD[c] = /\w/.test(String.fromCharCode(c)) ? 1 : 0;

const lineAt = (text, index) => text.slice(0, index).split("\n").length;

function hashOf(name) {
  let hash = 0;
  for (let i = 0; i < name.length; i++) hash = (Math.imul(hash, 31) + name.charCodeAt(i)) | 0;
  return hash;
}

function isWrite(text, start, end) {
  AFTER_WRITE.lastIndex = end;
  if (!AFTER_WRITE.test(text)) return false;
  return BEFORE_WRITE.test(text.slice(text.lastIndexOf("\n", start) + 1, start));
}

class Uses {
  constructor(names) {
    this.ids = new Map();
    this.names = [...new Set(names)];
    this.names.forEach((name, id) => this.ids.set(name, id));
    this.slots = new Int32Array(1 << 18).fill(-1);
    this.hashes = new Int32Array(this.ids.size);
    for (const [name, id] of this.ids) {
      this.hashes[id] = hashOf(name);
      let slot = this.hashes[id] & (this.slots.length - 1);
      while (this.slots[slot] >= 0) slot = (slot + 1) & (this.slots.length - 1);
      this.slots[slot] = id;
    }
    this.all = new Int32Array(this.ids.size);
    this.writes = new Int32Array(this.ids.size);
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
    let quote = 0;
    let triple = false;
    let i = from;
    while (i < to) {
      const c = text.charCodeAt(i);
      if (IN_WORD[c]) {
        const start = i;
        let hash = 0;
        for (let w = c; i < to && IN_WORD[w]; w = text.charCodeAt(++i))
          hash = (Math.imul(hash, 31) + w) | 0;
        const id = this.idOf(hash, text, start, i);
        if (id < 0) continue;
        this.all[id] += step;
        if (isWrite(text, start, i)) this.writes[id] += step;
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
      this.all[this.ids.get(name)] += others.all[id];
      this.writes[this.ids.get(name)] += others.writes[id];
    }
  }

  copy() {
    const copy = Object.assign(Object.create(Uses.prototype), this);
    copy.all = this.all.slice();
    copy.writes = this.writes.slice();
    return copy;
  }
}

function blocksOf(file) {
  const { text } = file;
  const blocks = [];
  for (const match of text.matchAll(DECLARED)) {
    BLOCK_END.lastIndex = match.index + match[0].length;
    const end = BLOCK_END.exec(text)?.index ?? text.length;
    blocks.push({ file, kind: match[1], name: match[2], start: match.index, end, own: 0 });
  }
  return blocks;
}

function saysWhyItStays({ file: { text }, start }) {
  const above = text.lastIndexOf("\n", start - 2) + 1;
  const lineEnd = text.indexOf("\n", start);
  const near = text.slice(above, lineEnd < 0 ? text.length : lineEnd);
  if (!KEPT.test(near)) return false;
  return near[0] === "#" || KEPT.test(near.slice(start - above));
}

function writtenIn({ file, start, end }) {
  const names = [];
  for (const line of file.text.slice(start, end).split("\n").slice(1)) {
    if (!line.trim() || line.trim()[0] === "#") continue;
    const name = /^[ \t]*(?:\w+\.)?([A-Za-z_]\w*)/.exec(line);
    if (!name || !isWrite(line, name[0].length - name[1].length, name[0].length)) return [];
    names.push(name[1]);
  }
  return names;
}

function whyUnused(block, uses, unread) {
  const { file, kind, name, own, start, end } = block;
  const id = uses.ids.get(name);
  if (uses.all[id] <= own) return "nothing uses it";
  if (kind === "var" && uses.all[id] === own + uses.writes[id])
    if (!file.text.slice(start, end).includes("\n\t")) return "it is written and never read";
  if (kind === "func" && unread.size) {
    block.written ??= writtenIn(block);
    if (block.written.length && block.written.every((written) => unread.has(written)))
      return "it only writes what nothing reads";
  }
  return null;
}

function leads(blocks, uses) {
  const found = new Map();
  const unread = new Set();
  let before;
  do {
    before = found.size;
    for (const block of blocks) {
      if (found.has(block)) continue;
      const why = whyUnused(block, uses, unread);
      if (!why) continue;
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
  const open = blocks.filter((block) => !ENGINE_CALLS.has(block.name) && !saysWhyItStays(block));
  // quirk: a use elsewhere only ever takes a lead away, so the other files are read for these names alone.
  const maybe = [...leads(open, uses.copy()).keys()];
  const elsewhere = new Uses(maybe.map((block) => block.name));
  for (const file of otherFiles) elsewhere.add(file.text, { gd: isGd(file) });
  uses.addUsesOf(elsewhere);
  return [...leads(maybe, uses)].map(([block, why]) => ({
    rel: block.file.rel,
    name: block.name,
    line: lineAt(block.file.text, block.start),
    why,
  }));
}

export function unusedFindings(found, listed) {
  const listedIn = (rel, name) => (listed[rel] ?? []).includes(name);
  const now = new Set(found.map(({ rel, name }) => `${rel} ${name}`));
  return [
    ...found
      .filter(({ rel, name }) => !listedIn(rel, name))
      .map(({ rel, name, line, why }) => ({
        rule: "L74",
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
          message: `L74 ${name} is gone or used again: take it off ${UNUSED_LIST} (npm run sketch:lint -- --sync-baseline)`,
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
  yield {
    rel: "project.godot",
    text: readFileSync(path.join(sketchDir, "project.godot"), "latin1"),
  };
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
