import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { checkProject } from "./check-project.mjs";
import { REPO_ROOT } from "./lib/cli.mjs";
import { checkWorkflows, workflowFindings } from "./workflow-check.mjs";

const lines = (text) => workflowFindings("ci.yml", text).map((f) => f.line);

test("the workflows of today are clean", () => assert.deepEqual(checkWorkflows(REPO_ROOT), []));

test("a loose action, a secret, a stranger's rights and a machine of ours are found", () => {
  const sha = "a".repeat(40);
  const bad = [
    "on:",
    "  pull_request_target:",
    "    runs-on: self-hosted",
    "      - uses: actions/checkout@v7",
    "          KEY: ${{ secrets.DEPLOY_KEY }}",
  ].join("\n");
  assert.deepEqual(lines(bad), [2, 3, 4, 5]);
  const good = [
    "on:",
    "  pull_request: # never pull_request_target",
    `      - uses: actions/checkout@${sha} # v7`,
    "        uses: ./.github/actions/setup-godot",
    "          TOKEN: ${{ secrets.GITHUB_TOKEN }}",
  ].join("\n");
  assert.deepEqual(lines(good), []);
});

test("other ways to write the same thing are found, honest words are not", () => {
  const bad = [
    "      - { uses: actions/checkout@v4 }",
    '        "uses" : actions/cache@main',
    "      A: ${{ format('Bearer {0}', secrets.DEPLOY) }}",
    "        secrets.SPLIT",
    "      B: ${{ toJSON(secrets) }}",
    "      - self-hosted",
  ];
  assert.deepEqual(lines(bad.join("\n")), [1, 2, 3, 4, 5, 6]);
  assert.deepEqual(lines("      - run: echo self-hosted fonts, no secrets here"), []);
});

test("check:project refuses a repository with such a workflow", async () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "workflow-"));
  try {
    const put = (file, text) => {
      mkdirSync(path.dirname(path.join(dir, file)), { recursive: true });
      writeFileSync(path.join(dir, file), text);
    };
    const pkg = { name: "a", version: "1.0.0", engines: { node: ">=20" } };
    put("package.json", JSON.stringify(pkg));
    put("package-lock.json", JSON.stringify({ packages: { "": pkg } }));
    for (const file of ["README.md", "AGENTS.md", "docs/a.md"]) put(file, "# A\n");
    put(".github/workflows/a.yml", "      - uses: actions/checkout@v4\n");
    await assert.rejects(checkProject(dir), /Unsafe workflow lines:\n.*a\.yml:1/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
