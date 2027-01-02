#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import path from "node:path";

import { blobs, neverLoaded } from "./asked-names.mjs";
import { isMain, parseCliArgs, REPO_ROOT } from "./lib/cli.mjs";
import { gitLines, gitOptional } from "./lib/git.mjs";
import { DEFAULT_SKETCH } from "./import-stamp.mjs";

const HELP = `node scripts/gone-names.mjs --base <ref> [--pr]

Names each script line that still uses a func, var, const, signal or class which is declared no more, where
the call is untyped and so loads without a word: thing.name, call("name"), has_method("name"). It compares
with <ref> and with the other side of every merge made since. sketch:load and the push check run it.
Pass --pr on a pull request merge so only <ref> is excused as pre-existing trunk.
A line that means a different thing with the same name ends with  # gone-name-ok`;

const DECLARES =
  /^(?:@\w+(?:\([^)\n]*\))?[ \t]+)*(?:static[ \t]+)?(?:func|var|const|signal|class|enum)[ \t]+(\w+)/;
const INNER =
  /^\t(?:@\w+(?:\([^)\n]*\))?[ \t]+)*(?:static[ \t]+)?(?:func|var|const|signal)[ \t]+(\w+)/;

const ENUM = /^\t?enum[ \t]+(\w+)[^{\n]*\{([^}]*)\}/gm;

// quirk: every "State.LOCKED" an enum still holds. Only so written does a member excuse its name: Shop.LOCKED stays gone.
function enumMembers(texts) {
  const held = new Set();
  for (const text of texts) {
    for (const [, name, body] of text.matchAll(ENUM)) {
      for (const member of body.replace(/#.*$/gm, "").split(",")) {
        const found = /^\s*(\w+)/.exec(member);
        if (found) held.add(`${name}.${found[1]}`);
      }
    }
  }
  return held;
}

const withoutEnums = (line, held) =>
  line.replace(/\b\w+\.\w+\b(?!\.)/g, (pair) => (held.has(pair) ? "" : pair));

// quirk: a tab deep var is a member inside an inner class and a local anywhere else.
export function memberNames(text) {
  const names = [];
  let inClass = false;
  for (const line of text.split("\n")) {
    if (/^[^\s#]/.test(line)) inClass = /^class\s/.test(line);
    const found =
      DECLARES.exec(line) ?? (inClass ? INNER.exec(line) : /^\t+func\s+(\w+)/.exec(line));
    if (found) names.push(found[1]);
  }
  return names;
}

// quirk: an enum's values stand on lines of their own; code(line) has taken its comments off.
function enumValues(text) {
  const bodies = text
    .split("\n")
    .map(code)
    .join("\n")
    .matchAll(/^\t?enum\b[^{]*\{([^}]*)\}/gm);
  return [...bodies].flatMap(([, body]) => body.split(",").map((row) => row.trim().split(/\W/)[0]));
}

// quirk: the engine's own containers and nodes answer to these, so a script's member of the same name says nothing.
const ENGINE = new Set(
  "add append clear color connect count duplicate emit erase find free get has hide keys length modulate name new play position rotation scale set show size start stop text value values visible x y z".split(
    " ",
  ),
);

const STRINGS_AND_COMMENTS = /"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|#.*$/g;
const code = (line) => line.replace(STRINGS_AND_COMMENTS, (part) => (part[0] === "#" ? "" : part));
const bare = (line) => line.replace(STRINGS_AND_COMMENTS, (part) => (part[0] === "#" ? "" : '""'));

const asKey = (name) =>
  new RegExp(`["']${name}["']\\s*(?::|\\])|\\{\\s*${name}\\s*=|^\\s*${name}\\s*=.*,\\s*$`);

function uses(line, name, keyHere, keyAnywhere) {
  if (/#\s*gone-name-ok\b/.test(line)) return false;
  const said = code(line);
  const named = `\\(\\s*&?["']${name}["']`;
  if (
    new RegExp(
      `\\b(?:call|callv|call_deferred|has_method|has_signal|emit_signal|connect|disconnect|is_connected)${named}`,
    ).test(said)
  )
    return true;
  if (new RegExp(`\\bCallable\\([^,()]+,\\s*&?["']${name}["']`).test(said)) return true;
  if (!keyAnywhere && new RegExp(`\\b(?:get|set)${named}`).test(said)) return true;
  return !keyHere && !ENGINE.has(name) && new RegExp(`\\.${name}\\b`).test(bare(line));
}

const OLD_BLOB = /^:\d+ \d+ ([0-9a-f]+) /;

function existingBlobs(root, specs) {
  if (!specs.length) return new Set();
  const ran = spawnSync("git", ["cat-file", "--batch-check=%(objecttype)"], {
    cwd: root,
    input: `${specs.join("\n")}\n`,
    encoding: "utf8",
    maxBuffer: 512 * 1024 * 1024,
  });
  if (ran.error || ran.status !== 0) throw new Error("git cat-file failed");
  const lines = ran.stdout.split("\n");
  const present = new Set();
  for (let i = 0; i < specs.length; i += 1) {
    if (lines[i] === "blob") present.add(specs[i]);
  }
  return present;
}

// quirk: neverLoaded() computes a mutual-reference fixed point over all deleted files in old,
// quirk: so every call passes all deleted files present in old and only stops early once all needed files load.
function loadedDeletedFiles(root, { sketch, oldRevs, deleted, neededFiles }) {
  const loadedOnce = new Set();
  if (!neededFiles.size || !deleted.length || !oldRevs.length) return loadedOnce;
  const specs = oldRevs.flatMap((old) => deleted.map((file) => `${old}:${file}`));
  const present = existingBlobs(root, specs);
  const remaining = new Set(neededFiles);
  for (const old of oldRevs) {
    const files = deleted.filter((file) => present.has(`${old}:${file}`));
    if (!files.some((file) => remaining.has(file))) continue;
    const alone = neverLoaded(root, { sketch, old, files });
    for (const file of files) {
      if (alone.has(file)) continue;
      loadedOnce.add(file);
      remaining.delete(file);
    }
    if (!remaining.size) break;
  }
  return loadedOnce;
}

// quirk: a long round has hundreds of merges, so one git call compares them all and each file is read once.
function declaredBefore(root, base, sources) {
  const git = (args, input) => {
    const r = spawnSync("git", args, {
      cwd: root,
      input,
      encoding: "utf8",
      maxBuffer: 512 * 1024 * 1024,
    });
    if (r.error) throw r.error;
    if (r.status !== 0)
      throw new Error(`git ${args[0]} failed (status ${r.status}): ${r.stderr ?? ""}`);
    return r.stdout;
  };
  const merges = gitLines(
    ["rev-list", "--first-parent", "--merges", "--parents", `${base}..HEAD`],
    {
      cwd: root,
    },
  );
  const revs = [base, ...merges.flatMap((row) => row.split(" ").slice(2))];
  const ids = gitLines(["rev-parse", "HEAD", ...revs], { cwd: root });
  const oldRevs = [...new Set(ids.slice(1))];
  const pairs = oldRevs.map((id) => `${ids[0]} ${id}\n`);
  const rows = [
    ...git(
      ["diff-tree", "--stdin", "-r", "--no-renames", "--", path.posix.dirname(sources)],
      pairs.join(""),
    ).split("\n"),
    ...git(["diff", "--raw", "--no-abbrev", "--no-renames", "HEAD", "--", sources]).split("\n"),
  ];
  const touched = rows.filter((row) => row.endsWith(".gd"));
  const deleted = [...new Set(touched.map((row) => row.split("\t").at(-1)))].filter(
    (file) => !existsSync(path.join(root, file)),
  );
  const deletedSet = new Set(deleted);
  const entries = [];
  const oldBlobIds = new Set();
  for (const row of touched) {
    const file = row.split("\t").at(-1);
    const id = OLD_BLOB.exec(row)?.[1];
    if (!id || /^0+$/.test(id)) continue;
    entries.push([file, id]);
    oldBlobIds.add(id);
  }
  const namesByBlob = new Map(
    [...blobs(root, [...oldBlobIds])].map(([id, text]) => [id, memberNames(text)]),
  );
  const names = new Set();
  const survivingNames = new Set();
  const deletedFilesByName = new Map();
  for (const [file, id] of entries) {
    const isDeleted = deletedSet.has(file);
    for (const name of namesByBlob.get(id) ?? []) {
      names.add(name);
      if (isDeleted) {
        if (!deletedFilesByName.has(name)) deletedFilesByName.set(name, new Set());
        deletedFilesByName.get(name).add(file);
      } else {
        survivingNames.add(name);
      }
    }
  }
  const files = [
    ...new Set(
      touched.map((row) => row.split("\t").at(-1)).filter((file) => !deletedSet.has(file)),
    ),
  ];
  return {
    revs: [...new Set(revs)],
    oldRevs,
    deleted,
    files,
    names,
    survivingNames,
    deletedFilesByName,
  };
}

// quirk: a line that stood so on a side which already lacked the name was broken before the merge.
function brokenBefore(root, revs, sources) {
  const lines = new Map();
  const linesAt = (file) => {
    if (!lines.has(file)) {
      const texts = blobs(
        root,
        revs.map((rev) => `${rev}:${file}`),
      );
      lines.set(
        file,
        [...texts].map(([spec, text]) => [spec.split(":")[0], new Set(text.split("\n"))]),
      );
    }
    return lines.get(file);
  };
  const byBlob = new Map();
  const byRev = new Map();
  const declaredAt = (rev) => {
    if (!byRev.has(rev)) {
      const ids = gitLines(["ls-tree", "-r", rev, "--", sources.replace("/*.gd", "")], {
        cwd: root,
      })
        .filter((row) => row.endsWith(".gd"))
        .map((row) => row.split(/\s+/)[2]);
      const unread = ids.filter((id) => !byBlob.has(id));
      for (const [id, text] of blobs(root, unread)) byBlob.set(id, memberNames(text));
      byRev.set(rev, new Set(ids.flatMap((id) => byBlob.get(id) ?? [])));
    }
    return byRev.get(rev);
  };
  return ({ file, text }, name) =>
    linesAt(file).some(([rev, held]) => held.has(text) && !declaredAt(rev).has(name));
}

function removedBy(root, sketch, name) {
  const pattern = `^\\s*(@\\S+\\s+)*(static\\s+)?(func|var|const|signal|class|enum)\\s+${name}\\b`;
  const found = gitOptional(
    [
      "log",
      "-n",
      "1",
      "--extended-regexp",
      `-G${pattern}`,
      "--format=%h %s",
      "HEAD",
      "--",
      `${sketch}/src`,
    ],
    { cwd: root },
  );
  return found || "a merge";
}

function rowsNaming(texts, names) {
  const rows = new Map();
  if (!names.size) return rows;
  const pattern = `\\b(?:${[...names].sort((a, b) => b.length - a.length).join("|")})\\b`;
  const any = new RegExp(pattern);
  const allMatch = new RegExp(pattern, "g");
  for (const [file, whole] of texts) {
    if (!any.test(whole)) continue;
    const lines = whole.split("\n");
    for (let at = 0; at < lines.length; at += 1) {
      const text = lines[at];
      if (!any.test(text)) continue;
      for (const word of new Set(text.match(allMatch) ?? [])) {
        let list = rows.get(word);
        if (!list) {
          list = [];
          rows.set(word, list);
        }
        list.push({ file, line: at + 1, text });
      }
    }
  }
  return rows;
}

export function goneNames(root, { base, sketch = DEFAULT_SKETCH, pr = false } = {}) {
  const sources = `${sketch}/src/*.gd`;
  const scripts = `${sketch}/*.gd`;
  const listed = (args) => gitLines(args, { cwd: root });
  const read = (file) =>
    existsSync(path.join(root, file)) ? readFileSync(path.join(root, file), "utf8") : "";
  const before = declaredBefore(root, base, sources);
  const kept = new Set(before.files.flatMap((file) => memberNames(read(file))));
  // quirk: most changes remove no name, and then the changed files are all that has to be read.
  if ([...before.names].every((name) => kept.has(name))) return [];
  const all = listed(["ls-files", "--cached", "--others", "--exclude-standard", "--", scripts]);
  const texts = new Map(all.map((file) => [file, read(file)]));
  const now = new Set(
    [...texts.values()].flatMap((text) => [...memberNames(text), ...enumValues(text)]),
  );
  const gone = [...before.names].filter((name) => !now.has(name));
  if (!gone.length) return [];
  const rows = rowsNaming(texts, new Set(gone));
  if (!rows.size) return [];
  const held = enumMembers(texts.values());
  const candidates = [];
  for (const [name, naming] of rows) {
    const key = asKey(name);
    const keyed = new Set(naming.filter(({ text }) => key.test(text)).map(({ file }) => file));
    const used = naming.filter((row) =>
      uses(withoutEnums(row.text, held), name, keyed.has(row.file), keyed.size > 0),
    );
    if (used.length) candidates.push([name, used]);
  }
  if (!candidates.length) return [];
  // quirk: on a pull request merge (HEAD^1 = base, HEAD^2 = PR head), only base is already merged trunk,
  // quirk: so PR head's own broken lines are not excused as pre-existing trunk breaks.
  const old = brokenBefore(root, pr ? [base] : before.revs, sources);
  const unbroken = [];
  for (const [name, used] of candidates) {
    const fresh = used.filter((row) => !old(row, name));
    if (fresh.length) unbroken.push([name, fresh]);
  }
  if (!unbroken.length) return [];
  const neededFiles = new Set();
  for (const [name] of unbroken) {
    if (before.survivingNames.has(name)) continue;
    for (const file of before.deletedFilesByName.get(name) ?? []) neededFiles.add(file);
  }
  // quirk: neverLoaded() runs full-tree git greps per rev (~6s/rev), so run it only after brokenBefore()
  // quirk: and only for unbroken callers of deleted-only names.
  const loadedOnce = loadedDeletedFiles(root, {
    sketch,
    oldRevs: before.oldRevs,
    deleted: before.deleted,
    neededFiles,
  });
  const wasLoaded = (files) => {
    if (!files) return false;
    for (const file of files) {
      if (loadedOnce.has(file)) return true;
    }
    return false;
  };
  const active = unbroken.filter(
    ([name]) => before.survivingNames.has(name) || wasLoaded(before.deletedFilesByName.get(name)),
  );
  if (!active.length) return [];
  const found = [];
  for (const [name, used] of active) {
    for (const row of used) {
      found.push({ ...row, name, commit: removedBy(root, sketch, name) });
    }
  }
  return found.sort((a, b) => a.file.localeCompare(b.file) || a.line - b.line);
}

export function renderGone(found) {
  if (!found.length) return "gone names: no script uses a name that was removed";
  return [
    "gone names: these lines use a name that is declared no more; they load, then break when they run:",
    ...found.map(
      ({ file, line, name, commit }) => `  ${file}:${line}  ${name}, removed by ${commit}`,
    ),
    "Use what replaced it. A different thing with the same name: end the line with  # gone-name-ok",
  ].join("\n");
}

function main(argv) {
  const { values } = parseCliArgs(argv, { flags: ["help", "pr"], values: ["base"] });
  if (values.help || !values.base) return console.log(HELP);
  const root = gitOptional(["rev-parse", "--show-toplevel"], { cwd: process.cwd() }) ?? REPO_ROOT;
  const found = goneNames(root, { base: values.base, pr: values.pr });
  console.log(renderGone(found));
  process.exitCode = found.length ? 1 : 0;
}

if (isMain(import.meta.url)) main(process.argv.slice(2));
