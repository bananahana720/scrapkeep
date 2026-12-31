import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdir, mkdtemp, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { checkAgents } from "../scripts/check-agents.mjs";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const script = path.join(root, "scripts/check-agents.mjs");

async function buildCleanRepo(tmp) {
  const repo = path.join(tmp, "repo");
  await mkdir(path.join(repo, ".agents/hooks"), { recursive: true });

  await writeFile(path.join(repo, "AGENTS.md"), "# Agents\n");
  await writeFile(path.join(repo, "CLAUDE.md"), "@AGENTS.md\n");
  await writeFile(path.join(repo, "GEMINI.md"), "# Gemini\n");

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

function runCheck(repo) {
  const res = spawnSync(process.execPath, [script, "--root", repo, "--json"], {
    encoding: "utf8",
    timeout: 10000,
  });
  assert.equal(res.error, undefined);
  return { status: res.status, findings: JSON.parse(res.stdout), stderr: res.stderr };
}

test("clean Antigravity repo fixture passes check-agents with 0 findings", async () => {
  const tmp = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-agents-"));
  try {
    const repo = await buildCleanRepo(tmp);
    const { status, findings } = runCheck(repo);
    assert.equal(status, 0, JSON.stringify(findings));
    assert.equal(findings.length, 0);
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
});

test("catches missing hook script, dead astack/A-stack references, and ignores lessons.md provenance", async () => {
  const tmp = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-agents-"));
  try {
    const repo = await buildCleanRepo(tmp);
    await writeFile(
      path.join(repo, ".agents/hooks.json"),
      JSON.stringify({
        gate: {
          PreToolUse: [
            { matcher: "run_command", hooks: [{ command: "node ./hooks/missing.mjs" }] },
          ],
        },
      }),
    );
    await writeFile(path.join(repo, "GEMINI.md"), "# Gemini\nUse astack here.\n");
    await mkdir(path.join(repo, ".agents/notes/references"), { recursive: true });
    await writeFile(
      path.join(repo, ".agents/notes/references/notes.md"),
      "Do not mention A-stack.\n",
    );
    await writeFile(
      path.join(repo, ".agents/notes/references/lessons.md"),
      "Historical origin: A stack.\n",
    );
    const { status, findings } = runCheck(repo);
    assert.equal(status, 1);
    assert.ok(findings.some((f) => f.check === "hooks" && f.message.includes("missing.mjs")));
    assert.ok(findings.some((f) => f.check === "astack" && f.file === "GEMINI.md"));
    assert.ok(
      findings.some((f) => f.check === "astack" && f.file === ".agents/notes/references/notes.md"),
    );
    assert.ok(!findings.some((f) => f.file === ".agents/notes/references/lessons.md"));
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
});

test("catches retired astack, gpt-6-astra, and claude-opus-4-6 tokens in scripts/ and tools/", async () => {
  const tmp = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-agents-"));
  try {
    const repo = await buildCleanRepo(tmp);
    await mkdir(path.join(repo, "scripts/gate"), { recursive: true });
    await mkdir(path.join(repo, "tools/refsheets"), { recursive: true });
    await writeFile(
      path.join(repo, "scripts/gate/old.mjs"),
      'const p = "astack/tlc"; // also claude-opus-4-6\n',
    );
    await writeFile(path.join(repo, "tools/refsheets/draw.sh"), "codex -m gpt-6-astra\n");
    const { status, findings } = runCheck(repo);
    assert.equal(status, 1);
    assert.ok(
      findings.some(
        (f) =>
          f.check === "tokens" && f.file === "scripts/gate/old.mjs" && f.message.includes("astack"),
      ),
    );
    assert.ok(
      findings.some(
        (f) =>
          f.check === "tokens" &&
          f.file === "scripts/gate/old.mjs" &&
          f.message.includes("claude-opus-4-6"),
      ),
    );
    assert.ok(
      findings.some(
        (f) =>
          f.check === "tokens" &&
          f.file === "tools/refsheets/draw.sh" &&
          f.message.includes("gpt-6-astra"),
      ),
    );
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
});

test("validates .claude/settings.json JSON syntax and referenced hook script paths without mandating pstack", async () => {
  const tmp = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-agents-"));
  try {
    const repo = await buildCleanRepo(tmp);
    await mkdir(path.join(repo, ".claude"), { recursive: true });
    await writeFile(
      path.join(repo, ".claude/settings.json"),
      JSON.stringify({
        model: "opus[1m]",
        hooks: {
          PreToolUse: [
            {
              matcher: "Bash",
              hooks: [
                { type: "command", command: 'node "$CLAUDE_PROJECT_DIR"/.agents/hooks/gate.mjs' },
              ],
            },
          ],
        },
      }),
    );
    const passRun = runCheck(repo);
    assert.equal(passRun.status, 0, JSON.stringify(passRun.findings));

    await writeFile(
      path.join(repo, ".claude/settings.json"),
      JSON.stringify({
        hooks: {
          PreToolUse: [
            {
              matcher: "Bash",
              hooks: [
                {
                  type: "command",
                  command: 'node "$CLAUDE_PROJECT_DIR"/.agents/hooks/does-not-exist.mjs',
                },
              ],
            },
          ],
        },
      }),
    );
    const missingHookRun = runCheck(repo);
    assert.equal(missingHookRun.status, 1);
    assert.ok(
      missingHookRun.findings.some(
        (f) => f.check === "settings" && f.message.includes("does-not-exist.mjs"),
      ),
    );
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
});

test("bans /Users/ and /home/ local paths in active agent docs", async () => {
  const tmp = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-agents-"));
  try {
    const repo = await buildCleanRepo(tmp);
    const cleanRun = runCheck(repo);
    assert.equal(cleanRun.status, 0, JSON.stringify(cleanRun.findings));

    await writeFile(path.join(repo, "AGENTS.md"), "# Agents\nSee /Users/alice/notes.md\n");
    await writeFile(path.join(repo, "GEMINI.md"), "# Gemini\nSee /home/bob/notes.md\n");
    const badRun = runCheck(repo);
    assert.equal(badRun.status, 1);
    assert.ok(badRun.findings.some((f) => f.check === "local-path" && f.file === "AGENTS.md"));
    assert.ok(badRun.findings.some((f) => f.check === "local-path" && f.file === "GEMINI.md"));
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
});

test("scans all .agents/**/*.md and README.md for local paths and sketches/core-loop/tools/ for retired tokens", async () => {
  const tmp = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-agents-"));
  try {
    const repo = await buildCleanRepo(tmp);
    await mkdir(path.join(repo, ".agents/notes"), { recursive: true });
    await mkdir(path.join(repo, "sketches/core-loop/tools/coordinator"), { recursive: true });

    await writeFile(
      path.join(repo, ".agents/handoff.md"),
      "# Handoff\nSee /home/alice/scratch/plan.md\n",
    );
    await writeFile(path.join(repo, ".agents/notes/sub.md"), "# Sub\nSee /Users/bob/private.md\n");
    await writeFile(path.join(repo, "README.md"), "# Repo\nPath: /home/carol/repo\n");
    await writeFile(
      path.join(repo, "sketches/core-loop/tools/coordinator/dispatch.sh"),
      '#!/usr/bin/env bash\nmodel="gpt-6-astra"\n',
    );

    const { status, findings } = runCheck(repo);
    assert.equal(status, 1);
    assert.ok(
      findings.some((f) => f.check === "local-path" && f.file === ".agents/handoff.md"),
      JSON.stringify(findings),
    );
    assert.ok(
      findings.some((f) => f.check === "local-path" && f.file === ".agents/notes/sub.md"),
      JSON.stringify(findings),
    );
    assert.ok(
      findings.some((f) => f.check === "local-path" && f.file === "README.md"),
      JSON.stringify(findings),
    );
    assert.ok(
      findings.some(
        (f) =>
          f.check === "tokens" &&
          f.file === "sketches/core-loop/tools/coordinator/dispatch.sh" &&
          f.message.includes("gpt-6-astra"),
      ),
      JSON.stringify(findings),
    );
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
});

test("entrypoint budget allows root agent files at or under 4,096 bytes and 60 lines", async () => {
  const tmp = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-agents-"));
  try {
    const repo = await buildCleanRepo(tmp);
    const exactBoth = `${Array.from({ length: 59 }, () => "a".repeat(67)).join("\n")}\n${"a".repeat(83)}\n`;
    const exactLinesCrlf = `${Array.from({ length: 60 }, (_, i) => `line ${i + 1}`).join("\r\n")}\r\n`;
    const exactBytes = `${"g".repeat(4095)}\n`;
    assert.equal(Buffer.byteLength(exactBoth), 4096);
    assert.equal(Buffer.byteLength(exactBytes), 4096);

    await writeFile(path.join(repo, "AGENTS.md"), exactBoth);
    await writeFile(path.join(repo, "CLAUDE.md"), exactLinesCrlf);
    await writeFile(path.join(repo, "GEMINI.md"), exactBytes);

    const { status, findings } = runCheck(repo);
    assert.equal(status, 0, JSON.stringify(findings));
    assert.equal(findings.length, 0);
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
});

test("entrypoint budget fails when AGENTS.md exceeds 4,096 bytes", async () => {
  const tmp = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-agents-"));
  try {
    const repo = await buildCleanRepo(tmp);
    await writeFile(path.join(repo, "AGENTS.md"), `${"a".repeat(4096)}\n`);

    const { status, findings } = runCheck(repo);
    assert.equal(status, 1);
    assert.ok(
      findings.some(
        (f) =>
          f.check === "entrypoints" &&
          f.level === "failure" &&
          f.file === "AGENTS.md" &&
          f.message.includes("4096") &&
          f.message.includes("4097"),
      ),
    );
    assert.ok(
      !findings.some(
        (f) => f.check === "entrypoints" && f.file === "AGENTS.md" && f.message.includes("lines"),
      ),
    );
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
});

test("entrypoint budget fails when AGENTS.md exceeds 60 lines under 4,096 bytes", async () => {
  const tmp = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-agents-"));
  try {
    const repo = await buildCleanRepo(tmp);
    const overLines = `${Array.from({ length: 61 }, (_, i) => `line ${i + 1}`).join("\n")}\n`;
    await writeFile(path.join(repo, "AGENTS.md"), overLines);

    const { status, findings } = runCheck(repo);
    assert.equal(status, 1);
    assert.ok(
      findings.some(
        (f) =>
          f.check === "entrypoints" &&
          f.level === "failure" &&
          f.file === "AGENTS.md" &&
          f.message.includes("60") &&
          f.message.includes("61"),
      ),
    );
    assert.ok(
      !findings.some(
        (f) => f.check === "entrypoints" && f.file === "AGENTS.md" && f.message.includes("bytes"),
      ),
    );
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
});

test("entrypoint budget fails when CLAUDE.md or GEMINI.md exceeds byte or line limits", async () => {
  const tmp = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-agents-"));
  try {
    const repo = await buildCleanRepo(tmp);
    const overBytes = `${"x".repeat(4096)}\n`;
    const overLines = `${Array.from({ length: 61 }, (_, i) => `line ${i + 1}`).join("\n")}\n`;

    await writeFile(path.join(repo, "CLAUDE.md"), overBytes);
    await writeFile(path.join(repo, "GEMINI.md"), overLines);
    const first = runCheck(repo);
    assert.equal(first.status, 1);
    assert.ok(
      first.findings.some(
        (f) =>
          f.check === "entrypoints" &&
          f.level === "failure" &&
          f.file === "CLAUDE.md" &&
          f.message.includes("4096") &&
          f.message.includes("4097"),
      ),
    );
    assert.ok(
      first.findings.some(
        (f) =>
          f.check === "entrypoints" &&
          f.level === "failure" &&
          f.file === "GEMINI.md" &&
          f.message.includes("60") &&
          f.message.includes("61"),
      ),
    );
    assert.ok(first.findings.every((f) => f.level === "failure"));

    await writeFile(path.join(repo, "CLAUDE.md"), overLines);
    await writeFile(path.join(repo, "GEMINI.md"), overBytes);
    const second = runCheck(repo);
    assert.equal(second.status, 1);
    assert.ok(
      second.findings.some(
        (f) =>
          f.check === "entrypoints" &&
          f.level === "failure" &&
          f.file === "CLAUDE.md" &&
          f.message.includes("60") &&
          f.message.includes("61"),
      ),
    );
    assert.ok(
      second.findings.some(
        (f) =>
          f.check === "entrypoints" &&
          f.level === "failure" &&
          f.file === "GEMINI.md" &&
          f.message.includes("4096") &&
          f.message.includes("4097"),
      ),
    );
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
});

test("exported checkAgents(root) matches CLI findings without mutating process.exitCode", async () => {
  const savedExitCode = process.exitCode;
  const tmp = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-agents-api-"));
  try {
    const repo = await buildCleanRepo(tmp);
    assert.deepEqual(checkAgents(repo), []);
    assert.equal(process.exitCode, savedExitCode);

    await mkdir(path.join(repo, "scripts/sub"), { recursive: true });
    const overLinesWithAstack = `${Array.from({ length: 61 }, (_, i) => `line ${i + 1}`).join("\r\n")}\r\nSee astack at /home/alice/x\r\n`;
    await writeFile(path.join(repo, "AGENTS.md"), overLinesWithAstack);
    await writeFile(
      path.join(repo, "scripts/sub/mixed.mjs"),
      'const ok = "GPT-6-ASTRA";\r\nconst bad = "AStack claude-opus-4-6";\r\n',
    );
    await writeFile(path.join(repo, "scripts/sub/clean.mjs"), 'export const ok = "pstack";\n');

    const apiFindings = checkAgents(repo);
    assert.equal(process.exitCode, savedExitCode);

    const cli = runCheck(repo);
    assert.equal(cli.status, 1);
    assert.deepEqual(apiFindings, cli.findings);
    assert.ok(apiFindings.some((f) => f.check === "entrypoints" && f.file === "AGENTS.md"));
    assert.ok(apiFindings.some((f) => f.check === "astack" && f.file === "AGENTS.md"));
    assert.ok(apiFindings.some((f) => f.check === "local-path" && f.file === "AGENTS.md"));
    assert.ok(
      apiFindings.some(
        (f) =>
          f.check === "tokens" &&
          f.file === "scripts/sub/mixed.mjs" &&
          f.line === 2 &&
          f.message.includes("astack"),
      ),
    );
    assert.ok(
      apiFindings.some(
        (f) =>
          f.check === "tokens" &&
          f.file === "scripts/sub/mixed.mjs" &&
          f.line === 2 &&
          f.message.includes("claude-opus-4-6"),
      ),
    );
    assert.ok(
      !apiFindings.some(
        (f) => f.file === "scripts/sub/mixed.mjs" && f.message.includes("gpt-6-astra"),
      ),
    );
  } finally {
    process.exitCode = savedExitCode;
    await rm(tmp, { recursive: true, force: true });
  }
});

test("a new guide or skill for agents is refused, a tool's data beside it is not", async () => {
  const tmp = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-agents-"));
  try {
    const repo = await buildCleanRepo(tmp);
    await mkdir(path.join(repo, ".claude/skills/look"), { recursive: true });
    await mkdir(path.join(repo, "docs"));
    await writeFile(path.join(repo, ".claude/skills/look/SKILL.md"), "# Look\n");
    await writeFile(path.join(repo, "docs/GUIDE.md"), "# Guide\n");
    await writeFile(path.join(repo, "docs/table.json"), "{}");
    const { status, findings } = runCheck(repo);
    assert.equal(status, 1);
    assert.deepEqual(
      findings.map((f) => [f.check, f.file]),
      [
        ["extra-text", "docs/GUIDE.md"],
        ["extra-text", ".claude/skills/look/SKILL.md"],
      ],
    );
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
});
