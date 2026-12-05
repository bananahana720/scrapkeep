import test from "node:test";
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { planHookChecks } from "../hooks/pre-push.mjs";
import { cwdDecidesRepository, git } from "../lib/git.mjs";
import { CITATION_CASE, citedPages, classifyAffected, diffFiles, treeFiles } from "./affected.mjs";

const affectedScript = path.join(path.dirname(fileURLToPath(import.meta.url)), "affected.mjs");

test("full mode and empty changed-file list fail safe to full suite", () => {
  assert.deepEqual(classifyAffected([], { full: true }), {
    full: true,
    lint: true,
    docs: true,
    node: true,
    web: true,
    godot: true,
    godot_shards: 1,
    godot_matrix: "[1]",
    changedCount: 0,
  });
  assert.equal(classifyAffected([]).full, true);
  assert.equal(classifyAffected([]).godot_shards, 1);
  assert.equal(classifyAffected([]).godot_matrix, "[1]");
});

test("docs-only change skips web build and godot tests", () => {
  const res = classifyAffected(["project-guide/handoff/STATE.md", "README.md"]);
  assert.equal(res.lint, true);
  assert.equal(res.docs, true);
  assert.equal(res.node, false);
  assert.equal(res.web, false);
  assert.equal(res.godot, false);
  assert.equal(res.godot_shards, 1);
  assert.equal(res.godot_matrix, "[1]");
});

test("a change to the structure sweep's data files or its checker runs the docs check", () => {
  for (const file of [
    "project-guide/handoff/shared/structure-sweep/pool.tsv",
    "project-guide/handoff/shared/structure-sweep/units.tsv",
    "scripts/structure-sweep.mjs",
  ])
    assert.equal(classifyAffected([file]).docs, true, file);
});

test("godot sketch change triggers godot and node tests without web build", () => {
  const small = classifyAffected(["sketches/core-loop/src/ui/badge.gd"]);
  assert.equal(small.godot, true);
  assert.equal(small.node, true);
  assert.equal(small.web, false);
  assert.equal(small.docs, false);
  assert.equal(small.godot_shards, 1);
  assert.equal(small.godot_matrix, "[1]");

  const hub = classifyAffected(["sketches/core-loop/src/game.gd"]);
  assert.equal(hub.godot, true);
  assert.equal(hub.godot_shards, 2);
  assert.equal(hub.godot_matrix, "[1, 2]");

  const park = classifyAffected(["sketches/core-loop/assets/park/park_dam/lines.json"]);
  assert.equal(park.godot, true);
  assert.equal(park.godot_shards, 2);
  assert.equal(park.godot_matrix, "[1, 2]");

  const sevenFiles = Array.from({ length: 7 }, (_, i) => `sketches/core-loop/src/ui/item_${i}.gd`);
  assert.equal(classifyAffected(sevenFiles).godot_shards, 1);
  assert.equal(classifyAffected(sevenFiles).godot_matrix, "[1]");

  const eightFiles = Array.from({ length: 8 }, (_, i) => `sketches/core-loop/src/ui/item_${i}.gd`);
  assert.equal(classifyAffected(eightFiles).godot_shards, 2);
  assert.equal(classifyAffected(eightFiles).godot_matrix, "[1, 2]");
});

test("sitting-kit and weekly.mjs trigger node and docs surfaces", () => {
  assert.equal(classifyAffected(["project-guide/handoff/sitting-kit/serve.mjs"]).node, true);
  assert.equal(classifyAffected(["scripts/gate/weekly.mjs"]).docs, true);
});

test("agent configs, hooks, codex definitions, and check-agents.mjs trigger docs surface", () => {
  for (const file of [
    ".agents/hooks.json",
    ".agents/hooks/safety-gate.mjs",
    ".claude/settings.json",
    ".codex/agents/scrapkeep-writer.toml",
    "scripts/check-agents.mjs",
  ]) {
    const res = classifyAffected([file]);
    assert.equal(res.docs, true, `Expected docs=true for ${file}`);
    assert.equal(res.lint, true, `Expected lint=true for ${file}`);
    assert.equal(res.godot, false, `Expected godot=false for ${file}`);
    assert.equal(res.web, false, `Expected web=false for ${file}`);
  }
});

test("citedPages reads the repository path of every page the citation case checks, and fails on a case with no list", () => {
  const pages = citedPages();
  assert.ok(pages.includes("docs/art/reference/MOTION-SPEC.md"), pages.join(", "));
  assert.ok(pages.includes("sketches/core-loop/design-v3/PILOT-CLIPS.md"), pages.join(", "));
  assert.deepEqual(
    pages.filter((page) => page.includes("res://") || page.includes("..")),
    [],
  );
  assert.deepEqual(
    citedPages(
      'const X := 1\nconst CITING: Array[String] = [\n\t"res://../../docs/x.md",\n\t"res://src/a.gd",\n]\nconst Y := ["res://src/b.gd"]\n',
    ),
    ["docs/x.md", "sketches/core-loop/src/a.gd"],
  );
  for (const text of [
    "no list",
    "",
    "const CITING: Array[String] = [\n]\n",
    'const CITED: Array[String] = [\n\t"res://src/a.gd",\n]\n',
  ])
    assert.throws(
      () => citedPages(text),
      new RegExp(`${CITATION_CASE.replaceAll(".", "\\.")} has no CITING list`),
      JSON.stringify(text),
    );
  for (const bad of ["'res://design-v3/A.md',", '"design-v3/A.md",'])
    assert.throws(
      () => citedPages(`const CITING: Array[String] = [\n\t"res://src/a.gd",\n\t${bad}\n]\n`),
      new RegExp(`cannot read: ${bad.replaceAll(".", "\\.")}`),
      bad,
    );
});

test("a cited page outside the sketch runs the godot and node tests that check its citations", () => {
  const outside = citedPages().filter((page) => !page.startsWith("sketches/core-loop/"));
  assert.ok(outside.length > 0);
  for (const page of outside) {
    const res = classifyAffected([page]);
    assert.equal(res.godot, true, page);
    assert.equal(res.node, true, page);
    assert.equal(res.godot_shards, 1, page);
  }
  assert.equal(classifyAffected(["docs/x.md"], { cited: ["docs/x.md"] }).godot, true);
  assert.equal(classifyAffected(["docs/x.md"], { cited: ["docs/x.md"] }).node, true);
  assert.equal(classifyAffected(["docs/x.md"], { cited: [] }).godot, false);
  assert.equal(classifyAffected(["docs/x.md"], { cited: [] }).node, false);
});

test("a change under .agents/ runs the node tests that read it", () => {
  for (const file of [
    ".agents/skills/scrapkeep-verify-formal/references/coverage.md",
    ".agents/skills/scrapkeep-verify-formal/models/RunFlow.tla",
    ".agents/hooks/safety-gate.mjs",
    ".agents/hooks.json",
  ])
    assert.equal(classifyAffected([file]).node, true, file);
  for (const file of ["agents/hooks.json", "docs/.agents/x.md"])
    assert.equal(classifyAffected([file]).node, false, file);
});

test("browser proof change triggers web build and node tests without godot", () => {
  const res = classifyAffected(["src/orchard/simulation.js"]);
  assert.equal(res.web, true);
  assert.equal(res.node, true);
  assert.equal(res.godot, false);
});

test("CLI --stdin writes github-output and rejects unknown arguments", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "affected-test-"));
  const out = path.join(tmp, "out.txt");
  try {
    const ran = spawnSync(process.execPath, [affectedScript, "--stdin", "--github-output", out], {
      input: "sketches/core-loop/src/game.gd\nREADME.md\n",
      encoding: "utf8",
    });
    assert.equal(ran.status, 0, ran.stderr);
    const parsed = JSON.parse(ran.stdout.trim());
    assert.equal(parsed.godot, true);
    assert.equal(parsed.docs, true);
    assert.equal(parsed.web, false);
    assert.match(readFileSync(out, "utf8"), /godot=true/);
    assert.match(readFileSync(out, "utf8"), /godot_shards=2/);
    assert.match(readFileSync(out, "utf8"), /godot_matrix=\[1, 2\]/);

    const bad = spawnSync(process.execPath, [affectedScript, "--bogus"], { encoding: "utf8" });
    assert.equal(bad.status, 2);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("a changed path gone from the tree selects the docs check, in CI and in the pre-push hook", () => {
  for (const file of ["scripts/linked.mjs", "sketches/core-loop/tools/linked.gd"]) {
    assert.equal(classifyAffected([file], { exists: () => false }).docs, true, file);
    assert.equal(planHookChecks([file], () => false).hasDocsOrPkg, true, file);
    assert.equal(classifyAffected([file], { exists: () => true }).docs, false, file);
    assert.equal(planHookChecks([file], () => true).hasDocsOrPkg, false, file);
  }
});

function selector(cwd, input) {
  return spawnSync(process.execPath, [affectedScript, "--stdin"], {
    cwd,
    env: cwdDecidesRepository(),
    input,
    encoding: "utf8",
  });
}

test("CLI --stdin selects the docs check when a change deletes a script a page links to", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "affected-deleted-"));
  try {
    git(["init", "-q"], { cwd: tmp });
    mkdirSync(path.join(tmp, "scripts"));
    writeFileSync(path.join(tmp, "README.md"), "[tool](scripts/linked.mjs)\n");
    writeFileSync(path.join(tmp, "scripts/linked.mjs"), "\n");
    writeFileSync(path.join(tmp, "scripts/kept.mjs"), "\n");
    const commit = ["-c", "user.name=t", "-c", "user.email=t@example.invalid", "commit", "-qm"];
    git(["add", "."], { cwd: tmp });
    git([...commit, "one"], { cwd: tmp });
    git(["rm", "-q", "scripts/linked.mjs"], { cwd: tmp });
    git([...commit, "two"], { cwd: tmp });
    const deleted = selector(tmp, "scripts/linked.mjs\n");
    assert.equal(deleted.status, 0, deleted.stderr);
    assert.equal(JSON.parse(deleted.stdout).docs, true);
    const edited = selector(tmp, "scripts/kept.mjs\n");
    assert.equal(edited.status, 0, edited.stderr);
    assert.equal(JSON.parse(edited.stdout).docs, false);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("diffFiles reads a changed path git would quote as the path itself, and fails when git does", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "affected-quoted-"));
  try {
    const names = ['scripts/a b".mjs', "scripts/café.mjs"];
    const commit = ["-c", "user.name=t", "-c", "user.email=t@example.invalid", "commit", "-qm"];
    git(["init", "-q"], { cwd: tmp });
    git([...commit, "base", "--allow-empty"], { cwd: tmp });
    git(["branch", "base"], { cwd: tmp });
    mkdirSync(path.join(tmp, "scripts"));
    for (const name of names) writeFileSync(path.join(tmp, name), "\n");
    git(["add", "."], { cwd: tmp });
    git([...commit, "names git quotes"], { cwd: tmp });
    assert.deepEqual(diffFiles("base", { cwd: tmp }), names);
    assert.throws(() => diffFiles("no-such-ref", { cwd: tmp }), /git diff .* failed/);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

function sparseListOfJob(workflow, job) {
  const body = workflow.match(new RegExp(`\\n  ${job}:\\n((?:(?: {4}.*)?\\n)+?)(?=  \\S|$)`))?.[1];
  if (body === undefined) throw new Error(`ci.yml has no job named ${job}`);
  const block = body.match(/\n( +)sparse-checkout: \|\n((?:\1 {2}\S.*\n)+)/)?.[2];
  if (block === undefined) throw new Error(`the ${job} job in ci.yml has no sparse-checkout list`);
  return block
    .split("\n")
    .map((line) => line.trim())
    .filter(Boolean);
}

const RELATIVE_IMPORT =
  /(?:^|[\s;(])(?:(?:import|export)\s[^;]*?\sfrom\s*|import\s*\(\s*|import\s+)(["'])(\.{1,2}\/[^"']+)\1/gm;

const relativeImports = (text) => [...text.matchAll(RELATIVE_IMPORT)].map((match) => match[2]);

test("the selector job's sparse checkout holds every module the selector imports", () => {
  assert.deepEqual(
    relativeImports(
      [
        'import { a } from "./a.mjs";',
        "import {\n  b,\n  c,\n} from '../b.mjs';",
        'export { d } from "./d.mjs";',
        'export * from "./e.mjs";',
        'import "./f.mjs";',
        'const g = await import("./g.mjs");',
        'import fs from "node:fs";',
      ].join("\n"),
    ),
    ["./a.mjs", "../b.mjs", "./d.mjs", "./e.mjs", "./f.mjs", "./g.mjs"],
  );
  const shape =
    "jobs:\n  other:\n    steps:\n      - uses: x\n        with:\n          sparse-checkout: |\n            scripts/x\n  changes:\n    runs-on: y\n";
  assert.throws(
    () => sparseListOfJob(shape, "changes"),
    /changes job in ci.yml has no sparse-checkout list/,
  );
  assert.throws(() => sparseListOfJob(shape, "absent"), /no job named absent/);
  assert.deepEqual(sparseListOfJob(shape, "other"), ["scripts/x"]);

  const root = path.resolve(path.dirname(affectedScript), "..", "..");
  const listed = sparseListOfJob(
    readFileSync(path.join(root, ".github/workflows/ci.yml"), "utf8"),
    "changes",
  );
  assert.ok(listed.includes("scripts/ci"), listed.join(", "));
  assert.ok(listed.includes(CITATION_CASE), listed.join(", "));
  const reached = new Set();
  const visit = (file) => {
    if (reached.has(file)) return;
    reached.add(file);
    const text = readFileSync(path.join(root, file), "utf8");
    for (const spec of relativeImports(text))
      visit(path.posix.normalize(path.posix.join(path.posix.dirname(file), spec)));
  };
  visit("scripts/ci/affected.mjs");
  assert.ok(reached.has("scripts/lib/git.mjs"), [...reached].join(", "));
  const missing = [...reached].filter(
    (file) => !listed.some((entry) => file === entry || file.startsWith(`${entry}/`)),
  );
  assert.deepEqual(missing, []);
});

test("CLI --stdin fails when git cannot list the head tree or it lists nothing", () => {
  const plain = mkdtempSync(path.join(os.tmpdir(), "affected-plain-"));
  const empty = mkdtempSync(path.join(os.tmpdir(), "affected-empty-"));
  try {
    const notRepo = selector(plain, "scripts/kept.mjs\n");
    assert.equal(notRepo.status, 2);
    assert.match(notRepo.stderr, /git ls-tree HEAD failed/);
    git(["init", "-q"], { cwd: empty });
    const unborn = selector(empty, "scripts/kept.mjs\n");
    assert.equal(unborn.status, 2);
    assert.match(unborn.stderr, /git ls-tree HEAD failed/);
    git(
      [
        "-c",
        "user.name=t",
        "-c",
        "user.email=t@example.invalid",
        "commit",
        "-q",
        "--allow-empty",
        "-m",
        "none",
      ],
      { cwd: empty },
    );
    const bare = selector(empty, "scripts/kept.mjs\n");
    assert.equal(bare.status, 2);
    assert.match(bare.stderr, /git ls-tree HEAD lists no files/);
  } finally {
    rmSync(plain, { recursive: true, force: true });
    rmSync(empty, { recursive: true, force: true });
  }
});

test("treeFiles reads each listed path with its mode and refuses an entry it cannot read", () => {
  const oid = "a".repeat(40);
  const listing =
    (...entries) =>
    () => ({ status: 0, stdout: entries.join("\0") + "\0" });
  const files = treeFiles("HEAD", {
    spawn: listing(
      `100644 blob ${oid}\tREADME.md`,
      `120000 blob ${oid}\tscripts/a b\nc.mjs`,
      `160000 commit ${oid}\tvendor/sub`,
      `100755 blob ${"b".repeat(64)}\ttools/a\tb.sh`,
    ),
  });
  assert.deepEqual(
    [...files],
    [
      ["README.md", "100644"],
      ["scripts/a b\nc.mjs", "120000"],
      ["vendor/sub", "160000"],
      ["tools/a\tb.sh", "100755"],
    ],
  );
  for (const entry of [
    `100644 blob ${oid}\t`,
    "100644\tREADME.md",
    `100644 ${oid}\tREADME.md`,
    `10064 blob ${oid}\tREADME.md`,
    `100644 blob ${oid} README.md`,
    `100644 blob ${oid.slice(1)}\tREADME.md`,
  ])
    assert.throws(
      () => treeFiles("HEAD", { spawn: listing(entry) }),
      /git ls-tree HEAD gave an entry it cannot read/,
      JSON.stringify(entry),
    );
});
