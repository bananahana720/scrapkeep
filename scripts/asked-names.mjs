#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import path from "node:path";
import { REPO_ROOT, isMain, parseCliArgs } from "./lib/cli.mjs";
import { walkFiles } from "./lib/fs-walk.mjs";
import { gitExec, gitLines, gitOptional } from "./lib/git.mjs";
import { DEFAULT_SKETCH } from "./import-stamp.mjs";

const HELP = `node scripts/asked-names.mjs [--constants] [--base <ref>]

With no flags, checks staged removals against the working tree (pre-commit hook).
  --constants    check every script for receiver.ALL_CAPS_CONST no game script declares
  --base <ref>   check committed removals in <ref>..HEAD against HEAD`;

const TESTS = "tests/";
const ADDONS = "addons/";

// quirk: strings and comments are blanked in one pass, so a "#" inside a string stays a string.
export const bare = (text) =>
  text.replace(/"""[\s\S]*?"""|"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|#.*$/gm, '""');

const enumValues = (text) =>
  [...text.matchAll(/\benum\s*\w*\s*\{([^}]*)\}/g)].flatMap((match) =>
    match[1]
      .split(",")
      .map((part) => part.trim().split(/[\s=]/)[0])
      .filter(Boolean),
  );

export const declared = (text) => [
  ...[
    ...text.matchAll(
      /(?:^|[;:])[ \t]*(?:@\w+(?:\([^)\n]*\))?\s+)*(?:static\s+)?(?:const|var)\s+(\w+)/gm,
    ),
  ].map((match) => match[1]),
  ...enumValues(text),
];

export function unknownConstants(texts) {
  const code = new Map([...texts].map(([rel, text]) => [rel, bare(text)]));
  const game = new Set(
    [...code].filter(([rel]) => !rel.startsWith(TESTS)).flatMap(([, text]) => declared(text)),
  );
  const ask = /(\.)?\b([a-z_]\w*)(\[[^\]\n]*\])?\.([A-Z][A-Z0-9_]{2,})\b(?![ \t\r]*\()/g;
  const errors = [];
  for (const [rel, text] of code) {
    if (rel.startsWith(ADDONS)) continue;
    ask.lastIndex = 0;
    if (!ask.test(text)) continue;
    ask.lastIndex = 0;
    const own = new Set(declared(text));
    let line = 1;
    let last = 0;
    for (const match of text.matchAll(ask)) {
      const [, member, who, indexed, name] = match;
      // quirk: a key of a Dictionary reads like a constant: primitive.attributes.POSITION.
      if (member && (indexed || !game.has(who))) continue;
      if (game.has(name) || own.has(name)) continue;
      let nl = text.indexOf("\n", last);
      while (nl !== -1 && nl < match.index) {
        line += 1;
        nl = text.indexOf("\n", nl + 1);
      }
      last = match.index;
      errors.push({
        file: rel,
        line,
        message: `asks for ${who}.${name}, and no script of the game declares ${name}`,
      });
    }
  }
  return errors;
}

export function checkUnknownConstants(root, { sketch = DEFAULT_SKETCH } = {}) {
  const sketchDir = path.join(root, sketch);
  const files = walkFiles(sketchDir, { extensions: new Set([".gd"]), skipHidden: true });
  const texts = new Map(files.map(({ rel, full }) => [rel, readFileSync(full, "utf8")]));
  return { files: files.length, errors: unknownConstants(texts) };
}

export function renderUnknownConstants(errors, sketch = DEFAULT_SKETCH) {
  return [
    "asked names: these lines ask for a constant no script of the game declares:",
    ...errors.map(({ file, line, message }) => `  ${sketch}/${file}:${line}  ${message}`),
  ].join("\n");
}

const MEMBER =
  /^\s*(?:@\w+(?:\([^)\n]*\))?\s+)*(?:static\s+)?(?:const|var|func|signal|class)\s+(\w+)/gm;
const members = (text) => {
  const code = bare(text);
  return new Set([...[...code.matchAll(MEMBER)].map((match) => match[1]), ...enumValues(code)]);
};
const takeable = (text) =>
  new Set(
    [...bare(text).matchAll(/^\s*(?:static\s+)?(?:const|func)\s+(\w+)/gm)].map((match) => match[1]),
  );

// quirk: every Array of the engine answers to these, so only an ask of this very script is surely lost.
const ENGINE = new Set(["assign"]);

const className = (text) => /^(?:@\w+\s+)*class_name\s+(\w+)/m.exec(text)?.[1] ?? null;

const RAW_OID = /^[0-9a-f]{40}(?:[0-9a-f]{24})?$/i;
const PROMISOR_REMOTE = /^remote\.(.+)\.promisor\s+true$/i;

function promisorRemotes(root) {
  const ran = spawnSync(
    "git",
    ["config", "--type=bool", "--get-regexp", "^remote\\..*\\.promisor$"],
    {
      cwd: root,
      encoding: "utf8",
    },
  );
  if (ran.error || ran.status !== 0 || !ran.stdout) return [];
  const remotes = [];
  for (const line of ran.stdout.split("\n")) {
    const match = PROMISOR_REMOTE.exec(line.trim());
    if (match) remotes.push(match[1]);
  }
  return remotes;
}

// quirk: on blobless partial clones, git cat-file --batch triggers one synchronous promisor fetch per missing blob;
// quirk: resolving missing blob OIDs locally and fetching them in one batch keeps large PR diffs in a single RPC.
function prefetchMissingBlobs(root, specs) {
  const remotes = promisorRemotes(root);
  if (!remotes.length) return;
  const unique = [...new Set(specs)];
  const noLazyEnv = { ...process.env, GIT_NO_LAZY_FETCH: "1" };
  const check = spawnSync("git", ["cat-file", "--batch-check=%(objecttype)"], {
    cwd: root,
    env: noLazyEnv,
    input: `${unique.join("\n")}\n`,
    encoding: "utf8",
    maxBuffer: 512 * 1024 * 1024,
  });
  if (check.error || check.status !== 0) return;
  const lines = check.stdout.split("\n");
  const missingOids = new Set();
  const byRev = new Map();
  for (let i = 0; i < unique.length; i += 1) {
    if (!lines[i]?.endsWith(" missing")) continue;
    const spec = unique[i];
    if (RAW_OID.test(spec)) {
      missingOids.add(spec);
      continue;
    }
    const colon = spec.indexOf(":");
    if (colon > 0) {
      const rev = spec.slice(0, colon);
      const file = spec.slice(colon + 1);
      if (!file) continue;
      let list = byRev.get(rev);
      if (!list) {
        list = [];
        byRev.set(rev, list);
      }
      list.push(file);
    }
  }
  for (const [rev, files] of byRev) {
    for (let i = 0; i < files.length; i += 500) {
      const chunk = files.slice(i, i + 500);
      const ls = spawnSync(
        "git",
        [
          "--literal-pathspecs",
          "ls-tree",
          "-r",
          "-z",
          "--format=%(objecttype) %(objectname)",
          rev,
          "--",
          ...chunk,
        ],
        { cwd: root, env: noLazyEnv, encoding: "utf8", maxBuffer: 64 * 1024 * 1024 },
      );
      if (ls.error || ls.status !== 0) continue;
      for (const entry of ls.stdout.split("\0")) {
        if (!entry.startsWith("blob ")) continue;
        const oid = entry.slice(5);
        if (RAW_OID.test(oid)) missingOids.add(oid);
      }
    }
  }
  if (!missingOids.size) return;
  const input = `${[...missingOids].join("\n")}\n`;
  for (const remote of remotes) {
    const ran = spawnSync(
      "git",
      [
        "-c",
        "fetch.negotiationAlgorithm=noop",
        "-c",
        "gc.auto=0",
        "-c",
        "maintenance.auto=0",
        "fetch",
        "--no-tags",
        "--no-write-fetch-head",
        "--recurse-submodules=no",
        "--quiet",
        remote,
        "--stdin",
      ],
      { cwd: root, input, encoding: "utf8" },
    );
    if (!ran.error && ran.status === 0) break;
  }
}

// quirk: git walks the folders again for every <commit>:<path>, 2 ms each beside thousands of tests. From this many
// quirk: files of one commit on, one listing of the whole commit names them all in less time.
const LIST_FROM = 50;

function listedOids(root, specs) {
  const byRev = Map.groupBy(new Set(specs), (spec) =>
    spec.slice(0, Math.max(0, spec.indexOf(":"))),
  );
  const oids = new Map();
  for (const [rev, asked] of byRev) {
    if (!rev || asked.length < LIST_FROM) continue;
    const listed = gitOptional(["ls-tree", "-r", "-z", "--full-tree", rev], { cwd: root });
    if (listed === null) continue;
    const wanted = new Set(asked);
    for (const row of listed.split("\0")) {
      const [meta, file] = row.split(/\t(.*)/s);
      if (wanted.has(`${rev}:${file}`)) oids.set(`${rev}:${file}`, meta.split(" ")[2]);
    }
  }
  return oids;
}

export function blobs(root, specs) {
  if (!specs.length) return new Map();
  const oids = listedOids(root, specs);
  const asked = specs.map((spec) => oids.get(spec) ?? spec);
  prefetchMissingBlobs(root, asked);
  const ran = spawnSync("git", ["cat-file", "--batch"], {
    cwd: root,
    input: `${asked.join("\n")}\n`,
    maxBuffer: 512 * 1024 * 1024,
  });
  if (ran.error || ran.status !== 0) throw new Error("git cat-file failed");
  const texts = new Map();
  let at = 0;
  for (const spec of specs) {
    const end = ran.stdout.indexOf(10, at);
    const header = ran.stdout.toString("utf8", at, end);
    at = end + 1;
    if (header.endsWith(" missing")) continue;
    const size = Number(header.split(" ")[2]);
    texts.set(spec, ran.stdout.toString("utf8", at, at + size));
    at += size + 1;
  }
  return texts;
}

// quirk: git grep takes 7 s for a thousand names and reading every script takes under one. A file too many is harmless.
const READ_ALL_FROM = 100;

function filesNaming(root, sketch, names, target = "") {
  if (names.length >= READ_ALL_FROM) {
    const listed = target ? ["ls-tree", "-r", "--name-only", target] : ["ls-files"];
    return gitLines([...listed, "--", target ? sketch : `${sketch}/*.gd`], { cwd: root }).filter(
      (file) => file.endsWith(".gd") && !(target && file.startsWith(`${sketch}/${ADDONS}`)),
    );
  }
  const patterns = names.flatMap((name) => ["-e", name]);
  if (target) {
    const found = gitOptional(
      [
        "grep",
        "-l",
        "-w",
        "-F",
        ...patterns,
        target,
        "--",
        `${sketch}/*.gd`,
        `:(exclude)${sketch}/addons`,
      ],
      { cwd: root },
    );
    const prefix = `${target}:`;
    return [
      ...new Set(
        (found ?? "")
          .split("\n")
          .filter(Boolean)
          .map((line) => (line.startsWith(prefix) ? line.slice(prefix.length) : line)),
      ),
    ];
  }
  const found = gitOptional(["grep", "-l", "-w", "-F", ...patterns, "--", `${sketch}/*.gd`], {
    cwd: root,
  });
  // quirk: the search reads the working tree, which is fast; files not yet staged are added by hand.
  const unstaged = gitLines(["diff", "--name-only", "--", `${sketch}/*.gd`], { cwd: root });
  return [...new Set([...(found ?? "").split("\n").filter(Boolean), ...unstaged])];
}

function classFiles(root, sketch, target) {
  const rows = gitOptional(
    [
      "grep",
      "-z",
      "-a",
      "--no-color",
      "--no-line-number",
      "--no-column",
      "-E",
      "^class_name[[:space:]]+[A-Za-z0-9_]",
      ...(target ? [target] : []),
      "--",
      `${sketch}/*.gd`,
      ...(target ? [`:(exclude)${sketch}/addons`] : []),
    ],
    { cwd: root },
  );
  const classes = new Map();
  for (const row of (rows ?? "").split("\n").filter(Boolean)) {
    const [file, text] = row.split("\0");
    const klass = /^class_name\s+(\w+)/.exec(text)[1];
    if (!classes.has(klass)) classes.set(klass, target ? file.slice(target.length + 1) : file);
  }
  return classes;
}

// quirk: where the other parent of a merge lacks the name too, only a script that differs from that parent can
// quirk: still be the merge's own break. A merge of a long round differs in thousands of files from one parent.
function stillOpen(root, sketch, other, taken) {
  const differing = gitLines(
    ["diff", "--cached", "--no-renames", "--name-only", other, "--", `${sketch}/*.gd`],
    { cwd: root },
  );
  const theirs = blobs(root, [...new Set(taken.map(({ file }) => `${other}:${file}`))]);
  const kept = new Map([...theirs].map(([spec, text]) => [spec, members(text)]));
  const words = new Set(
    [
      ...blobs(
        root,
        differing.map((file) => `:${file}`),
      ).values(),
    ].flatMap((text) => text.match(/\w+/g) ?? []),
  );
  return taken
    .map((row) =>
      kept.get(`${other}:${row.file}`)?.has(row.name) ? row : { ...row, only: differing },
    )
    .filter(({ name, only }) => !only || words.has(name));
}

// quirk: a script that nobody loads has no instance, so whoever asks for one of its names means a different thing.
// quirk: naming it anywhere counts as loading it: in a test, a scene, a list, a comment or a tool under scripts/.
// quirk: so does a path built from pieces that its own path fits. Not seen here, so silent: a folder read whole, and
// quirk: other built paths, such as DIR + kind + ".gd", path_join(kind + ".gd"), str(...), "%02d" or a call with a quote in it.
const TOOLS = ["mjs", "js", "py", "sh"].map((kind) => `scripts/*.${kind}`);
const TEXT_EXTS = [
  "gd",
  "tscn",
  "tres",
  "godot",
  "cfg",
  "json",
  "py",
  "mjs",
  "js",
  "sh",
  "md",
  "tsv",
  "txt",
];
const SPARSE_EXCLUDED = [
  "assets/audio",
  "assets/models",
  "assets/fonts",
  "assets/sky",
  "assets/textures",
  "assets/concepts",
  "addons",
];
// quirk: text-only pathspecs keep git grep on blobless clones from fetching thousands of binary asset blobs.
const searchSpecs = (sketch) => [
  ...TEXT_EXTS.map((ext) => `${sketch}/*.${ext}`),
  ...SPARSE_EXCLUDED.map((dir) => `:(exclude)${sketch}/${dir}`),
  ...TOOLS,
];
const HOLE = /%(?:\d*s|d)|\{\w*\}/;

// quirk: "res://src/warden_%s.gd" and "res://src/warden_" + kind + ".gd" stand for every file they fit.
function builtPaths(root, old, sketch) {
  const rows =
    gitOptional(["grep", "-I", "-h", "-F", "-e", ".gd", old, "--", ...searchSpecs(sketch)], {
      cwd: root,
    }) ?? "";
  const literal = (text) => text.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  return [...new Set(rows.split("\n"))]
    .map((row) => row.replace(/(["'])\s*\+[^"']+\+\s*\1/g, "%s"))
    .flatMap((row) => row.match(/[^\s"'`]*(?:%|\})[^\s"'`]*\.gd(?=["'`])/g) ?? [])
    .map((text) => text.replace(/^res:\/\//, "").split(HOLE))
    .filter((pieces) => pieces.length > 1)
    .map((pieces) => new RegExp(`(?:^|/)${pieces.map(literal).join("\\w+")}$`));
}

export function neverLoaded(root, { sketch = DEFAULT_SKETCH, old, files }) {
  const scripts = files.filter((file) => file.endsWith(".gd"));
  if (!scripts.length) return new Set();
  const texts = blobs(
    root,
    scripts.flatMap((file) => [`${old}:${file}`, `${old}:${file}.uid`]),
  );
  const marks = new Map(
    scripts.map((file) => {
      const uid = texts.get(`${old}:${file}.uid`)?.trim();
      const klass = className(texts.get(`${old}:${file}`) ?? "");
      return [file, [path.posix.basename(file, ".gd"), uid, klass].filter(Boolean)];
    }),
  );
  const patterns = [...new Set([...marks.values()].flat())].flatMap((mark) => ["-e", mark]);
  const listed = gitOptional(
    ["grep", "-I", "-w", "-F", ...patterns, old, "--", ...searchSpecs(sketch)],
    { cwd: root },
  );
  const built = builtPaths(root, old, sketch);
  const lines = (listed ?? "").split("\n").map((row) => {
    const [file, text] = row.slice(old.length + 1).split(/:(.*)/s);
    return { file, text: text ?? "" };
  });
  const alone = new Set(scripts.filter((file) => !built.some((shape) => shape.test(file))));
  // quirk: two scripts that go together may load each other; one that a kept script loads keeps its helpers too.
  for (let before = -1; before !== alone.size;) {
    before = alone.size;
    for (const file of alone) {
      const named = lines.some(
        (row) =>
          row.file !== file &&
          row.file !== `${file}.uid` &&
          !alone.has(row.file) &&
          marks.get(file).some((mark) => new RegExp(`(?<!\\w)${mark}(?!\\w)`).test(row.text)),
      );
      if (named) alone.delete(file);
    }
  }
  return alone;
}

export function stillAsked(
  root,
  { sketch = DEFAULT_SKETCH, old = "HEAD", other = null, target = "" } = {},
) {
  const ref = (file) => `${target}:${file}`;
  const diffArgs = target
    ? [
        "diff",
        "--no-renames",
        "--name-only",
        "--diff-filter=MD",
        old,
        target,
        "--",
        `${sketch}/*.gd`,
      ]
    : [
        "diff",
        "--cached",
        "--no-renames",
        "--name-only",
        "--diff-filter=MD",
        old,
        "--",
        `${sketch}/*.gd`,
      ];
  const changed = gitLines(diffArgs, { cwd: root });
  const both = blobs(
    root,
    changed.flatMap((file) => [`${old}:${file}`, ref(file)]),
  );
  let taken = changed.flatMap((file) => {
    const before = both.get(`${old}:${file}`) ?? "";
    const after = both.get(ref(file)) ?? "";
    const kept = members(after);
    return [...takeable(before)]
      .filter((name) => !kept.has(name))
      .map((name) => ({ name, file, after, klass: className(before) }));
  });
  const gone = changed.filter((file) => !both.has(ref(file)));
  if (other) taken = stillOpen(root, sketch, other, taken);
  if (!taken.length) return [];

  const named = filesNaming(root, sketch, [...new Set(taken.map(({ name }) => name))], target);
  const staged = blobs(
    root,
    named.map((file) => ref(file)),
  );
  const texts = new Map(named.map((file) => [file, staged.get(ref(file)) ?? ""]));
  const declaring = new Map([...texts].map(([file, text]) => [file, members(text)]));
  let classes;
  // quirk: one search for every class_name line; a search per class cost 0.2 s each, also for Node3D and its like.
  const classFile = (klass) => {
    classes ??= classFiles(root, sketch, target);
    return classes.get(klass);
  };
  const resolve = (refPath, from) =>
    refPath.startsWith("res://")
      ? `${sketch}/${refPath.slice(6)}`
      : path.posix.join(path.posix.dirname(from), refPath);
  const parents = new Map();
  const textOf = (file) => {
    if (!parents.has(file)) parents.set(file, blobs(root, [ref(file)]).get(ref(file)) ?? "");
    return parents.get(file);
  };
  const inherited = (file, text, name, seen = new Set()) => {
    const found = /^(?:class_name\s+\w+\s+)?extends\s+(?:["']([^"']+)["']|(\w+))/m.exec(text);
    const parent = found?.[1] ? resolve(found[1], file) : found?.[2] && classFile(found[2]);
    if (!parent || seen.has(parent)) return false;
    const above = textOf(parent);
    return members(above).has(name) || inherited(parent, above, name, seen.add(parent));
  };
  const aliases = (file, dest) =>
    [...texts.get(file).matchAll(/const\s+(\w+)\s*:?=\s*preload\(\s*["']([^"']+\.gd)["']/g)]
      .filter(([, , refPath]) => resolve(refPath, file) === dest)
      .map((match) => match[1]);

  const inGame = new Set(
    [...declaring]
      .filter(([file]) => !file.startsWith(`${sketch}/${TESTS}`))
      .flatMap(([, set]) => [...set]),
  );
  const addons = `${sketch}/${ADDONS}`;
  // quirk: one pass over the words of each file; a removal of many names asks hundreds of thousands of pairs.
  const wanted = new Set(taken.map(({ name }) => name));
  const naming = new Map([...wanted].map((name) => [name, new Set()]));
  for (const [file, text] of texts)
    for (const [word] of text.matchAll(/\w+/g)) naming.get(word)?.add(file);
  const found = [];
  for (const { name, file, after, klass, only } of taken) {
    if (inherited(file, after, name)) continue;
    const elsewhere = inGame.has(name) || ENGINE.has(name);
    const moved = Boolean(klass) && (classFile(klass) ?? file) !== file;
    const ask = new RegExp(`\\.${name}\\b|\\b(?:call|call_deferred)\\(\\s*&?["']${name}["']`);
    // quirk: a test's names reach only a script that loads that test, so the same word anywhere else is a different thing.
    const fromTest = file.startsWith(`${sketch}/${TESTS}`);
    const loadedBy = fromTest ? path.posix.basename(file) : name;
    for (const asker of only ?? naming.get(name)) {
      const text = texts.get(asker);
      if (!naming.get(name).has(asker) || !text.includes(loadedBy)) continue;
      if (asker === file || declaring.get(asker).has(name) || !ask.test(text)) continue;
      // quirk: the same word in a bought-in plugin that never mentions our script is its own, often compiled, method.
      const foreign =
        asker.startsWith(addons) &&
        !file.startsWith(addons) &&
        !text.includes(path.posix.basename(file)) &&
        !(klass && new RegExp(`\\b${klass}\\b`).test(text));
      const receivers = [...aliases(asker, file), ...(klass && !moved ? [klass] : [])];
      text.split("\n").forEach((line, index) => {
        if (!ask.test(line)) return;
        const code = bare(line);
        const loose =
          !fromTest &&
          !foreign &&
          !elsewhere &&
          (ask.test(code) || /\bcall(?:_deferred)?\(/.test(code));
        // quirk: a name the game still declares somewhere is only surely lost when asked of this script.
        const direct = receivers.some((who) => new RegExp(`\\b${who}\\.${name}\\b`).test(code));
        if (direct || loose) found.push({ name, from: file, file: asker, line: index + 1 });
      });
    }
  }
  // quirk: whether anybody loaded the removed scripts takes the longest search, so it waits until one is still asked for.
  // quirk: then all of them are looked up together, because two that go together may have loaded each other.
  if (!found.some(({ from }) => gone.includes(from))) return found;
  const unloaded = neverLoaded(root, { sketch, old, files: gone });
  return found.filter(({ from }) => !unloaded.has(from));
}

// quirk: a merge only answers for what neither parent already had: an asking line that one side holds without the name
// quirk: came in with that side. A removal on one side and a new use on the other is the merge's own break.
export function askedByMerge(
  root,
  { sketch = DEFAULT_SKETCH, ours = "HEAD", theirs = "MERGE_HEAD" } = {},
) {
  const parents = [ours, theirs];
  const hits = [
    ...new Map(
      parents
        .flatMap((old, at) => stillAsked(root, { sketch, old, other: parents[1 - at] }))
        .map((hit) => [`${hit.name} ${hit.from} ${hit.file} ${hit.line}`, hit]),
    ).values(),
  ];
  const texts = blobs(root, [
    ...new Set(
      hits.flatMap(({ from, file }) => [
        `:${file}`,
        ...parents.flatMap((parent) => [`${parent}:${from}`, `${parent}:${file}`]),
      ]),
    ),
  ]);
  return hits.filter(({ name, from, file, line }) => {
    const asking = texts.get(`:${file}`).split("\n")[line - 1].trim();
    return !parents.some(
      (parent) =>
        texts
          .get(`${parent}:${file}`)
          ?.split("\n")
          .some((other) => other.trim() === asking) &&
        !members(texts.get(`${parent}:${from}`) ?? "").has(name),
    );
  });
}

export function renderAsked(found) {
  const byName = Map.groupBy(found, ({ name, from }) => `${name} out of ${from}`);
  return [
    "A script or test stops running if this is committed:",
    ...[...byName].flatMap(([taken, hits]) => [
      `  this takes ${taken}, and these still ask for it:`,
      ...hits.map(({ file, line }) => `    ${file}:${line}`),
    ]),
    "Change them in the same commit, or keep the name.",
  ].join("\n");
}

function main(argv) {
  const { values } = parseCliArgs(argv, { flags: ["help", "constants"], values: ["base"] });
  if (values.help) {
    console.log(HELP);
    return;
  }
  const top = gitOptional(["rev-parse", "--show-toplevel"], { cwd: process.cwd() }) ?? REPO_ROOT;
  const root = path.resolve(top);
  if (values.constants || values.base) {
    let failed = false;
    if (values.constants) {
      const { files, errors } = checkUnknownConstants(root);
      if (errors.length > 0) {
        console.error(renderUnknownConstants(errors));
        failed = true;
      } else {
        console.log(`asked names: 0 unknown constants in ${files} scripts`);
      }
    }
    if (values.base) {
      gitExec(["rev-parse", "--verify", `${values.base}^{commit}`], { cwd: root });
      const old = gitOptional(["merge-base", values.base, "HEAD"], { cwd: root }) ?? values.base;
      const found = stillAsked(root, { old, target: "HEAD" });
      if (found.length > 0) {
        console.error(renderAsked(found));
        failed = true;
      } else {
        console.log("asked names: no removed name still asked");
      }
    }
    process.exitCode = failed ? 1 : 0;
    return;
  }
  const merging = gitOptional(["rev-parse", "-q", "--verify", "MERGE_HEAD"], { cwd: root });
  const found = (merging ? askedByMerge : stillAsked)(root);
  if (found.length) {
    console.error(renderAsked(found));
    // quirk: a merge brings in other people's breaks, so it is told and not stopped.
    if (!merging) process.exit(1);
  }
}

if (isMain(import.meta.url)) {
  try {
    main(process.argv.slice(2));
  } catch (error) {
    console.error(`asked names: ${error.message}`);
    process.exitCode = 2;
  }
}
