import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdir, mkdtemp, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const script = path.join(root, "scripts/check-agents.mjs");

async function buildCleanRepo(tmp) {
  const repo = path.join(tmp, "repo");
  await mkdir(path.join(repo, ".agents/agents"), { recursive: true });
  await mkdir(path.join(repo, ".agents/rules"), { recursive: true });
  await mkdir(path.join(repo, ".agents/hooks"), { recursive: true });
  await mkdir(path.join(repo, ".agents/skills/demo/scripts"), { recursive: true });
  await mkdir(path.join(repo, ".claude/agents"), { recursive: true });

  await writeFile(path.join(repo, "AGENTS.md"), "# Agents\n");
  await writeFile(path.join(repo, "CLAUDE.md"), "@AGENTS.md\n");
  await writeFile(path.join(repo, "GEMINI.md"), "# Gemini\n");

  const explorerBody = `---\nname: demo-explorer\ndescription: Read-only lookup.\nsubagent: true\nmainAgent: false\nmodel: flash\ntools:\n  - read_file\n---\n\nInspect read-only.\n`;
  await writeFile(path.join(repo, ".agents/agents/demo-explorer.md"), explorerBody);
  await writeFile(path.join(repo, ".claude/agents/demo-explorer.md"), explorerBody);

  await writeFile(
    path.join(repo, ".agents/rules/gd.md"),
    `---\ntrigger: glob\nglobs: "**/*.gd"\ndescription: "GDScript rules."\n---\n\nKeep modules deep.\n`,
  );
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
  await writeFile(
    path.join(repo, ".agents/skills/demo/SKILL.md"),
    "---\nname: demo\ndescription: Run demo.\n---\n\n1. Run.\n",
  );
  await writeFile(
    path.join(repo, ".agents/skills/demo/scripts/flow.py"),
    "res = await agent('hi', schema={'type': 'string'})\n",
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

test("catches unquoted glob *, nested rule dirs, and invalid trigger", async () => {
  const tmp = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-agents-"));
  try {
    const repo = await buildCleanRepo(tmp);
    await writeFile(
      path.join(repo, ".agents/rules/gd.md"),
      `---\ntrigger: glob\nglobs: **/*.gd\n---\n`,
    );
    await mkdir(path.join(repo, ".agents/rules/nested"), { recursive: true });
    await writeFile(
      path.join(repo, ".agents/rules/bad-trigger.md"),
      `---\ntrigger: alwaysOn\n---\n`,
    );
    const { status, findings } = runCheck(repo);
    assert.equal(status, 1);
    assert.ok(findings.some((f) => f.check === "rules" && f.message.includes("quoted")));
    assert.ok(findings.some((f) => f.check === "rules" && f.message.includes("nested")));
    assert.ok(findings.some((f) => f.check === "rules" && f.message.includes("trigger")));
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
});

test("catches invalid native tool names, read-only posture violations, and claude/agents parity drift", async () => {
  const tmp = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-agents-"));
  try {
    const repo = await buildCleanRepo(tmp);
    await writeFile(
      path.join(repo, ".agents/agents/demo-explorer.md"),
      `---\nname: demo-explorer\ndescription: Bad.\nsubagent: true\nmainAgent: false\nmodel: flash\ntools:\n  - read_file\n  - edit_file\n  - Bash\n---\n`,
    );
    await writeFile(
      path.join(repo, ".claude/agents/extra-agent.md"),
      "---\nname: extra-agent\n---\n",
    );
    await writeFile(
      path.join(repo, ".agents/agents/extra-agy.md"),
      `---\nname: extra-agy\ndescription: Extra.\nsubagent: true\nmainAgent: false\nmodel: flash\ntools:\n  - read_file\n---\n`,
    );
    const { status, findings } = runCheck(repo);
    assert.equal(status, 1);
    assert.ok(
      findings.some((f) => f.check === "agents" && f.message.includes("unknown native tool")),
    );
    assert.ok(
      findings.some((f) => f.check === "agents" && f.message.includes("must not grant edit_file")),
    );
    assert.ok(findings.some((f) => f.check === "agents" && f.message.includes("extra-agent.md")));
    assert.ok(findings.some((f) => f.check === "agents" && f.message.includes("extra-agy.md")));
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
});

test("catches missing hook script, dead astack/A-stack references (including references/), ignores lessons.md provenance, and catches invalid Python workflow syntax", async () => {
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
    await mkdir(path.join(repo, ".agents/skills/demo/references"), { recursive: true });
    await writeFile(
      path.join(repo, ".agents/skills/demo/references/notes.md"),
      "Do not mention A-stack.\n",
    );
    await writeFile(
      path.join(repo, ".agents/skills/demo/references/lessons.md"),
      "Historical origin: A stack.\n",
    );
    await writeFile(path.join(repo, ".agents/skills/demo/scripts/flow.py"), "def broken(:\n");
    const { status, findings } = runCheck(repo);
    assert.equal(status, 1);
    assert.ok(findings.some((f) => f.check === "hooks" && f.message.includes("missing.mjs")));
    assert.ok(findings.some((f) => f.check === "astack" && f.file === "GEMINI.md"));
    assert.ok(
      findings.some(
        (f) => f.check === "astack" && f.file === ".agents/skills/demo/references/notes.md",
      ),
    );
    assert.ok(!findings.some((f) => f.file === ".agents/skills/demo/references/lessons.md"));
    assert.ok(findings.some((f) => f.check === "workflows"));
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
});

test("catches undefined call_tool() in Antigravity Python workflows", async () => {
  const tmp = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-agents-"));
  try {
    const repo = await buildCleanRepo(tmp);
    await writeFile(
      path.join(repo, ".agents/skills/demo/scripts/bad_call.py"),
      "res = await call_tool('run_command', {'CommandLine': 'echo hi'})\n",
    );
    const { status, findings } = runCheck(repo);
    assert.equal(status, 1);
    assert.ok(findings.some((f) => f.check === "workflows" && f.message.includes("call_tool")));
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

test("catches hardcoded flash/pro model pins in .agents/skills/*/scripts/*.py", async () => {
  const tmp = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-agents-"));
  try {
    const repo = await buildCleanRepo(tmp);
    await writeFile(
      path.join(repo, ".agents/skills/demo/scripts/pinned.py"),
      'res = await agent("hi", model="flash")\nother = await agent("yo", model="pro")\n',
    );
    const { status, findings } = runCheck(repo);
    assert.equal(status, 1);
    const hits = findings.filter(
      (f) => f.check === "workflows" && f.file === ".agents/skills/demo/scripts/pinned.py",
    );
    assert.equal(hits.length, 2);
    assert.match(hits[0].message, /hardcoded model tier pin/);
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
});

test("enforces pstack@cursor-plugins registration when .claude/settings.json exists", async () => {
  const tmp = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-agents-"));
  try {
    const repo = await buildCleanRepo(tmp);
    await writeFile(
      path.join(repo, ".claude/settings.json"),
      JSON.stringify({ model: "opus[1m]" }),
    );
    const failRun = runCheck(repo);
    assert.equal(failRun.status, 1);
    assert.ok(
      failRun.findings.some(
        (f) => f.check === "settings" && f.message.includes("pstack@cursor-plugins"),
      ),
    );
    assert.ok(
      failRun.findings.some((f) => f.check === "settings" && f.message.includes("cursor-plugins")),
    );

    await writeFile(
      path.join(repo, ".claude/settings.json"),
      JSON.stringify({
        extraKnownMarketplaces: {
          "cursor-plugins": { source: { source: "github", repo: "cursor/plugins" } },
        },
        enabledPlugins: { "pstack@cursor-plugins": true },
      }),
    );
    const passRun = runCheck(repo);
    assert.equal(passRun.status, 0, JSON.stringify(passRun.findings));
  } finally {
    await rm(tmp, { recursive: true, force: true });
  }
});

test("bans /Users/ and /home/ local paths in active agent docs and allows absent .agents/skills and .agents/rules", async () => {
  const tmp = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-agents-"));
  try {
    const repo = await buildCleanRepo(tmp);
    await rm(path.join(repo, ".agents/skills"), { recursive: true, force: true });
    await rm(path.join(repo, ".agents/rules"), { recursive: true, force: true });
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

test("scans all .agents/**/*.md, README.md, and scripts/gauntlet/README.md for local paths and sketches/core-loop/tools/ for retired tokens", async () => {
  const tmp = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-agents-"));
  try {
    const repo = await buildCleanRepo(tmp);
    await mkdir(path.join(repo, ".agents/notes"), { recursive: true });
    await mkdir(path.join(repo, "scripts/gauntlet"), { recursive: true });
    await mkdir(path.join(repo, "sketches/core-loop/tools/coordinator"), { recursive: true });

    await writeFile(
      path.join(repo, ".agents/handoff.md"),
      "# Handoff\nSee /home/alice/scratch/plan.md\n",
    );
    await writeFile(path.join(repo, ".agents/notes/sub.md"), "# Sub\nSee /Users/bob/private.md\n");
    await writeFile(path.join(repo, "README.md"), "# Repo\nPath: /home/carol/repo\n");
    await writeFile(
      path.join(repo, "scripts/gauntlet/README.md"),
      "# Gauntlet\nPath: /Users/dave/gauntlet\n",
    );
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
      findings.some((f) => f.check === "local-path" && f.file === "scripts/gauntlet/README.md"),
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
