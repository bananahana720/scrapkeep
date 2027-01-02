import assert from "node:assert/strict";
import { mkdir, mkdtemp, rm, symlink, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { checkAgents } from "./check-agents.mjs";

async function buildCleanRepo(tmp) {
  const repo = path.join(tmp, "repo");
  await mkdir(path.join(repo, ".agents/hooks"), { recursive: true });
  await writeFile(path.join(repo, "AGENTS.md"), "# Agents\n");
  await writeFile(path.join(repo, "CLAUDE.md"), "@AGENTS.md\n");
  await writeFile(path.join(repo, "GEMINI.md"), "@AGENTS.md\n");
  await writeFile(path.join(repo, ".agents/hooks/gate.mjs"), "console.log('{}');\n");
  await writeFile(
    path.join(repo, ".agents/hooks.json"),
    JSON.stringify({
      gate: {
        PreToolUse: [
          {
            matcher: "run_command",
            hooks: [{ type: "command", command: "node ./hooks/gate.mjs" }],
          },
        ],
      },
    }),
  );
  return repo;
}

test("validates .agents/skills.json structure, relative entry directories, and symlink boundaries", async () => {
  const tmp = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-agents-skills-"));
  try {
    const repo = await buildCleanRepo(tmp);
    const outside = path.join(tmp, "outside-skills");
    await mkdir(outside, { recursive: true });
    await mkdir(path.join(repo, ".claude/skills"), { recursive: true });
    await writeFile(path.join(repo, "not-a-dir.txt"), "hi\n");
    await symlink(outside, path.join(repo, "escaped-link"));

    await writeFile(
      path.join(repo, ".agents/skills.json"),
      JSON.stringify({ entries: [{ path: ".claude/skills" }] }),
    );
    assert.deepEqual(checkAgents(repo), []);

    await writeFile(path.join(repo, ".agents/skills.json"), "{bad json");
    const badJson = checkAgents(repo);
    assert.ok(badJson.some((f) => f.check === "skills" && f.message.includes("invalid JSON")));

    await writeFile(path.join(repo, ".agents/skills.json"), JSON.stringify({ entries: "nope" }));
    const badShape = checkAgents(repo);
    assert.ok(badShape.some((f) => f.check === "skills" && f.message.includes("array")));

    await writeFile(
      path.join(repo, ".agents/skills.json"),
      JSON.stringify({
        entries: [
          { path: "" },
          { path: "/abs/skills" },
          { path: "~/skills" },
          { path: "../outside" },
          { path: "missing/dir" },
          { path: "not-a-dir.txt" },
          { path: "escaped-link" },
        ],
      }),
    );
    const badEntries = checkAgents(repo).filter((f) => f.check === "skills");
    assert.equal(badEntries.length, 7, JSON.stringify(badEntries));
    assert.ok(badEntries.some((f) => f.message.includes("escapes repository")));
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
});
