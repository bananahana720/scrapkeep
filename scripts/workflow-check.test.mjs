import assert from "node:assert/strict";
import { test } from "node:test";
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
