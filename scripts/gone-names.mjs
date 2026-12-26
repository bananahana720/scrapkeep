#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import path from "node:path";

import { blobs, neverLoaded } from "./asked-names.mjs";
import { isMain, parseCliArgs, REPO_ROOT } from "./lib/cli.mjs";
import { gitLines, gitOptional } from "./lib/git.mjs";
import { DEFAULT_SKETCH } from "./import-stamp.mjs";

const HELP = `node scripts/gone-names.mjs --base <ref>

Names each script line that still uses a func, var, const, signal or class which is declared no more, where
the call is untyped and so loads without a word: thing.name, call("name"), has_method("name"). It compares
with <ref> and with the other side of every merge made since. sketch:load and the push check run it.
A line that means a different thing with the same name ends with  # gone-name-ok`;

const DECLARES =
  /^(?:@\w+(?:\([^)\n]*\))?[ \t]+)*(?:static[ \t]+)?(?:func|var|const|signal|class|enum)[ \t]+(\w+)/;
const INNER =
  /^\t(?:@\w+(?:\([^)\n]*\))?[ \t]+)*(?:static[ \t]+)?(?:func|var|const|signal)[ \t]+(\w+)/;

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

// quirk: a long round has hundreds of merges, so one git call compares them all and each file is read once.
function declaredBefore(root, base, sources) {
  const git = (args, input) =>
    spawnSync("git", args, { cwd: root, input, encoding: "utf8", maxBuffer: 512 * 1024 * 1024 })
      .stdout;
  const merges = gitLines(
    ["rev-list", "--first-parent", "--merges", "--parents", `${base}..HEAD`],
    {
      cwd: root,
    },
  );
  const revs = [base, ...merges.flatMap((row) => row.split(" ").slice(2))];
  const ids = gitLines(["rev-parse", "HEAD", ...revs], { cwd: root });
  const pairs = ids.slice(1).map((id) => `${ids[0]} ${id}\n`);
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
  const sketch = path.posix.dirname(path.posix.dirname(sources));
  const loadedOnce = new Set(
    [...new Set(ids.slice(1))].flatMap((old) => {
      const there = blobs(
        root,
        deleted.map((file) => `${old}:${file}`),
      );
      const files = deleted.filter((file) => there.has(`${old}:${file}`));
      const alone = neverLoaded(root, { sketch, old, files });
      return files.filter((file) => !alone.has(file));
    }),
  );
  const changed = touched.filter((row) => {
    const file = row.split("\t").at(-1);
    return !deleted.includes(file) || loadedOnce.has(file);
  });
  const old = changed.map((row) => OLD_BLOB.exec(row)?.[1]).filter((id) => id && !/^0+$/.test(id));
  const names = [...blobs(root, [...new Set(old)]).values()].flatMap(memberNames);
  const files = [...new Set(changed.map((row) => row.split("\t").at(-1)))];
  return { revs: [...new Set(revs)], files, names: new Set(names) };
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
  for (const [file, whole] of texts) {
    whole.split("\n").forEach((text, at) => {
      for (const word of new Set(text.match(/\w+/g) ?? [])) {
        if (!names.has(word)) continue;
        if (!rows.has(word)) rows.set(word, []);
        rows.get(word).push({ file, line: at + 1, text });
      }
    });
  }
  return rows;
}

export function goneNames(root, { base, sketch = DEFAULT_SKETCH } = {}) {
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
  const now = new Set([...texts.values()].flatMap(memberNames));
  const gone = [...before.names].filter((name) => !now.has(name));
  if (!gone.length) return [];
  const rows = rowsNaming(texts, new Set(gone));
  const old = brokenBefore(root, before.revs, sources);
  const found = [];
  for (const [name, naming] of rows) {
    const key = asKey(name);
    const keyed = new Set(naming.filter(({ text }) => key.test(text)).map(({ file }) => file));
    for (const row of naming) {
      if (!uses(row.text, name, keyed.has(row.file), keyed.size > 0) || old(row, name)) continue;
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
  const { values } = parseCliArgs(argv, { flags: ["help"], values: ["base"] });
  if (values.help || !values.base) return console.log(HELP);
  const root = gitOptional(["rev-parse", "--show-toplevel"], { cwd: process.cwd() }) ?? REPO_ROOT;
  const found = goneNames(root, { base: values.base });
  console.log(renderGone(found));
  process.exitCode = found.length ? 1 : 0;
}

if (isMain(import.meta.url)) main(process.argv.slice(2));
