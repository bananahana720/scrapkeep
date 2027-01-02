import test from "node:test";
import assert from "node:assert/strict";
import { cp, mkdir, mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { spawnSync } from "node:child_process";
import path from "node:path";
import os from "node:os";
import { fileURLToPath } from "node:url";
import { validateLocalMarkdownLinks } from "../scripts/lib/markdown.mjs";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const fixtures = path.join(root, "tests/fixtures/check-docs");

async function runFixture(name, remove = null) {
  const temporary = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-docs-"));
  try {
    const docsRoot = path.join(temporary, "repo");
    await mkdir(docsRoot);
    await writeFile(path.join(temporary, "outside.md"), "# Outside\n");
    await cp(path.join(fixtures, "base"), docsRoot, { recursive: true });
    if (name !== "base") await cp(path.join(fixtures, name), docsRoot, { recursive: true });
    if (remove) await rm(path.join(docsRoot, remove));
    const report = path.join(temporary, "report.json");
    const child = spawnSync(
      process.execPath,
      [path.join(root, "scripts/check-docs.mjs"), "--root", docsRoot, "--report", report],
      { encoding: "utf8", timeout: 10000 },
    );
    assert.equal(child.error, undefined);
    assert.notEqual(child.status, 2, child.stderr);
    return {
      status: child.status,
      stdout: child.stdout,
      report: JSON.parse(await readFile(report, "utf8")),
    };
  } finally {
    await rm(temporary, { recursive: true, force: true });
  }
}

test("a valid fixture passes with a manifest and a limits line", async () => {
  const { status, report, stdout } = await runFixture("base");
  assert.equal(status, 0, stdout);
  assert.equal(report.result, "pass");
  assert.ok(Object.keys(report.manifest).includes("README.md"));
  for (const hash of Object.values(report.manifest)) assert.match(hash, /^[0-9a-f]{64}$/);
  assert.match(report.limits, /No build, runtime, browser or remote check/);
});

test("a heading with inline code slugs like GitHub", async () => {
  const { status, report, stdout } = await runFixture("inline-code-heading");
  assert.equal(status, 0, stdout);
  assert.equal(report.failures, 0);
});

test("shared validateLocalMarkdownLinks reports the exact same link failures used by check-docs and check-project", async () => {
  const tmp = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-md-links-"));
  try {
    await writeFile(
      path.join(tmp, "README.md"),
      "# Title\n\nSee [ok](AGENTS.md#section), [bad](missing.md), [abs](/etc/hosts), [esc](../up.md), [anchor](AGENTS.md#nope), [pct](a%2.md), [lines](AGENTS.md#L1-L3).\n",
    );
    await writeFile(path.join(tmp, "AGENTS.md"), "# Agents\n\n## Section\n");
    const result = await validateLocalMarkdownLinks({
      root: tmp,
      files: ["README.md", "AGENTS.md"],
    });
    assert.equal(result.checkedLinks, 7);
    assert.equal(result.failures.length, 5);
    assert.ok(result.failures.some((f) => /missing link target: missing\.md/.test(f.message)));
    assert.ok(
      result.failures.some((f) => /non-portable absolute link: \/etc\/hosts/.test(f.message)),
    );
    assert.ok(result.failures.some((f) => /link escapes repository: \.\.\/up\.md/.test(f.message)));
    assert.ok(result.failures.some((f) => /broken anchor: AGENTS\.md#nope/.test(f.message)));
    assert.ok(
      result.failures.some((f) => /malformed percent-encoding in link: a%2\.md/.test(f.message)),
    );
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
});

const failing = [
  ["broken-anchor", "README.md:3", /broken anchor: BACKLOG\.md#hf-99/],
  ["broken-anchor", "README.md:3", /broken anchor: #missing-heading/],
  ["absolute-link", "README.md:3", /non-portable absolute link: \/home\//],
  ["link-escapes-repo", "README.md:3", /link escapes repository: \.\.\/outside\.md/],
  ["malformed-percent", "README.md:3", /malformed percent-encoding in link: BACKLOG\.md#hf%2/],
  ["malformed-percent", "README.md:3", /malformed percent-encoding in link: BACK%ZZLOG\.md/],
];

for (const [name, location, message] of failing)
  test("fixture " + name + " fails at " + location, async () => {
    const { status, stdout, report } = await runFixture(name);
    assert.equal(status, 1, stdout);
    const [file, line] = location.split(":");
    const hit = report.findings.find(
      (finding) =>
        finding.level === "failure" &&
        finding.file === file &&
        finding.line === Number(line) &&
        message.test(finding.message),
    );
    assert.ok(hit, "expected " + message + " at " + location + "\n" + stdout);
    assert.match(stdout, new RegExp("FAILURE \\w+ " + location.replace(".", "\\.")));
  });

test("artifacts/local is pruned before traversal", async () => {
  const tmp = await mkdtemp(path.join(os.tmpdir(), "check-docs-prune-"));
  try {
    await cp(path.join(fixtures, "base"), tmp, { recursive: true });
    await mkdir(path.join(tmp, "artifacts/local/nested"), { recursive: true });
    await writeFile(
      path.join(tmp, "artifacts/local/nested/README.md"),
      "[broken](./does-not-exist.md)\n",
    );
    const ran = spawnSync(
      process.execPath,
      [
        path.join(root, "scripts/check-docs.mjs"),
        "--root",
        tmp,
        "--report",
        path.join(tmp, "report.json"),
      ],
      { encoding: "utf8" },
    );
    assert.equal(ran.status, 0, ran.stdout + ran.stderr);
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
});

test("nested artifacts/local directories (e.g. sketches/core-loop/artifacts/local) are pruned before traversal", async () => {
  const { status, stdout, report } = await runCustomRepo({
    "sketches/core-loop/artifacts/local/report.md": "[broken](./does-not-exist.md)\n",
    "sketches/core-loop/artifacts/local/nested/summary.md": "[broken](/home/alice/missing.md)\n",
  });
  assert.equal(status, 0, stdout);
  assert.equal(report.failures, 0);
  assert.ok(!Object.hasOwn(report.manifest, "sketches/core-loop/artifacts/local/report.md"));
  assert.ok(
    !Object.hasOwn(report.manifest, "sketches/core-loop/artifacts/local/nested/summary.md"),
  );
});

test("unknown npm run scripts in root or handoff Markdown files fail check:docs", async () => {
  const tmp = await mkdtemp(path.join(os.tmpdir(), "check-docs-npm-"));
  try {
    await cp(path.join(fixtures, "base"), tmp, { recursive: true });
    await writeFile(
      path.join(tmp, "package.json"),
      JSON.stringify({ scripts: { test: "node --test" } }),
    );
    await writeFile(
      path.join(tmp, "README.md"),
      "# Root\n\nRun `npm run nonexistent:script` to fail.\n",
    );
    const report = path.join(tmp, "report.json");
    const ran = spawnSync(
      process.execPath,
      [path.join(root, "scripts/check-docs.mjs"), "--root", tmp, "--report", report],
      { encoding: "utf8" },
    );
    assert.equal(ran.status, 1, ran.stdout + ran.stderr);
    const parsed = JSON.parse(await readFile(report, "utf8"));
    assert.ok(
      parsed.findings.some(
        (f) => f.check === "npm-scripts" && f.message.includes("npm run nonexistent:script"),
      ),
    );
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
});

async function runCustomRepo(files) {
  const tmp = await mkdtemp(path.join(os.tmpdir(), "check-docs-custom-"));
  try {
    await cp(path.join(fixtures, "base"), tmp, { recursive: true });
    for (const [rel, body] of Object.entries(files)) {
      const full = path.join(tmp, rel);
      await mkdir(path.dirname(full), { recursive: true });
      await writeFile(full, body);
    }
    const reportPath = path.join(tmp, "report.json");
    const ran = spawnSync(
      process.execPath,
      [path.join(root, "scripts/check-docs.mjs"), "--root", tmp, "--report", reportPath],
      { encoding: "utf8", timeout: 10000 },
    );
    assert.equal(ran.error, undefined);
    assert.notEqual(ran.status, 2, ran.stderr);
    return {
      status: ran.status,
      stdout: ran.stdout,
      report: JSON.parse(await readFile(reportPath, "utf8")),
    };
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
}

test("broken relative links inside sketches/core-loop/design-v3/ fail check-docs", async () => {
  const { status, stdout, report } = await runCustomRepo({
    "sketches/core-loop/design-v3/sample.md": "# Sample\n\nSee [missing](./missing-note.md).\n",
  });
  assert.equal(status, 1, stdout);
  const hit = report.findings.find(
    (entry) =>
      entry.level === "failure" &&
      entry.file === "sketches/core-loop/design-v3/sample.md" &&
      entry.line === 3 &&
      /missing link target: \.\/missing-note\.md; update to an existing repo-relative path/.test(
        entry.message,
      ),
  );
  assert.ok(hit, stdout);
});

test("absolute /home/someone links inside project-guide/handoff/ fail with repo-relative fix hint", async () => {
  const { status, stdout, report } = await runCustomRepo({
    "project-guide/handoff/sample.md":
      "# Handoff\n\nSee [local](/home/someone/projects/scrapkeep/README.md).\n",
  });
  assert.equal(status, 1, stdout);
  const hit = report.findings.find(
    (entry) =>
      entry.level === "failure" &&
      entry.file === "project-guide/handoff/sample.md" &&
      entry.line === 3 &&
      /non-portable absolute link: \/home\/someone\/projects\/scrapkeep\/README\.md; replace with a repo-relative path from this file/.test(
        entry.message,
      ),
  );
  assert.ok(hit, stdout);
});

test("GitHub line-range anchors (#L10-L20) pass on existing markdown while #missing-heading still fails", async () => {
  const longReadme = Array.from({ length: 24 }, (_, idx) => `Line ${idx + 1}`).join("\n");
  const passRun = await runCustomRepo({
    "README.md": `# Fixture\n\n${longReadme}\n`,
    "project-guide/handoff/sample.md": "# Handoff\n\nSee [lines](../../README.md#L10-L20).\n",
  });
  assert.equal(passRun.status, 0, passRun.stdout);
  const failRun = await runCustomRepo({
    "project-guide/handoff/sample.md": "# Handoff\n\nSee [bad](../../README.md#missing-heading).\n",
  });
  assert.equal(failRun.status, 1, failRun.stdout);
  const hit = failRun.report.findings.find(
    (entry) =>
      entry.level === "failure" &&
      entry.file === "project-guide/handoff/sample.md" &&
      /broken anchor: \.\.\/\.\.\/README\.md#missing-heading/.test(entry.message),
  );
  assert.ok(hit, failRun.stdout);
});

test("sitting-kit areas.js try/where prompts reject raw CLI flags, .gd files, and code symbols", async () => {
  const passRun = await runCustomRepo({
    "project-guide/handoff/sitting-kit/areas.js": [
      "window.SITTING = {",
      "  areas: [{",
      '    id: "core-feel",',
      '    try: ["Skim past attacks at cruise speed to build Redline heat."],',
      '    where: ["Stage 1 (Dam) through Stage 6 (Crown)"],',
      "  }],",
      "};",
      "",
    ].join("\n"),
  });
  assert.equal(passRun.status, 0, passRun.stdout);

  const failRun = await runCustomRepo({
    "project-guide/handoff/sitting-kit/areas.js": [
      "window.SITTING = {",
      "  areas: [{",
      '    id: "core-feel",',
      '    try: ["Trigger Redline (--heat=on) near WorldLook.consumed_material in danger_mark.gd."],',
      '    where: ["Any run with --called-shot=on"],',
      "  }],",
      "};",
      "",
    ].join("\n"),
  });
  assert.equal(failRun.status, 1, failRun.stdout);
  const skFailures = failRun.report.findings.filter(
    (entry) => entry.level === "failure" && entry.check === "sitting-kit",
  );
  assert.equal(skFailures.length, 4, failRun.stdout);
  assert.ok(skFailures.some((f) => f.message.includes("--heat=on")));
  assert.ok(skFailures.some((f) => f.message.includes("danger_mark.gd")));
  assert.ok(skFailures.some((f) => f.message.includes("WorldLook.consumed_material")));
  assert.ok(skFailures.some((f) => f.message.includes("--called-shot=on")));
  assert.match(failRun.stdout, /4 sitting-kit findings/);
});

test("invalid package.json fails check:docs instead of silently skipping npm script checks", async () => {
  const brokenPkg = await runCustomRepo({
    "package.json": "{ not valid json",
  });
  assert.equal(brokenPkg.status, 1, brokenPkg.stdout);
  const hit = brokenPkg.report.findings.find(
    (entry) =>
      entry.level === "failure" &&
      entry.check === "npm-scripts" &&
      entry.file === "package.json" &&
      /invalid package\.json/i.test(entry.message),
  );
  assert.ok(hit, brokenPkg.stdout);
});

test("a guide that names a script, test or scene that is gone fails check:docs, in any folder", async () => {
  const temporary = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-docs-named-"));
  try {
    const docsRoot = path.join(temporary, "repo");
    await cp(path.join(fixtures, "base"), docsRoot, { recursive: true });
    await mkdir(path.join(docsRoot, "scripts/build"), { recursive: true });
    await mkdir(path.join(docsRoot, ".claude/skills/look"), { recursive: true });
    await writeFile(path.join(docsRoot, "package.json"), '{"scripts":{}}');
    await writeFile(path.join(docsRoot, "scripts/build/here.mjs"), "");
    await writeFile(
      path.join(docsRoot, ".claude/skills/look/SKILL.md"),
      "Run `node scripts/build/here.mjs` or here.mjs, then make <file>.gd, `artifacts/local/out.py`, `npm run a:*`.\n\nThen `gone_test.gd` and `npm run gone`.\n\nOr `res://src/lost.gd` and `./scripts/lost.mjs`.\n",
    );
    const child = spawnSync(
      process.execPath,
      [
        path.join(root, "scripts/check-docs.mjs"),
        "--root",
        docsRoot,
        "--report",
        path.join(temporary, "r.json"),
      ],
      { encoding: "utf8", timeout: 10000 },
    );
    const { findings } = JSON.parse(await readFile(path.join(temporary, "r.json"), "utf8"));
    const found = findings.filter((f) => f.file.endsWith("SKILL.md")).map((f) => [f.check, f.line]);
    assert.deepEqual(
      found,
      [
        ["npm-scripts", 3],
        ["named-files", 3],
        ["named-files", 5],
        ["named-files", 5],
      ],
      child.stdout,
    );
  } finally {
    await rm(temporary, { recursive: true, force: true });
  }
});
