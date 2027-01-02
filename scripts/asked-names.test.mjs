import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { pathToFileURL } from "node:url";
import { askedByMerge, blobs, renderAsked, stillAsked, unknownConstants } from "./asked-names.mjs";

const SKETCH = "sketches/core-loop";

function repo(files, run) {
  const root = mkdtempSync(path.join(os.tmpdir(), "asked-names-"));
  const env = { ...process.env };
  for (const key of Object.keys(env)) if (key.startsWith("GIT_")) delete env[key];
  const git = (...args) => {
    const ran = spawnSync("git", args, { cwd: root, env, encoding: "utf8" });
    assert.equal(ran.status, 0, ran.stderr);
  };
  const write = (changes) => {
    for (const [file, body] of Object.entries(changes)) {
      const at = path.join(root, SKETCH, file);
      mkdirSync(path.dirname(at), { recursive: true });
      writeFileSync(at, body);
    }
    git("add", "-A");
  };
  try {
    git("init", "-q");
    write(files);
    git("-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "first");
    return run({ root, write, git, asked: () => stillAsked(root) });
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
}

const REACTOR =
  "const SHEET_SECONDS := 3.0\nconst KEPT := 1\n\nfunc in_sheet() -> bool:\n\treturn true\n";
const USERS = {
  "src/reactor.gd": REACTOR,
  "tests/untyped_test.gd":
    "func run(w):\n\tvar sheet = w.mount_driver\n\tprint(sheet.SHEET_SECONDS, sheet.in_sheet())\n",
  "tests/typed_test.gd":
    'const Reactor = preload("res://src/reactor.gd")\nfunc run():\n\tprint(Reactor.KEPT)\n',
};

test("taking a name out names every script that still asks for it", () => {
  repo(USERS, ({ write, asked }) => {
    write({ "src/reactor.gd": "const KEPT := 1\n" });
    const found = asked();
    assert.deepEqual(
      found.map(({ name, file, line }) => `${name} ${file.slice(SKETCH.length + 1)}:${line}`),
      ["SHEET_SECONDS tests/untyped_test.gd:3", "in_sheet tests/untyped_test.gd:3"],
    );
    assert.match(renderAsked(found), /takes SHEET_SECONDS out of .*src\/reactor\.gd/);
  });
});

test("a name that is only moved or still kept by someone is not reported", () => {
  repo(
    {
      ...USERS,
      "src/base.gd": "const UNUSED := 0\n",
      "src/other.gd":
        "class_name Other\nenum { RISING }\nclass Ring:\n\tpass\nfunc tick():\n\tpass\n",
      "src/cycle.gd": "const RISING := 2\nconst Ring := 3\nfunc tick():\n\tpass\n",
      "tests/enum_test.gd": "func run(o):\n\to.tick()\n\tprint(Other.RISING, Other.Ring)\n",
    },
    ({ write, asked }) => {
      write({
        "src/reactor.gd": 'extends "base.gd"\nconst KEPT := 1\n',
        "src/base.gd": "const SHEET_SECONDS := 3.0\nfunc in_sheet():\n\treturn true\n",
        "src/cycle.gd": "const OTHER := 2\n",
      });
      assert.deepEqual(asked(), []);
    },
  );
});

test("an array's own assign is no ask, but one of the script that lost it is", () => {
  repo(
    {
      "src/fitter.gd": "func assign(id):\n\tpass\n",
      "src/list.gd": "func f(out, all):\n\tout.assign(all)\n",
      "src/boss.gd":
        'const Fitter := preload("res://src/fitter.gd")\nfunc f():\n\tFitter.assign(1)\n',
    },
    ({ write, asked }) => {
      write({ "src/fitter.gd": "const KEPT := 1\n" });
      assert.deepEqual(
        asked().map(({ file }) => path.basename(file)),
        ["boss.gd"],
      );
    },
  );
});

test("a test that goes away takes its names only from the scripts that load it", () => {
  repo(
    {
      "tests/old_test.gd": "const T := 3\n",
      "tools/probe.gd": "func run(relay):\n\tprint(relay.rule.T)\n",
      "tools/reuse.gd":
        'const Old = preload("res://tests/old_test.gd")\nfunc run():\n\tprint(Old.T)\n',
    },
    ({ root, asked }) => {
      rmSync(path.join(root, SKETCH, "tests/old_test.gd"));
      spawnSync("git", ["add", "-A"], { cwd: root });
      assert.deepEqual(
        asked().map(({ file }) => path.basename(file)),
        ["reuse.gd"],
      );
    },
  );
});

test("a plugin's own word is no ask, but a plugin that mentions the script still breaks", () => {
  const plugins = {
    "addons/kit/own.gd": "func run(x):\n\tx.in_sheet()\n",
    "addons/kit/alias.gd":
      'const Ours := preload("res://src/reactor.gd")\nfunc run():\n\tOurs.in_sheet()\n',
    "addons/kit/bare.gd": 'func run():\n\tpreload("res://src/reactor.gd").in_sheet()\n',
    "addons/kit/made.gd":
      'var ours = load("../../src/reactor.gd").new()\nfunc run():\n\tours.in_sheet()\n',
    "addons/kit/typed.gd": "func run(ours: Reactor):\n\tours.in_sheet()\n",
  };
  const reactor = `class_name Reactor\n${USERS["src/reactor.gd"]}`;
  repo({ ...USERS, "src/reactor.gd": reactor, ...plugins }, ({ write, asked }) => {
    write({ "src/reactor.gd": "class_name Reactor\nconst KEPT := 1\n" });
    const plugged = asked()
      .map(({ file }) => file.slice(SKETCH.length + 1))
      .filter((file) => file.startsWith("addons/"));
    assert.deepEqual(plugged.sort(), [
      "addons/kit/alias.gd",
      "addons/kit/bare.gd",
      "addons/kit/made.gd",
      "addons/kit/typed.gd",
    ]);
  });
});

test("a script nobody ever loaded takes no name from anybody, and a loaded one still does", () => {
  const asker = {
    "src/other.gd": "func run(w, mesh):\n\tprint(w.SHEET, Color.CORAL)\n\tmesh.CORAL = 1\n",
  };
  const gone = (files, names = ["src/fair.gd"]) =>
    repo({ ...asker, "src/fair.gd": "const CORAL := 1\n", ...files }, ({ root, git, asked }) => {
      for (const name of names) rmSync(path.join(root, SKETCH, name));
      git("add", "-A");
      return asked().map(({ name, file }) => `${name} ${path.basename(file)}`);
    });
  const reported = ["CORAL other.gd", "CORAL other.gd"];
  assert.deepEqual(gone({}), []);
  assert.deepEqual(gone({ "src/fairly.gd": "# fair_play\n" }), []);
  for (const [file, text] of [
    ["src/user.gd", 'var made = load("res://src/fair.gd").new()\n'],
    ["src/built.gd", 'const KINDS := ["fair"]\n'],
    ["src/camp.tscn", '[ext_resource path="res://src/fair.gd"]\n'],
    ["tests/fair_test.gd", "# loads fair.gd\n"],
  ])
    assert.deepEqual(gone({ [file]: text }), reported, file);
  assert.deepEqual(
    gone(
      { "src/fair.gd.uid": "uid://abc\n", "src/camp.tscn": '[ext_resource uid="uid://abc"]\n' },
      ["src/fair.gd", "src/fair.gd.uid"],
    ),
    reported,
  );
  for (const line of [
    'load("res://src/fa%s.gd" % kind)',
    'load("res://src/" + kind + ".gd")',
    'load("res://src/fa" + kind + ".gd")',
    'load("res://src/{k}.gd".format({"k": kind}))',
  ])
    assert.deepEqual(gone({ "src/user.gd": `func f(kind):\n\t${line}\n` }), reported, line);
  const elsewhere = 'func f(kind):\n\tload("res://src/camp_%s.gd" % kind)\n';
  assert.deepEqual(gone({ "src/user.gd": elsewhere }), []);
  assert.deepEqual(gone({ "../../scripts/x.mjs": 'const tool = "src/fair.gd";\n' }), reported);
  assert.deepEqual(gone({ "../../scripts/sub/x.py": 'KINDS = ["fair"]\n' }), reported);
  const pair = { "src/tent.gd": 'const Fair := preload("res://src/fair.gd")\n' };
  assert.deepEqual(gone(pair, ["src/fair.gd", "src/tent.gd"]), []);
  assert.deepEqual(
    gone({ ...pair, "src/user.gd": 'load("res://src/tent.gd")\n' }, ["src/fair.gd", "src/tent.gd"]),
    reported,
  );
});

test("asking the script by its own name is reported even when the name lives elsewhere", () => {
  repo(
    {
      "src/a.gd": "const SPAN := 1\n",
      "src/b.gd": "const SPAN := 2\n",
      "tests/a_test.gd": 'const A = preload("res://src/a.gd")\nfunc run():\n\tprint(A.SPAN)\n',
      "tests/b_test.gd": "func run(b):\n\tprint(b.SPAN)\n",
    },
    ({ write, asked }) => {
      write({ "src/a.gd": "const OTHER := 1\n" });
      assert.deepEqual(
        asked().map(({ file }) => path.basename(file)),
        ["a_test.gd"],
      );
    },
  );
});

test("the commit hook stops the commit and says who asks", () => {
  repo(USERS, ({ root, write }) => {
    const hook = path.join(import.meta.dirname, "asked-names.mjs");
    const run = () => spawnSync(process.execPath, [hook], { cwd: root, encoding: "utf8" });
    assert.equal(run().status, 0);
    write({ "src/reactor.gd": "const KEPT := 1\n" });
    const red = run();
    assert.equal(red.status, 1, red.stderr);
    assert.match(red.stderr, /untyped_test\.gd:3/);
  });
});

test("a constant no script declares is found behind a variable, but a dictionary key is not", () => {
  const texts = new Map([
    ["src/reactor.gd", "const KEPT := 1\nenum Phase { RISING }\nvar camp_hub\n"],
    [
      "tests/a_test.gd",
      'func run(sheet, game, primitive):\n\tprint(sheet.SHEET_SECONDS, sheet.KEPT, sheet.RISING)\n\tprint(game.camp_hub.GROUND_R)\n\tprint(primitive.attributes.POSITION, "x.GONE_NAME") # y.GONE_NAME\n',
    ],
    ["addons/kit/ui.gd", "func run(data):\n\tprint(data.REGION_SIZE)\n"],
  ]);
  assert.deepEqual(
    unknownConstants(texts).map(
      ({ file, line, message }) => `${file}:${line} ${message.split(",")[0]}`,
    ),
    [
      "tests/a_test.gd:2 asks for sheet.SHEET_SECONDS",
      "tests/a_test.gd:3 asks for camp_hub.GROUND_R",
    ],
  );
});

// quirk: commits one change on each side and merges them without committing, as the hook sees it.
function merged(files, mine, theirs, byHand, run) {
  repo(files, ({ root, write, git }) => {
    const commit = (message) =>
      git("-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", message);
    git("checkout", "-qb", "trunk");
    write(theirs);
    commit("theirs");
    git("checkout", "-q", "-");
    write(mine);
    commit("mine");
    git(
      "-c",
      "user.name=t",
      "-c",
      "user.email=t@t",
      "merge",
      "-q",
      "--no-ff",
      "--no-commit",
      "trunk",
    );
    write(byHand);
    return run({
      found: askedByMerge(root).map(({ name, file }) => `${name} ${path.basename(file)}`),
      ordinary: stillAsked(root).map(({ name, file }) => `${name} ${path.basename(file)}`),
    });
  });
}

const GAUGE = "const Gauge := 1\nconst KEPT := 2\n";

test("a merge that brings a removal to a new use of the name warns", () => {
  merged(
    { "src/a.gd": GAUGE },
    { "tools/new_use.gd": "func run(a):\n\tprint(a.Gauge)\n" },
    { "src/a.gd": "const KEPT := 2\n" },
    {},
    ({ found }) => assert.deepEqual(found, ["Gauge new_use.gd"]),
  );
});

test("a merge is silent about what came in with the other side", () => {
  merged(
    { "src/a.gd": GAUGE, "tools/probe.gd": "func run(rule):\n\tprint(rule.Gauge)\n" },
    { "src/other.gd": "const MINE := 1\n" },
    { "src/a.gd": "const KEPT := 2\n" },
    {},
    ({ found, ordinary }) => {
      assert.deepEqual(found, []);
      assert.deepEqual(ordinary, ["Gauge probe.gd"]);
    },
  );
});

test("a merge that loses a name by hand warns", () => {
  merged(
    { "src/a.gd": GAUGE, "tools/probe.gd": "func run(a):\n\tprint(a.Gauge)\n" },
    { "src/mine.gd": "const MINE := 1\n" },
    { "src/theirs.gd": "const THEIRS := 1\n" },
    { "src/a.gd": "const KEPT := 2\n" },
    ({ found }) => assert.deepEqual(found, ["Gauge probe.gd"]),
  );
});

test("CLI --constants passes on clean repo and fails with file:line on undeclared constant", () => {
  const script = path.join(import.meta.dirname, "asked-names.mjs");
  repo(
    {
      "src/reactor.gd": "const KEPT := 1\n",
      "tests/ok_test.gd": "func run(sheet):\n\tprint(sheet.KEPT)\n",
    },
    ({ root, write }) => {
      const run = () =>
        spawnSync(process.execPath, [script, "--constants"], { cwd: root, encoding: "utf8" });
      const clean = run();
      assert.equal(clean.status, 0, clean.stderr);
      assert.match(clean.stdout, /0 unknown constants/);

      write({ "tests/bad_test.gd": "func run(sheet):\n\tprint(sheet.BOGUS_CONST)\n" });
      const red = run();
      assert.equal(red.status, 1);
      assert.match(
        red.stderr,
        /sketches\/core-loop\/tests\/bad_test\.gd:2\s+asks for sheet\.BOGUS_CONST/,
      );
    },
  );
});

test("CLI --base checks committed PR removals on synthetic PR merge and fails loud on bad ref", () => {
  const script = path.join(import.meta.dirname, "asked-names.mjs");
  const commit = (git, message) =>
    git("-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", message);
  const sha = (root, ref) =>
    spawnSync("git", ["rev-parse", ref], { cwd: root, encoding: "utf8" }).stdout.trim();
  const prMerge = (files, prChanges, run) =>
    repo(files, ({ root, write, git }) => {
      const baseSha = sha(root, "HEAD");
      git("checkout", "-qb", "pr-head");
      write(prChanges);
      commit(git, "pr work");
      git("checkout", "-q", "-");
      git(
        "-c",
        "user.name=t",
        "-c",
        "user.email=t@t",
        "merge",
        "-q",
        "--no-ff",
        "--no-edit",
        "pr-head",
      );
      return run({ root, baseSha });
    });

  prMerge(
    {
      "src/a.gd": "class_name AlphaA\nconst SPAN := 1\n",
      "src/b.gd": "const SPAN := 2\n",
      "tests/a_test.gd":
        'const A = preload("res://src/a.gd")\nfunc run():\n\tprint(A.SPAN, AlphaA.SPAN)\n',
      "tests/b_test.gd": "func run(b):\n\tprint(b.SPAN)\n",
    },
    { "src/a.gd": "class_name AlphaA\nconst OTHER := 1\n" },
    ({ root, baseSha }) => {
      const red = spawnSync(process.execPath, [script, "--base", baseSha], {
        cwd: root,
        encoding: "utf8",
      });
      assert.equal(red.status, 1, red.stdout + red.stderr);
      assert.match(red.stderr, /a_test\.gd:3/);
      assert.doesNotMatch(red.stderr, /b_test\.gd/);

      const badRef = spawnSync(process.execPath, [script, "--base", "nonexistent_ref_xyz"], {
        cwd: root,
        encoding: "utf8",
      });
      assert.notEqual(badRef.status, 0);
    },
  );

  prMerge(
    {
      "tests/support/h.gd": "static func helper() -> int:\n\treturn 1\n",
      "tests/use_test.gd":
        'const H = preload("res://tests/support/h.gd")\nfunc run():\n\tprint(H.helper())\n',
    },
    { "tests/support/h.gd": "static func other() -> int:\n\treturn 2\n" },
    ({ root, baseSha }) => {
      const red = spawnSync(process.execPath, [script, "--base", baseSha], {
        cwd: root,
        encoding: "utf8",
      });
      assert.equal(red.status, 1, red.stdout + red.stderr);
      assert.match(red.stderr, /use_test\.gd:3/);
    },
  );

  prMerge(
    {
      "src/a.gd": "const SPAN := 1\n",
      "tests/a_test.gd": 'const A = preload("res://src/a.gd")\nfunc run():\n\tprint(A.SPAN)\n',
    },
    {
      "src/a.gd": "const OTHER := 1\n",
      "tests/a_test.gd": 'const A = preload("res://src/a.gd")\nfunc run():\n\tprint(A.OTHER)\n',
    },
    ({ root, baseSha }) => {
      const green = spawnSync(process.execPath, [script, "--base", baseSha], {
        cwd: root,
        encoding: "utf8",
      });
      assert.equal(green.status, 0, green.stderr);
    },
  );
});

function cleanGitEnv() {
  const env = { ...process.env };
  for (const key of Object.keys(env)) if (key.startsWith("GIT_")) delete env[key];
  return env;
}

function traceEvents(traceFile) {
  return readFileSync(traceFile, "utf8")
    .split("\n")
    .filter(Boolean)
    .map((line) => JSON.parse(line));
}

function uploadPackRpcs(events) {
  return events.filter(
    (entry) =>
      entry.event === "child_start" &&
      Array.isArray(entry.argv) &&
      entry.argv.some((arg) => arg.includes("upload-pack")),
  ).length;
}

function tracedBlobs(root, specs, traceFile, baseEnv) {
  const moduleUrl = pathToFileURL(path.join(import.meta.dirname, "asked-names.mjs")).href;
  const code = `import { readFileSync } from "node:fs";
import { blobs } from ${JSON.stringify(moduleUrl)};
const { root, specs } = JSON.parse(readFileSync(0, "utf8"));
process.stdout.write(JSON.stringify([...blobs(root, specs).entries()]));`;
  const ran = spawnSync(process.execPath, ["--input-type=module", "-e", code], {
    cwd: root,
    env: { ...baseEnv, GIT_TRACE2_EVENT: traceFile },
    input: JSON.stringify({ root, specs }),
    encoding: "utf8",
  });
  assert.equal(ran.status, 0, ran.stderr);
  return new Map(JSON.parse(ran.stdout));
}

test("blobs() batch-prefetches missing partial-clone blobs in one upload-pack RPC and preserves raw-OID & stillAsked() parity", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "asked-names-partial-"));
  const env = cleanGitEnv();
  const gitAt = (cwd, ...args) => {
    const ran = spawnSync("git", args, { cwd, env, encoding: "utf8" });
    assert.equal(ran.status, 0, `git ${args.join(" ")}: ${ran.stderr}`);
    return ran.stdout;
  };
  try {
    const bare = path.join(dir, "bare.git");
    const src = path.join(dir, "src");
    mkdirSync(bare, { recursive: true });
    mkdirSync(src, { recursive: true });
    gitAt(bare, "init", "--bare", "-q", "-b", "main");
    gitAt(bare, "config", "uploadpack.allowFilter", "true");
    gitAt(bare, "config", "uploadpack.allowAnySHA1InWant", "true");

    gitAt(src, "init", "-q", "-b", "main");
    const count = 12;
    const files = [];
    const baseContents = new Map();
    for (let i = 0; i < count; i += 1) {
      const name = `mod_${String(i).padStart(2, "0")}.gd`;
      const rel = `${SKETCH}/src/${name}`;
      const body =
        i === 0
          ? "const GONE_CONST := 42\nconst KEPT_00 := 1\n"
          : `const VAL_${String(i).padStart(2, "0")} := ${i + 1}\n`;
      files.push(rel);
      baseContents.set(rel, body);
      const full = path.join(src, rel);
      mkdirSync(path.dirname(full), { recursive: true });
      writeFileSync(full, body);
    }
    const callerFull = path.join(src, SKETCH, "tests/caller_test.gd");
    mkdirSync(path.dirname(callerFull), { recursive: true });
    writeFileSync(
      callerFull,
      'const Mod0 = preload("res://src/mod_00.gd")\nfunc run():\n\tprint(Mod0.GONE_CONST)\n',
    );
    gitAt(src, "add", "-A");
    gitAt(src, "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "base");
    const baseSha = gitAt(src, "rev-parse", "HEAD").trim();

    const oidByFile = new Map();
    for (const line of gitAt(src, "ls-tree", "-r", baseSha, "--", `${SKETCH}/src`)
      .trim()
      .split("\n")) {
      const [meta, rel] = line.split("\t");
      const oid = meta.split(/\s+/)[2];
      oidByFile.set(rel, oid);
    }
    assert.equal(oidByFile.size, count);

    for (let i = 0; i < count; i += 1) {
      const rel = files[i];
      const nextBody =
        i === 0
          ? "const KEPT_00 := 2\n"
          : `const VAL_${String(i).padStart(2, "0")} := ${i + 101}\n`;
      writeFileSync(path.join(src, rel), nextBody);
    }
    gitAt(src, "add", "-A");
    gitAt(src, "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "edit all 12");
    const bareUrl = pathToFileURL(bare).href;
    gitAt(src, "push", "-q", bareUrl, "HEAD:refs/heads/main");

    const clientA = path.join(dir, "client-a");
    const clientB = path.join(dir, "client-b");
    const clientC = path.join(dir, "client-c");
    gitAt(dir, "clone", "-q", "--filter=blob:none", bareUrl, clientA);
    gitAt(dir, "clone", "-q", "--filter=blob:none", bareUrl, clientB);
    gitAt(dir, "clone", "-q", "--filter=blob:none", bareUrl, clientC);
    // quirk: disable auto-maintenance on clientA so raw git cat-file does not detach a background process during cleanup.
    gitAt(clientA, "config", "gc.auto", "0");
    gitAt(clientA, "config", "maintenance.auto", "false");

    const nonexistentSpec = `${baseSha}:${SKETCH}/src/does_not_exist.gd`;
    const specs = [...files.map((rel) => `${baseSha}:${rel}`), nonexistentSpec];

    const traceA = path.join(dir, "trace-a.jsonl");
    const baseline = spawnSync("git", ["cat-file", "--batch"], {
      cwd: clientA,
      env: { ...env, GIT_TRACE2_EVENT: traceA },
      input: `${specs.join("\n")}\n`,
      encoding: "utf8",
    });
    assert.equal(baseline.status, 0, baseline.stderr);
    assert.equal(uploadPackRpcs(traceEvents(traceA)), count);

    const traceB = path.join(dir, "trace-b.jsonl");
    const fetched = tracedBlobs(clientB, specs, traceB, env);
    assert.equal(uploadPackRpcs(traceEvents(traceB)), 1);
    assert.equal(fetched.size, count);
    assert.equal(fetched.has(nonexistentSpec), false);
    for (const rel of files) {
      assert.equal(fetched.get(`${baseSha}:${rel}`), baseContents.get(rel));
    }

    const found = stillAsked(clientB, { old: baseSha, target: "HEAD" });
    assert.deepEqual(
      found.map(({ name, from, file, line }) => `${name} ${from} ${file}:${line}`),
      [`GONE_CONST ${SKETCH}/src/mod_00.gd ${SKETCH}/tests/caller_test.gd:3`],
    );

    const rawOids = files.map((rel) => oidByFile.get(rel));
    const traceC = path.join(dir, "trace-c.jsonl");
    const fetchedRaw = tracedBlobs(clientC, rawOids, traceC, env);
    assert.equal(uploadPackRpcs(traceEvents(traceC)), 1);
    assert.equal(fetchedRaw.size, count);
    for (const rel of files) {
      assert.equal(fetchedRaw.get(oidByFile.get(rel)), baseContents.get(rel));
    }
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("blobs() performs zero fetch or ls-tree calls on non-promisor offline repos", () => {
  const env = cleanGitEnv();
  const initial = {
    "src/one.gd": "const ONE := 1\n",
    "src/two.gd": "const TWO := 2\n",
  };
  repo(initial, ({ root, write, git }) => {
    const baseSha = spawnSync("git", ["rev-parse", "HEAD"], {
      cwd: root,
      env,
      encoding: "utf8",
    }).stdout.trim();
    write({ "src/one.gd": "const ONE := 11\n", "src/two.gd": "const TWO := 22\n" });
    git("-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "second");
    const specs = [
      `${baseSha}:${SKETCH}/src/one.gd`,
      `${baseSha}:${SKETCH}/src/two.gd`,
      `${baseSha}:${SKETCH}/src/missing.gd`,
    ];
    const direct = blobs(root, specs);
    assert.equal(direct.size, 2);
    assert.equal(direct.get(specs[0]), initial["src/one.gd"]);
    assert.equal(direct.get(specs[1]), initial["src/two.gd"]);

    const traceDir = mkdtempSync(path.join(os.tmpdir(), "asked-names-trace-"));
    try {
      const traceFile = path.join(traceDir, "trace.jsonl");
      const traced = tracedBlobs(root, specs, traceFile, env);
      assert.equal(traced.size, 2);
      assert.equal(traced.get(specs[0]), initial["src/one.gd"]);
      assert.equal(traced.get(specs[1]), initial["src/two.gd"]);
      const events = traceEvents(traceFile);
      const commands = events.filter((e) => e.event === "cmd_name").map((e) => e.name);
      assert.equal(uploadPackRpcs(events), 0);
      assert.equal(commands.includes("fetch"), false);
      assert.equal(commands.includes("ls-tree"), false);
    } finally {
      rmSync(traceDir, { recursive: true, force: true });
    }
  });
});

test("blobs() asks git for many files of one commit by their ids, not by their paths", () => {
  const names = Array.from({ length: 60 }, (_, i) => `src/many ${i}.gd`);
  repo(Object.fromEntries(names.map((name, i) => [name, `const N := ${i}\n`])), ({ root }) => {
    const specs = [...names, "src/missing.gd", names[0]].map((name) => `HEAD:${SKETCH}/${name}`);
    const seen = path.join(root, "seen.txt");
    const real = spawnSync("which", ["git"], { encoding: "utf8" }).stdout.trim();
    const bin = path.join(root, "bin");
    mkdirSync(bin);
    writeFileSync(
      path.join(bin, "git"),
      `#!/bin/sh\nif [ "$1" = cat-file ]; then tee -a '${seen}' | '${real}' "$@"; else exec '${real}' "$@"; fi\n`,
      { mode: 0o755 },
    );
    const before = process.env.PATH;
    process.env.PATH = `${bin}${path.delimiter}${before}`;
    let texts;
    try {
      texts = blobs(root, specs);
    } finally {
      process.env.PATH = before;
    }
    assert.deepEqual(
      [...texts],
      names.map((name, i) => [`HEAD:${SKETCH}/${name}`, `const N := ${i}\n`]),
    );
    const byPath = readFileSync(seen, "utf8")
      .split("\n")
      .filter((line) => line.includes(":"));
    assert.deepEqual(byPath, [`HEAD:${SKETCH}/src/missing.gd`]);
  });
});

test("a name that a parent class still gives is not reported, in the index and in a commit", () => {
  const files = {
    "src/base_foe.gd": "class_name BaseFoe\nextends Node3D\nconst OTHER := 1\n",
    "src/foe.gd": "class_name Foe extends BaseFoe\nfunc roar() -> void:\n\tpass\n",
    "tests/foe_test.gd": "func run():\n\tFoe.roar()\n",
  };
  const without = "class_name Foe extends BaseFoe\n";
  const parentOf = (name) => `class_name ${name}\nextends Node3D\nfunc roar() -> void:\n\tpass\n`;
  for (const [parent, hits] of [
    ["BaseFoe", 0],
    ["BaseFoeTwo", 1],
  ]) {
    repo(files, ({ root, write, git }) => {
      // quirk: a person's own git settings must not change what a search prints.
      git("config", "grep.lineNumber", "true");
      write({ "src/foe.gd": without, "src/base_foe.gd": parentOf(parent) });
      const staged = stillAsked(root).length;
      git("-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "second");
      const committed = stillAsked(root, { old: "HEAD^", target: "HEAD" }).length;
      assert.deepEqual([staged, committed], [hits, hits], parent);
    });
  }
});

test("a bought-in plugin is asked only about its own names, and our scripts about all", () => {
  const ask = "func run(thing):\n\treturn thing.in_sheet()\n";
  const files = {
    "src/reactor.gd": REACTOR,
    "addons/plugin/dock.gd": ask,
    "addons/plugin/part.gd": "func own_part():\n\tpass\n",
    "addons/plugin/user.gd": "func run(thing):\n\tthing.own_part()\n",
  };
  const askers = (found) => found.map(({ file }) => file.slice(SKETCH.length + 1));
  repo(files, ({ write, asked }) => {
    write({ "src/reactor.gd": "const KEPT := 1\n" });
    assert.deepEqual(askers(asked()), []);
    write({ "src/mine.gd": ask });
    assert.deepEqual(askers(asked()), ["src/mine.gd"]);
  });
  repo(files, ({ write, asked }) => {
    write({ "addons/plugin/part.gd": "func other():\n\tpass\n" });
    assert.deepEqual(askers(asked()), ["addons/plugin/user.gd"]);
  });
});
