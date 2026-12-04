import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import {
  chmodSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  realpathSync,
  rmSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { REPO_ROOT, git } from "./lib/git.mjs";
import { brokenRefs, codeRefs, main } from "./registry-refs.mjs";

const cli = path.join(path.dirname(fileURLToPath(import.meta.url)), "registry-refs.mjs");
const FOLD = path.join(REPO_ROOT, "sketches/core-loop/tools/fold_registry.py");

const SOURCES = {
  "src/combat/crew.gd":
    'extends Node\n\nstatic func _parts() -> Array:\n\treturn []\n\n@warning_ignore("unused") static func _bare() -> void:\n\tpass\n\nfunc dress(x) -> void:\n\tpass\n\nconst PARTS := [\n]\n',
  "tools/blender/crew.py": "import bpy\n\ndef build(scene):\n    return scene\n",
  "tools/tripo/README.md": "how\n",
};

const fold = (dir) => {
  const run = spawnSync("python3", [FOLD, "--root", dir], { encoding: "utf8" });
  assert.equal(run.status, 0, run.stderr);
};

function scratch(fragments, sources = SOURCES, { repo = true, legacy = [] } = {}) {
  const dir = realpathSync(mkdtempSync(path.join(os.tmpdir(), "registry-refs-")));
  for (const [rel, text] of Object.entries(sources)) {
    mkdirSync(path.dirname(path.join(dir, rel)), { recursive: true });
    writeFileSync(path.join(dir, rel), text);
  }
  mkdirSync(path.join(dir, "assets/registry.d"), { recursive: true });
  for (const [name, doc] of Object.entries(fragments))
    writeFileSync(
      path.join(dir, "assets/registry.d", name),
      typeof doc === "string" ? doc : JSON.stringify(doc),
    );
  const rows = Object.values(fragments).flatMap((doc) =>
    Array.isArray(doc?.assets) ? doc.assets : [],
  );
  for (const asset of [...rows, ...legacy])
    if (typeof asset?.path === "string" && asset.path.startsWith("res://assets/")) {
      const file = path.join(dir, asset.path.slice("res://".length));
      mkdirSync(path.dirname(file), { recursive: true });
      writeFileSync(file, "fixture");
    }
  writeFileSync(path.join(dir, "assets/registry.json"), JSON.stringify({ assets: legacy }));
  if (rows.length > 0 && rows.every((r) => r && typeof r === "object")) fold(dir);
  if (repo) {
    git(["init", "-q"], { cwd: dir });
    git(["add", "."], { cwd: dir });
  }
  return dir;
}

const row = (id, loader, provenance = { recipe: "tools/blender/crew.py" }) => ({
  id,
  path: `res://assets/models/${id}.glb`,
  ships: true,
  loader,
  provenance,
});

const quiet = () => {
  const out = [];
  const err = [];
  return { out, err, io: { log: (l) => out.push(l), error: (l) => err.push(l) } };
};

test("codeRefs reads a leading path, a res:// path and a path:function, and leaves free text", () => {
  assert.deepEqual(codeRefs("src/a.gd:_parts (the cast)"), [
    { token: "src/a.gd:_parts", file: "src/a.gd", name: "_parts" },
  ]);
  assert.deepEqual(codeRefs("res://src/a.gd"), [
    { token: "res://src/a.gd", file: "src/a.gd", name: null },
  ]);
  assert.deepEqual(codeRefs("contraptions.gd _skin_views"), [
    { token: "contraptions.gd", file: "contraptions.gd", name: null },
  ]);
  for (const free of [
    "none (route proof; foot origin)",
    "park_recipes",
    "W47-GRAPPLE-CODE rig",
    "",
    undefined,
    3,
  ])
    assert.deepEqual(codeRefs(free), [], String(free));
});

test("codeRefs reads every later word that holds a / and ends in a file name, and leaves prose", () => {
  assert.deepEqual(codeRefs("src/a.gd, src/b.gd"), [
    { token: "src/a.gd", file: "src/a.gd", name: null },
    { token: "src/b.gd", file: "src/b.gd", name: null },
  ]);
  assert.deepEqual(
    codeRefs("src/a.gd:BASE (loaded by src/b.gd:_dress; rows in res://assets/c.glb.)"),
    [
      { token: "src/a.gd:BASE", file: "src/a.gd", name: "BASE" },
      { token: "src/b.gd:_dress", file: "src/b.gd", name: "_dress" },
      { token: "res://assets/c.glb", file: "assets/c.glb", name: null },
    ],
  );
  assert.deepEqual(codeRefs("none (route proof) through tools/x.py:12"), [
    { token: "tools/x.py:12", file: "tools/x.py", name: "12" },
  ]);
  assert.deepEqual(
    codeRefs(
      "src/a.gd dropped/held, branch claude/thread-x, textures/%s.webp, res://assets/*.glb, https://x.org/a.png, PARK.md 1.0 rotation.z src/ world_one/ /",
    ),
    [{ token: "src/a.gd", file: "src/a.gd", name: null }],
  );
});

test("a registry whose loaders and generators all name code that exists passes", () => {
  const dir = scratch({
    "a.json": {
      assets: [
        row("a", "src/combat/crew.gd:_parts"),
        row("b", "src/combat/crew.gd:_bare (annotated)"),
        row("c", "res://src/combat/crew.gd:dress", { recipe: "tools/tripo/README.md" }),
        row("d", "none (route proof)", { recipe: "tools/blender/crew.py:build" }),
        { ...row("e", "src/combat/crew.gd"), recipe: "tools/blender/crew.py" },
        row("f", "src/combat/crew.gd", { helper: "tools/blender/crew.py build()", note: "x" }),
        row("g", "src/combat/crew.gd:PARTS (a constant)"),
        row(
          "h",
          "none yet (src/combat/crew.gd:dress will load it, as res://src/combat/crew.gd does)",
          {
            recipe: "tools/blender/crew.py, then tools/blender/crew.py:build",
          },
        ),
      ],
    },
  });
  try {
    const { counts, findings } = brokenRefs(dir);
    assert.deepEqual(findings, []);
    assert.deepEqual(counts, { rows: 8, loaders: 7, generators: 9 });
    const { out, io } = quiet();
    assert.equal(main(["--project", dir], io), 0);
    assert.match(out.at(-1), /^registry refs: PASS, 8 rows, 7 path loaders, 9 path generators$/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("each wrong loader or generator is a finding and the command exits 1", () => {
  const dir = scratch({
    "a.json": {
      assets: [
        row("gone", "src/combat/gone.gd:_parts"),
        row("typo", "scr/combat/crew.gd (a folder typed wrong)"),
        row("bare", "crew.gd _parts"),
        row("nofunc", "src/combat/crew.gd:_missing"),
        row("line", "src/combat/crew.gd:440"),
        row("lines", "src/combat/crew.gd:38-40 (a range)"),
        row("goneline", "src/combat/gone.gd:44"),
        row("genline", "src/combat/crew.gd", { recipe: "tools/blender/crew.py:12" }),
        row("noconst", "src/combat/crew.gd:SHELLS"),
        row("later", "src/combat/crew.gd (beside src/combat/gone.gd:_x and tools/old.py.)"),
        row("latergen", "src/combat/crew.gd", {
          recipe: "tools/blender/crew.py, then tools/blender/crew.py:shape",
        }),
        row("folder", "src/combat"),
        row("escape", "../outside.gd"),
        row("mdfunc", "src/combat/crew.gd", { recipe: "tools/tripo/README.md:how" }),
        row("pydef", "src/combat/crew.gd", { recipe: "tools/blender/crew.py:shape" }),
        row("gen", "src/combat/crew.gd", { recipe: "tools/blender/old.py" }),
        row("helper", "src/combat/crew.gd", { helper: "tools/blender/polish.py (bevel)" }),
        { ...row("top", "src/combat/crew.gd"), recipe: "tools/blender/old.py" },
        row("loose", "src/combat/loose.gd"),
      ],
    },
  });
  try {
    writeFileSync(path.join(dir, "src/combat/loose.gd"), "func a() -> void:\n\tpass\n");
    const { findings } = brokenRefs(dir);
    assert.deepEqual(findings, [
      "a.json gone: loader src/combat/gone.gd:_parts names a file that git does not track",
      "a.json typo: loader scr/combat/crew.gd names a file that git does not track",
      "a.json bare: loader crew.gd names a file that git does not track",
      "a.json nofunc: loader src/combat/crew.gd:_missing names _missing, which the file does not define",
      "a.json line: loader src/combat/crew.gd:440 names line 440, which goes stale; name the function or constant instead",
      "a.json lines: loader src/combat/crew.gd:38-40 names line 38-40, which goes stale; name the function or constant instead",
      "a.json goneline: loader src/combat/gone.gd:44 names line 44, which goes stale; name the function or constant instead",
      "a.json genline: provenance.recipe tools/blender/crew.py:12 names line 12, which goes stale; name the function or constant instead",
      "a.json noconst: loader src/combat/crew.gd:SHELLS names SHELLS, which the file does not define",
      "a.json later: loader src/combat/gone.gd:_x names a file that git does not track",
      "a.json later: loader tools/old.py names a file that git does not track",
      "a.json latergen: provenance.recipe tools/blender/crew.py:shape names shape, which the file does not define",
      "a.json folder: loader src/combat names a folder, not a file",
      "a.json escape: loader ../outside.gd lies outside the project",
      "a.json mdfunc: provenance.recipe tools/tripo/README.md:how names a function in a .md file",
      "a.json pydef: provenance.recipe tools/blender/crew.py:shape names shape, which the file does not define",
      "a.json gen: provenance.recipe tools/blender/old.py names a file that git does not track",
      "a.json helper: provenance.helper tools/blender/polish.py names a file that git does not track",
      "a.json top: recipe tools/blender/old.py names a file that git does not track",
      "a.json loose: loader src/combat/loose.gd names a file that git does not track",
    ]);
    const { out, io } = quiet();
    assert.equal(main(["--project", dir], io), 1);
    assert.match(out.at(-1), /^registry refs: FAIL \(20\)/);
    const r = spawnSync(process.execPath, [cli, "--project", dir], { encoding: "utf8" });
    assert.equal(r.status, 1, r.stderr);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a constant counts only at the top of the file, so a function's local const is not a declaration", () => {
  const crew =
    SOURCES["src/combat/crew.gd"] +
    '\nfunc f() -> void:\n\tconst LOCAL := 1\n\n@warning_ignore("unused") const NOTED := 2\n';
  const dir = scratch(
    {
      "a.json": {
        assets: [
          row("local", "src/combat/crew.gd:LOCAL"),
          row("top", "src/combat/crew.gd:PARTS"),
          row("noted", "src/combat/crew.gd:NOTED"),
        ],
      },
    },
    { ...SOURCES, "src/combat/crew.gd": crew },
  );
  try {
    assert.deepEqual(brokenRefs(dir).findings, [
      "a.json local: loader src/combat/crew.gd:LOCAL names LOCAL, which the file does not define",
    ]);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a tracked file left out of a sparse checkout still exists, and its functions are read from git", () => {
  const dir = scratch({
    "a.json": {
      assets: [
        row("a", "src/combat/crew.gd:_parts", { recipe: "tools/blender/crew.py:build" }),
        row("b", "src/combat/crew.gd:_missing"),
      ],
    },
  });
  try {
    rmSync(path.join(dir, "src"), { recursive: true });
    rmSync(path.join(dir, "tools"), { recursive: true });
    assert.deepEqual(brokenRefs(dir).findings, [
      "a.json b: loader src/combat/crew.gd:_missing names _missing, which the file does not define",
    ]);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a project outside any git repository exits 2 and checks nothing", () => {
  const dir = scratch({ "a.json": { assets: [row("a", "src/combat/crew.gd")] } }, SOURCES, {
    repo: false,
  });
  try {
    const r = spawnSync(process.execPath, [cli, "--project", dir], {
      encoding: "utf8",
      env: { ...process.env, GIT_CEILING_DIRECTORIES: path.dirname(dir) },
    });
    assert.equal(r.status, 2, r.stdout);
    assert.equal(r.stdout, "");
    assert.match(r.stderr, /the registry could not be read, so nothing is checked: git ls-files/);
    git(["init", "-q"], { cwd: dir });
    const { err, io } = quiet();
    assert.equal(main(["--project", dir], io), 2);
    assert.match(err[0], /git tracks no file under/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a folded row with no fragment, a stale fold, a failed fold and an untracked asset are findings", () => {
  const frag = {
    "a.json": { assets: [row("a", "src/combat/crew.gd"), row("b", "src/combat/crew.gd")] },
  };
  const legacy = { ...row("legacy", "src/combat/crew.gd") };
  const stale =
    "assets/registry.json: fold_registry: ERROR assets/registry.json differs from its fragments folded again; run tools/fold_registry.py";
  const cases = [
    [
      "a row only in the folded file",
      { legacy: [legacy] },
      () => {},
      ["assets/registry.json legacy: has no fragment in assets/registry.d"],
    ],
    [
      "a fragment changed and not folded",
      {},
      (dir) =>
        writeFileSync(
          path.join(dir, "assets/registry.d/a.json"),
          JSON.stringify({
            assets: [
              { ...row("a", "src/combat/crew.gd"), ships: false },
              row("b", "src/combat/crew.gd"),
            ],
          }),
        ),
      [stale],
    ],
    [
      "the folded file edited by hand",
      {},
      (dir) => {
        const file = path.join(dir, "assets/registry.json");
        writeFileSync(file, readFileSync(file, "utf8").replace('"ships": true', '"ships": false'));
      },
      [stale],
    ],
    [
      "a fragment the fold refuses",
      {},
      (dir) =>
        writeFileSync(
          path.join(dir, "assets/registry.d/b.json"),
          JSON.stringify({ assets: [{ ...row("b", "src/combat/crew.gd"), ships: false }] }),
        ),
      ["assets/registry.json: fold_registry: ERROR duplicate id: b (b.json)"],
    ],
    [
      "an asset git does not track",
      {},
      (dir) => {
        git(["rm", "-q", "--cached", "assets/models/b.glb"], { cwd: dir });
        rmSync(path.join(dir, "assets/models/b.glb"));
      },
      ["a.json b: path res://assets/models/b.glb names a file that git does not track"],
    ],
  ];
  for (const [label, options, change, want] of cases) {
    const dir = scratch(frag, SOURCES, options);
    try {
      change(dir);
      assert.deepEqual(brokenRefs(dir).findings, want, label);
      const { out, io } = quiet();
      assert.equal(main(["--project", dir], io), 1, label);
      assert.match(out.at(-1), /^registry refs: FAIL \(1\)/, label);
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  }
});

test("a fold that cannot run or gives no verdict exits 2 and checks nothing", () => {
  const dir = scratch({ "a.json": { assets: [row("a", "src/combat/crew.gd")] } });
  const bin = realpathSync(mkdtempSync(path.join(os.tmpdir(), "registry-refs-bin-")));
  try {
    symlinkSync(path.join(git(["--exec-path"]), "git"), path.join(bin, "git"));
    const run = () =>
      spawnSync(process.execPath, [cli, "--project", dir], {
        encoding: "utf8",
        env: { ...process.env, PATH: bin },
      });
    const cases = [
      ["no python3", null, /tools\/fold_registry\.py could not run: .*ENOENT/],
      ["no verdict", "exit 0", /exited 0 without its PASS line/],
      ["killed", "kill -9 $$", /was stopped by SIGKILL/],
    ];
    for (const [label, body, reason] of cases) {
      rmSync(path.join(bin, "python3"), { force: true });
      if (body !== null) {
        writeFileSync(path.join(bin, "python3"), `#!/bin/sh\n${body}\n`);
        chmodSync(path.join(bin, "python3"), 0o755);
      }
      const r = run();
      assert.equal(r.status, 2, `${label}: ${r.stdout}${r.stderr}`);
      assert.equal(r.stdout, "", label);
      assert.match(r.stderr, /the registry could not be read, so nothing is checked/, label);
      assert.match(r.stderr, reason, label);
    }
    writeFileSync(path.join(bin, "python3"), "#!/bin/sh\nexit 4\n");
    const silent = run();
    assert.equal(silent.status, 1, silent.stderr);
    assert.match(
      silent.stdout,
      /^assets\/registry\.json: tools\/fold_registry\.py --check exited 4 and said nothing$/m,
    );
  } finally {
    rmSync(dir, { recursive: true, force: true });
    rmSync(bin, { recursive: true, force: true });
  }
});

test("a registry that cannot be read or holds nothing to check fails with exit 2", () => {
  const one = { "a.json": { assets: [row("a", "src/combat/crew.gd")] } };
  const cases = {
    "no folded file": [one, /ENOENT/, null],
    "folded file not a registry": [
      one,
      /assets\/registry\.json: expected an object with an assets array/,
      { rows: [] },
    ],
    "folded file empty": [one, /assets\/registry\.json holds no asset row/, { assets: [] }],
    "folded file bad json": [one, /JSON/, "{"],
    "folded row without an id": [
      one,
      /assets\/registry\.json: an asset row is not an object with an id or a path/,
      { assets: [{ class: "x" }] },
    ],
    "no folder": [null, /ENOENT/],
    "no fragment": [{}, /holds no \.json file/],
    "no row": [{ "a.json": { assets: [] } }, /holds no asset row/],
    "not a fragment": [
      { "a.json": { rows: [] } },
      /a\.json: expected an object with an assets array/,
    ],
    "bad json": [{ "a.json": "{" }, /JSON/],
    "row not an object": [{ "a.json": { assets: [3] } }, /an asset row is not an object/],
    "no path loader": [
      { "a.json": { assets: [row("a", "none (route proof)")] } },
      /no row in assets\/registry\.d names a loader by path/,
    ],
    "no path generator": [
      { "a.json": { assets: [row("a", "src/combat/crew.gd", { recipe: "authored" })] } },
      /no row in assets\/registry\.d names a generator by path/,
    ],
  };
  for (const [label, [fragments, reason, folded]] of Object.entries(cases)) {
    const dir = scratch(fragments ?? {});
    try {
      if (fragments === null) rmSync(path.join(dir, "assets/registry.d"), { recursive: true });
      const registry = path.join(dir, "assets/registry.json");
      if (folded === null) rmSync(registry);
      else if (folded !== undefined)
        writeFileSync(registry, typeof folded === "string" ? folded : JSON.stringify(folded));
      assert.throws(() => brokenRefs(dir), reason, label);
      const { out, err, io } = quiet();
      assert.equal(main(["--project", dir], io), 2, label);
      assert.deepEqual(out, [], label);
      assert.match(err[0], /the registry could not be read, so nothing is checked/, label);
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  }
});

test("an unknown argument exits 2 and checks nothing", () => {
  const { out, err, io } = quiet();
  assert.equal(main(["--projct", "x"], io), 2);
  assert.equal(main(["--project"], io), 2);
  assert.deepEqual(out, []);
  assert.match(err[0], /^usage: node scripts\/registry-refs\.mjs/);
});

test("every row of the game's registry names a loader and a generator that exist", () => {
  const { out, err, io } = quiet();
  const code = main([], io);
  assert.deepEqual(err, []);
  assert.equal(code, 0, out.join("\n"));
  assert.match(out.at(-1), /^registry refs: PASS, [1-9]\d* rows, [1-9]\d* path loaders/);
});
