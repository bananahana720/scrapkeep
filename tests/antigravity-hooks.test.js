import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import {
  defaultInspectProjectGodot,
  evaluateHook,
  formatHookOutput,
} from "../.agents/hooks/safety-gate.mjs";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const hookScript = path.join(root, ".agents/hooks/safety-gate.mjs");

function runHookCliRaw(payloadOrRaw) {
  const input = typeof payloadOrRaw === "string" ? payloadOrRaw : JSON.stringify(payloadOrRaw);
  const child = spawnSync(process.execPath, [hookScript], { input, encoding: "utf8" });
  assert.equal(child.status, 0, child.stderr);
  return child.stdout;
}

function runHookCli(payloadOrRaw) {
  return JSON.parse(runHookCliRaw(payloadOrRaw));
}

test("denies force pushes (including with git -C / global flags), npm publish, gh repo delete, and live Godot save access", () => {
  for (const cmd of [
    "git push --force origin feat",
    "git -C some-dir push --force origin feat",
    "git --no-pager push -f origin feat",
    "git push -fu origin feat",
    "git push origin +main",
    "npm publish",
    "gh repo delete owner/repo",
    "rm -rf ~/.local/share/godot/app_userdata/core-loop/save.json",
  ]) {
    const res = evaluateHook({
      toolCall: { name: "run_command", args: { CommandLine: cmd } },
      cwd: root,
    });
    assert.equal(res.decision, "deny", `Expected deny for: ${cmd}`);
  }

  for (const [toolName, key] of [
    ["edit_file", "Path"],
    ["write_file", "Path"],
    ["write_to_file", "TargetFile"],
    ["replace_file_content", "TargetFile"],
    ["multi_replace_file_content", "AbsolutePath"],
    ["read_file", "Path"],
    ["view_file", "AbsolutePath"],
    ["grep_search", "SearchPath"],
    ["find_by_name", "SearchDirectory"],
    ["list_dir", "DirectoryPath"],
    ["Read", "file_path"],
  ]) {
    const res = evaluateHook({
      toolCall: {
        name: toolName,
        args: { [key]: "/home/someone/.local/share/godot/app_userdata/core-loop/settings.cfg" },
      },
      cwd: root,
    });
    assert.equal(res.decision, "deny", `Expected deny for ${toolName} (${key}) on live save`);

    const scratchRes = evaluateHook({
      toolCall: {
        name: toolName,
        args: { [key]: `${root}/artifacts/local/xdg/app_userdata/core-loop/settings.cfg` },
      },
      cwd: root,
    });
    assert.equal(
      scratchRes.decision,
      "allow",
      `Expected allow for ${toolName} (${key}) under artifacts/local`,
    );
  }
});

test("denies git commit (including relative git -C and chained git add && git commit) when McpBridge is in project.godot", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-hook-"));
  const sub = path.join(tmp, "repo");
  try {
    const git = (...args) => {
      const r = spawnSync("git", args, {
        cwd: sub,
        encoding: "utf8",
        env: {
          ...process.env,
          GIT_AUTHOR_NAME: "Test",
          GIT_AUTHOR_EMAIL: "test@example.invalid",
          GIT_COMMITTER_NAME: "Test",
          GIT_COMMITTER_EMAIL: "test@example.invalid",
        },
      });
      assert.equal(r.status, 0, r.stderr);
      return r.stdout;
    };
    mkdirSync(path.join(sub, "sketches/core-loop"), { recursive: true });
    git("init", "-q");
    writeFileSync(
      path.join(sub, "sketches/core-loop/project.godot"),
      '[autoload]\nMcpBridge="*res://addons/mcp/bridge.gd"\n',
    );

    const chained = runHookCli({
      toolCall: {
        name: "run_command",
        args: { CommandLine: 'git add -A && git commit -m "chained"' },
      },
      cwd: sub,
    });
    assert.equal(chained.decision, "deny");
    assert.match(chained.reason, /McpBridge/);

    const amCommit = runHookCli({
      toolCall: { name: "run_command", args: { CommandLine: 'git commit -am "combined"' } },
      cwd: sub,
    });
    assert.equal(amCommit.decision, "deny");
    assert.match(amCommit.reason, /McpBridge/);

    const pathspecCommit = runHookCli({
      toolCall: {
        name: "run_command",
        args: { CommandLine: 'git commit -m "pathspec" -- sketches/core-loop/project.godot' },
      },
      cwd: sub,
    });
    assert.equal(pathspecCommit.decision, "deny");
    assert.match(pathspecCommit.reason, /McpBridge/);

    for (const cmd of [
      'git commit -m "pf-eq" --pathspec-from-file=paths.txt',
      'git commit -m "pf-sp" --pathspec-from-file paths.txt',
    ]) {
      const pfCommit = runHookCli({
        toolCall: { name: "run_command", args: { CommandLine: cmd } },
        cwd: sub,
      });
      assert.equal(pfCommit.decision, "deny", `Expected deny for: ${cmd}`);
      assert.match(pfCommit.reason, /McpBridge/);
    }

    git("add", "sketches/core-loop/project.godot");
    const relCommit = runHookCli({
      toolCall: { name: "run_command", args: { CommandLine: 'git -C repo commit -m "rel"' } },
      cwd: tmp,
    });
    assert.equal(relCommit.decision, "deny");
    assert.match(relCommit.reason, /McpBridge/);

    const subdirCommit = runHookCli({
      toolCall: { name: "run_command", args: { CommandLine: 'git commit -m "from-subdir"' } },
      cwd: path.join(sub, "sketches/core-loop"),
    });
    assert.equal(subdirCommit.decision, "deny");
    assert.match(subdirCommit.reason, /McpBridge/);

    writeFileSync(
      path.join(sub, "sketches/core-loop/project.godot"),
      '[application]\nconfig/name="core-loop"\n',
    );
    git("add", "sketches/core-loop/project.godot");

    const allowed = runHookCli({
      toolCall: { name: "run_command", args: { CommandLine: 'git -C repo commit -m "clean"' } },
      cwd: tmp,
    });
    assert.equal(allowed.decision, "allow");
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("prompts (ask) on pushes to main, global-flag reset/branch, package mutations, gh repo/api, package.json edits, and bad stdin", () => {
  for (const cmd of [
    "git push",
    "git push origin main",
    "git -C repo push -u origin main",
    "git push origin HEAD:main",
    "npm install foo",
    "npm i bar",
    "npm uninstall baz",
    "gh api -X POST repos/owner/repo/issues",
    "gh repo edit owner/repo",
    "git -C repo reset --hard HEAD~1",
    "git push origin --delete feat",
    "git push origin -ud feat",
    "git push origin :feat",
    "git -c core.autocrlf=false branch -D old-branch",
    "git branch -f moved-branch HEAD~1",
    "git branch -d --force old-branch",
    "git branch -M renamed-branch",
    "git branch -C copied-branch",
    "git branch -vM renamed-branch",
  ]) {
    const res = evaluateHook({
      toolCall: { name: "run_command", args: { CommandLine: cmd } },
      cwd: root,
    });
    assert.equal(res.decision, "ask", `Expected ask for: ${cmd}`);
  }

  const badJson = runHookCli("{not valid json");
  assert.equal(badJson.decision, "ask");
});

test("allows safe commands and edits including npm ci, scratch Godot save paths under artifacts/local/, and feature-branch pushes", () => {
  for (const cmd of [
    "npm ci",
    "npm run check:docs",
    "git push -u origin aifirstify_repo_gemini_workflows",
    "git -C repo status -sb",
    "cat artifacts/local/verify-game/run1/.local/share/godot/app_userdata/core-loop/profile.json",
    "XDG_DATA_HOME=/repo/artifacts/local/home ls /repo/artifacts/local/home/.local/share/godot/app_userdata/core-loop",
  ]) {
    const res = runHookCli({
      toolCall: { name: "run_command", args: { CommandLine: cmd } },
      cwd: root,
    });
    assert.equal(res.decision, "allow", `Expected allow for: ${cmd}`);
  }

  for (const scratchPath of [
    path.join(root, "GEMINI.md"),
    path.join(
      root,
      "artifacts/local/verify-game/run1/.local/share/godot/app_userdata/core-loop/profile.json",
    ),
    "artifacts/local/test-home/.local/share/godot/app_userdata/core-loop/settings.cfg",
  ]) {
    const safeEdit = runHookCli({
      toolCall: { name: "edit_file", args: { Path: scratchPath } },
      cwd: root,
    });
    assert.equal(safeEdit.decision, "allow", `Expected allow for edit_file: ${scratchPath}`);
  }

  for (const bypassCmd of [
    "cat artifacts/local/../../../home/someone/.local/share/godot/app_userdata/core-loop/profile.json",
    "cp artifacts/local/run/.local/share/godot/app_userdata/core-loop/save.json ~/.local/share/godot/app_userdata/core-loop/save.json",
    "echo hi>~/.local/share/godot/app_userdata/core-loop/save.json",
    "rm -rf ~/.local/share/godot/app_userdata/core-loop/artifacts/local/x",
    "rm -rf ~/.local/share/godot/app_userdata/core-loop/{save.json,x/artifacts/local/y}",
    "rm -rf /home/someone/.local/share/godot/app_userdata/core-loop/artifacts/local/x",
    "rm -rf /home/someone/.local/share/godot/app_userdata/core-loop/artifacts/local/.local/share/godot/app_userdata/core-loop",
    "cat $HOME/artifacts/local/x/.local/share/godot/app_userdata/core-loop/save.json",
    "cat artifacts/local/*/.local/share/godot/app_userdata/core-loop/save.json",
    "cat artifacts/local/'..'/../../home/someone/.local/share/godot/app_userdata/core-loop/save.json",
    'cat artifacts/local/".."/../../home/someone/.local/share/godot/app_userdata/core-loop/save.json',
    "cat artifacts/local/..\\/..\\/home/someone/.local/share/godot/app_userdata/core-loop/save.json",
  ]) {
    const res = evaluateHook({
      toolCall: { name: "run_command", args: { CommandLine: bypassCmd } },
      cwd: root,
    });
    assert.equal(res.decision, "deny", `Expected deny for live-save bypass: ${bypassCmd}`);
  }
});

test("defaultInspectProjectGodot fast-paths clean project.godot without spawning git and bounds git calls to 3000ms", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-fastpath-"));
  try {
    mkdirSync(path.join(tmp, ".git"));
    mkdirSync(path.join(tmp, "sketches/core-loop/src"), { recursive: true });
    writeFileSync(
      path.join(tmp, "sketches/core-loop/project.godot"),
      '[application]\nconfig/name="core-loop"\n',
    );

    const calls = [];
    const spySpawn = (cmd, args, opts) => {
      calls.push({ cmd, args, opts });
      return { status: 0, stdout: "" };
    };

    assert.equal(
      defaultInspectProjectGodot(path.join(tmp, "sketches/core-loop/src"), {
        checkWorkingTree: false,
        spawn: spySpawn,
      }),
      false,
    );
    assert.equal(calls.length, 0);

    writeFileSync(
      path.join(tmp, "sketches/core-loop/project.godot"),
      '[autoload]\nMcpBridge="*res://addons/mcp/bridge.gd"\n',
    );
    assert.equal(
      defaultInspectProjectGodot(tmp, { checkWorkingTree: true, spawn: spySpawn }),
      true,
    );
    assert.equal(calls.length, 0);

    const spyStaged = (cmd, args, opts) => {
      calls.push({ cmd, args, opts });
      if (args.includes("diff")) {
        return { status: 0, stdout: "sketches/core-loop/project.godot\n" };
      }
      if (args.includes("show")) {
        return { status: 0, stdout: '[autoload]\nMcpBridge="x"\n' };
      }
      return { status: 0, stdout: "" };
    };
    assert.equal(
      defaultInspectProjectGodot(tmp, { checkWorkingTree: false, spawn: spyStaged }),
      true,
    );
    assert.equal(calls.length, 2);
    for (const call of calls) {
      assert.equal(call.opts.timeout, 3000);
    }

    const noGitCalls = [];
    assert.equal(
      defaultInspectProjectGodot(os.tmpdir(), {
        checkWorkingTree: false,
        spawn: (cmd, args, opts) => {
          noGitCalls.push(opts);
          return { status: 1, stdout: "" };
        },
      }),
      false,
    );
    assert.ok(noGitCalls.length >= 1);
    for (const opts of noGitCalls) {
      assert.equal(opts.timeout, 3000);
    }
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("denies looking into the folders above the saves on Linux and macOS, and leaves engine builds and templates open", () => {
  const decide = (cmd) =>
    evaluateHook({ toolCall: { name: "run_command", args: { CommandLine: cmd } }, cwd: root })
      .decision;
  for (const cmd of [
    "ls -la ~/.local/share/godot/app_userdata",
    "ls ~/.local/share/godot/app_userdata/",
    "ls ~/.local/share/godot",
    "find /home/someone/.local/share/godot/ -newer x",
    "ls ~/.local/share/godot/*",
    "ls ~/.local/share/godot/app_*/core-loop",
    "for r in ~/.local/share/godot/app_userdata ~/.local/share; do find $r -maxdepth 3; done",
    "ssh mac 'ls -la ~/Library/Application\\ Support/Godot/app_userdata 2>&1 | head'",
    'ls "$HOME/Library/Application Support/Godot"',
  ]) {
    assert.equal(decide(cmd), "deny", `Expected deny for: ${cmd}`);
  }
  for (const cmd of [
    "ls ~/.local/share/godot/export_templates",
    "~/.local/share/godot/4.7.2/Godot_v4.7.2-stable_linux.x86_64 --version",
    "ls artifacts/local/home/.local/share/godot/app_userdata",
    'ls "artifacts/local/state/Library/Application Support/Godot"',
  ]) {
    assert.notEqual(decide(cmd), "deny", `Expected no deny for: ${cmd}`);
  }
});

test("denies macOS live Godot save paths while allowing scratch macOS save paths under artifacts/local/", () => {
  for (const cmd of [
    'rm -rf "$HOME/Library/Application Support/Godot/app_userdata/core-loop/save.json"',
    "rm -rf '/Users/someone/Library/Application Support/Godot/app_userdata/core-loop'",
    "cat ~/Library/Application\\ Support/Godot/app_userdata/core-loop/profile.json",
    "rm -rf /Users/someone/Library/Application Support/Godot/app_userdata/core-loop",
    'cat "artifacts/local/../../Users/someone/Library/Application Support/Godot/app_userdata/core-loop/save.json"',
  ]) {
    const res = evaluateHook({
      toolCall: { name: "run_command", args: { CommandLine: cmd } },
      cwd: root,
    });
    assert.equal(res.decision, "deny", `Expected deny for macOS live save: ${cmd}`);
  }

  for (const [toolName, key] of [
    ["edit_file", "Path"],
    ["write_file", "Path"],
    ["replace_file_content", "TargetFile"],
  ]) {
    const denied = evaluateHook({
      toolCall: {
        name: toolName,
        args: {
          [key]:
            "/Users/someone/Library/Application Support/Godot/app_userdata/core-loop/save.json",
        },
      },
      cwd: root,
    });
    assert.equal(denied.decision, "deny", `Expected deny for ${toolName} on macOS live save`);
  }

  for (const safeCmd of [
    'cat "artifacts/local/godot-home/Library/Application Support/Godot/app_userdata/core-loop/profile.json"',
    "ls '/repo/artifacts/local/state/Library/Application Support/Godot/app_userdata/core-loop'",
  ]) {
    const allowed = runHookCli({
      toolCall: { name: "run_command", args: { CommandLine: safeCmd } },
      cwd: root,
    });
    assert.equal(allowed.decision, "allow", `Expected allow for macOS scratch save: ${safeCmd}`);
  }

  for (const scratchPath of [
    path.join(
      root,
      "artifacts/local/godot-home/Library/Application Support/Godot/app_userdata/core-loop/profile.json",
    ),
    "artifacts/local/state/Library/Application Support/Godot/app_userdata/core-loop/settings.cfg",
  ]) {
    const allowed = runHookCli({
      toolCall: { name: "edit_file", args: { Path: scratchPath } },
      cwd: root,
    });
    assert.equal(
      allowed.decision,
      "allow",
      `Expected allow for edit_file scratch path: ${scratchPath}`,
    );
  }
});

test("guards package-lock.json and non-scripts root package.json mutations while allowing scripts-only edits", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-pkg-hook-"));
  try {
    const pkgPath = path.join(tmp, "package.json");
    const lockPath = path.join(tmp, "package-lock.json");
    const basePkg = {
      name: "scrapkeep",
      version: "1.0.0",
      scripts: { test: "node --test tests/*.test.js" },
      dependencies: { three: "^0.180.0" },
      devDependencies: { oxlint: "1.94.0" },
    };
    writeFileSync(pkgPath, JSON.stringify(basePkg, null, 2) + "\n");
    writeFileSync(lockPath, "{}\n");

    const lockEdit = evaluateHook({
      toolCall: {
        name: "edit_file",
        args: { Path: lockPath, Target: "{}", Replacement: '{"lockfileVersion":3}' },
      },
      cwd: tmp,
    });
    assert.equal(lockEdit.decision, "ask");

    const depEdit = evaluateHook({
      toolCall: {
        name: "edit_file",
        args: {
          Path: "package.json",
          Target: '"three": "^0.180.0"',
          Replacement: '"three": "^0.181.0"',
        },
      },
      cwd: tmp,
    });
    assert.equal(depEdit.decision, "ask");

    const devDepChunkEdit = evaluateHook({
      toolCall: {
        name: "multi_replace_file_content",
        args: {
          AbsolutePath: pkgPath,
          ReplacementChunks: [
            { TargetContent: '"oxlint": "1.94.0"', ReplacementContent: '"oxlint": "2.0.0"' },
          ],
        },
      },
      cwd: tmp,
    });
    assert.equal(devDepChunkEdit.decision, "ask");

    const npmPkgSet = evaluateHook({
      toolCall: {
        name: "run_command",
        args: { CommandLine: "npm pkg set dependencies.foo=1.0.0" },
      },
      cwd: tmp,
    });
    assert.equal(npmPkgSet.decision, "ask");

    const scriptsEdit = runHookCli({
      toolCall: {
        name: "edit_file",
        args: {
          Path: "package.json",
          Target: '"test": "node --test tests/*.test.js"',
          Replacement: '"test": "node --test tests/*.test.js scripts/*.test.mjs"',
        },
      },
      cwd: tmp,
    });
    assert.equal(scriptsEdit.decision, "allow");

    const scriptsWrite = evaluateHook({
      toolCall: {
        name: "write_file",
        args: {
          Path: pkgPath,
          Content:
            JSON.stringify(
              {
                ...basePkg,
                scripts: { test: "node --test tests/*.test.js", lint: "oxlint" },
              },
              null,
              2,
            ) + "\n",
        },
      },
      cwd: tmp,
    });
    assert.equal(scriptsWrite.decision, "allow");
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("denies pkill -f and hooks.json matcher includes read/search tools", () => {
  for (const cmd of ["pkill -f godot", "pkill -9f godot"]) {
    const res = evaluateHook({
      toolCall: { name: "run_command", args: { CommandLine: cmd } },
      cwd: root,
    });
    assert.equal(res.decision, "deny", `Expected deny for: ${cmd}`);
  }
  const ok = evaluateHook({
    toolCall: { name: "run_command", args: { CommandLine: "pkill -9 godot" } },
    cwd: root,
  });
  assert.equal(ok.decision, "allow");

  const hooksCfg = JSON.parse(readFileSync(path.join(root, ".agents/hooks.json"), "utf8"));
  const matcher = hooksCfg["scrapkeep-safety-gate"].PreToolUse[0].matcher;
  for (const tool of [
    "read_file",
    "view_file",
    "grep_search",
    "find_by_name",
    "list_dir",
    "Read",
    "Grep",
    "Glob",
  ]) {
    assert.ok(matcher.split("|").includes(tool), `Expected hooks.json matcher to include ${tool}`);
  }
});

test("denies copying, moving, or linking .godot across worktrees while allowing project.godot and clean rm", () => {
  for (const cmd of [
    "cp -r ../main/sketches/core-loop/.godot sketches/core-loop/.godot",
    "rsync -a ../wt/sketches/core-loop/.godot/ sketches/core-loop/.godot/",
    "mv sketches/core-loop/.godot /tmp/godot-cache",
    "ln -s ../other/sketches/core-loop/.godot sketches/core-loop/.godot",
  ]) {
    const res = evaluateHook({
      toolCall: { name: "run_command", args: { CommandLine: cmd } },
      cwd: root,
    });
    assert.equal(res.decision, "deny", `Expected deny for .godot transfer: ${cmd}`);
  }

  for (const cmd of [
    "cp sketches/core-loop/project.godot /tmp/project.godot.bak",
    "rsync -a --exclude .godot src/ /tmp/dst/",
    "rsync -a --exclude=.godot --filter '- .godot/' src/ /tmp/dst/",
    "rsync -a -f '- .godot' --exclude-from .godot/ignore src/ /tmp/dst/",
    "rm -rf sketches/core-loop/.godot",
    "ls sketches/core-loop/.godot",
    "node scripts/import-stamp.mjs import",
  ]) {
    const res = evaluateHook({
      toolCall: { name: "run_command", args: { CommandLine: cmd } },
      cwd: root,
    });
    assert.equal(res.decision, "allow", `Expected allow for: ${cmd}`);
  }
});

test("prompts (ask) on external shared targets while allowing repo, artifacts/local, /tmp, and Antigravity brain dirs", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-ext-hook-"));
  try {
    const repoA = path.join(tmp, "repo-a");
    const repoB = path.join(tmp, "repo-b");
    mkdirSync(path.join(repoA, ".git"), { recursive: true });
    mkdirSync(path.join(repoA, ".claude"), { recursive: true });
    mkdirSync(path.join(repoB, ".git"), { recursive: true });
    mkdirSync(path.join(repoB, "src"), { recursive: true });
    writeFileSync(path.join(repoB, "src/app.js"), "export const x = 1;\n");

    for (const [toolName, key, targetPath] of [
      ["edit_file", "Path", "~/.config/hypr/hyprland.conf"],
      ["write_file", "Path", "/home/alice/.config/nvim/init.lua"],
      ["edit_file", "Path", "~/.claude/settings.json"],
      ["write_file", "Path", "/Users/alice/.claude/CLAUDE.md"],
      ["edit_file", "Path", "/etc/hosts"],
      ["edit_file", "Path", path.join(repoB, "src/app.js")],
      ["write_file", "Path", "../repo-b/src/new.js"],
    ]) {
      const res = evaluateHook({
        toolCall: { name: toolName, args: { [key]: targetPath } },
        cwd: repoA,
      });
      assert.equal(res.decision, "ask", `Expected ask for ${toolName} on ${targetPath}`);
    }

    for (const cmd of [
      "echo x > ~/.config/hypr/hyprland.conf",
      "echo x>~/.claude/settings.json",
      "tee -a /etc/hosts",
      "rm -f ~/.config/test.conf",
      "sed -i 's/a/b/' /etc/hosts",
      `cp local.txt ${path.join(repoB, "src/app.js")}`,
      `mv ${path.join(repoB, "src/app.js")} ./app.js`,
      `git -C ${repoB} commit -m "outside"`,
    ]) {
      const res = evaluateHook({
        toolCall: { name: "run_command", args: { CommandLine: cmd } },
        cwd: repoA,
      });
      assert.equal(res.decision, "ask", `Expected ask for external shell mutation: ${cmd}`);
    }

    for (const allowedPath of [
      path.join(repoA, ".claude/settings.json"),
      path.join(repoA, "src/index.js"),
      path.join(repoA, "artifacts/local/notes.txt"),
      path.join(repoB, "artifacts/local/ablation/prompt.md"),
      path.join(os.tmpdir(), "scrapkeep-scratch-note.txt"),
      "/tmp/scrapkeep-temp-file.txt",
      "/home/someone/.gemini/antigravity/brain/conv-1/task.md",
      "/home/someone/.t3/userdata/providers/antigravity/abc/antigravity-acp/brain/conv-1/scratch/run.py",
    ]) {
      const res = evaluateHook({
        toolCall: { name: "write_file", args: { Path: allowedPath } },
        cwd: repoA,
      });
      assert.equal(res.decision, "allow", `Expected allow for write_file on ${allowedPath}`);
    }

    for (const allowedCmd of [
      "cat ~/.config/hypr/hyprland.conf",
      "ls /etc",
      `git -C ${repoB} status -sb`,
      "echo ok > /tmp/scrapkeep-out.txt",
      "echo ok > artifacts/local/out.txt",
      "cp ~/.config/sample.conf ./sample.conf",
    ]) {
      const res = evaluateHook({
        toolCall: { name: "run_command", args: { CommandLine: allowedCmd } },
        cwd: repoA,
      });
      assert.equal(res.decision, "allow", `Expected allow for shell command: ${allowedCmd}`);
    }
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("prompts (ask) on engine-version edits and history-rewriting git commands while allowing non-engine project.godot edits", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-engine-hook-"));
  try {
    mkdirSync(path.join(tmp, ".git"), { recursive: true });
    mkdirSync(path.join(tmp, "sketches/core-loop"), { recursive: true });
    const projPath = path.join(tmp, "sketches/core-loop/project.godot");
    writeFileSync(
      projPath,
      [
        "config_version=5",
        "",
        "[application]",
        'config/name="Scrapkeep"',
        'config/features=PackedStringArray("4.7")',
        "",
        "[display]",
        "window/size/viewport_width=1600",
        "",
        "[physics]",
        '3d/physics_engine="Jolt Physics"',
        "",
      ].join("\n"),
    );

    const setupAction = evaluateHook({
      toolCall: {
        name: "edit_file",
        args: {
          Path: ".github/actions/setup-godot/action.yml",
          Target: "4.7.2",
          Replacement: "4.8",
        },
      },
      cwd: tmp,
    });
    assert.equal(setupAction.decision, "ask");

    const featuresEdit = evaluateHook({
      toolCall: {
        name: "edit_file",
        args: {
          Path: projPath,
          Target: 'config/features=PackedStringArray("4.7")',
          Replacement: 'config/features=PackedStringArray("4.8")',
        },
      },
      cwd: tmp,
    });
    assert.equal(featuresEdit.decision, "ask");

    const configVerEdit = evaluateHook({
      toolCall: {
        name: "edit_file",
        args: {
          Path: projPath,
          Edits: [{ Target: "config_version=5", Replacement: "config_version=6" }],
        },
      },
      cwd: tmp,
    });
    assert.equal(configVerEdit.decision, "ask");

    const physicsEngineEdit = evaluateHook({
      toolCall: {
        name: "edit_file",
        args: {
          Path: projPath,
          Target: '3d/physics_engine="Jolt Physics"',
          Replacement: '3d/physics_engine="GodotPhysics3D"',
        },
      },
      cwd: tmp,
    });
    assert.equal(physicsEngineEdit.decision, "ask");

    const displayOnlyEdit = evaluateHook({
      toolCall: {
        name: "edit_file",
        args: {
          Path: projPath,
          Target: "window/size/viewport_width=1600",
          Replacement: "window/size/viewport_width=1920",
        },
      },
      cwd: tmp,
    });
    assert.equal(displayOnlyEdit.decision, "allow");

    for (const cmd of [
      "git rebase main",
      "git rebase -i HEAD~3",
      "git -C sub rebase origin/main",
      'git commit --amend -m "rewrite"',
      "git commit --amend --no-edit",
    ]) {
      const res = evaluateHook({
        toolCall: { name: "run_command", args: { CommandLine: cmd } },
        cwd: tmp,
      });
      assert.equal(res.decision, "ask", `Expected ask for history rewrite: ${cmd}`);
    }

    const normalCommit = evaluateHook({
      toolCall: { name: "run_command", args: { CommandLine: 'git commit -m "feat: add rule"' } },
      cwd: tmp,
    });
    assert.equal(normalCommit.decision, "allow");
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("prompts (ask) on bare godot invocations without save isolation while allowing version/help, isolated runs, and npm/node wrappers", () => {
  for (const cmd of [
    "godot --headless --path sketches/core-loop --quit",
    "/usr/local/bin/godot4 --headless --script test.gd",
    "/opt/Godot_v4.7.2-stable_linux.x86_64 --headless --path sketches/core-loop",
    '"$GODOT_BIN" --headless --path sketches/core-loop --quit',
    '"${GODOT_BIN:-godot}" --headless --path sketches/core-loop --quit',
    "export XDG_DATA_HOME && godot --headless --path sketches/core-loop --quit",
  ]) {
    const res = evaluateHook({
      toolCall: { name: "run_command", args: { CommandLine: cmd } },
      cwd: root,
    });
    assert.equal(res.decision, "ask", `Expected ask for bare godot: ${cmd}`);
  }

  for (const cmd of [
    "godot --version",
    "godot --help",
    '"$GODOT_BIN" --version',
    '"${GODOT_BIN:-godot}" --version',
    "XDG_DATA_HOME=artifacts/local/xdg godot --headless --path sketches/core-loop --quit",
    "HOME=artifacts/local/home XDG_DATA_HOME=artifacts/local/xdg godot --headless --quit",
    "export XDG_DATA_HOME=artifacts/local/xdg && godot --headless --path sketches/core-loop",
    "XDG_DATA_HOME=/tmp/x && export XDG_DATA_HOME && godot --headless --path sketches/core-loop",
    'HOME=/tmp/h; export HOME; "${GODOT_BIN:-godot}" --headless --quit',
    "env HOME=artifacts/local/home godot --headless --quit",
    "npm run sketch:fast -- --base main",
    "node scripts/import-stamp.mjs import",
    "command -v godot",
    "which godot",
  ]) {
    const res = evaluateHook({
      toolCall: { name: "run_command", args: { CommandLine: cmd } },
      cwd: root,
    });
    assert.equal(res.decision, "allow", `Expected allow for: ${cmd}`);
  }
});

test("allows /tmp git worktrees from repo root and quoted multi-line git commit / echo text mentioning restricted commands", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-tmp-wt-"));
  try {
    const tmpWt = path.join(tmp, "ablation-wt");
    mkdirSync(path.join(tmpWt, ".git"), { recursive: true });
    mkdirSync(path.join(tmpWt, "src"), { recursive: true });

    const wtWrite = evaluateHook({
      toolCall: { name: "write_file", args: { Path: path.join(tmpWt, "src/probe.gd") } },
      cwd: root,
    });
    assert.equal(wtWrite.decision, "allow");

    for (const cmd of [
      `rm -rf ${tmpWt}`,
      `git -C ${tmpWt} commit -m "temp worktree commit"`,
      'git commit -m "feat: safety checks\n\n- ask on git rebase\n- deny cp .godot\n- guard > ~/.config/foo"',
      "git commit -m 'notes; git rebase; cp .godot dst'",
      "echo git rebase is blocked",
      'echo "git push --force && cp .godot /tmp/x"',
      'grep -n "git rebase" AGENTS.md',
    ]) {
      const res = evaluateHook({
        toolCall: { name: "run_command", args: { CommandLine: cmd } },
        cwd: root,
      });
      assert.equal(res.decision, "allow", `Expected allow for: ${cmd}`);
    }
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("supports Claude Code PreToolUse payloads, wires .claude/settings.json, and avoids stale AGENTS.md messages", () => {
  const hookSource = readFileSync(hookScript, "utf8");
  assert.doesNotMatch(hookSource, /AGENTS\.md/);
  assert.doesNotMatch(hookSource, /sketches\/core-loop\/package\.json/);

  const claudeSettings = JSON.parse(readFileSync(path.join(root, ".claude/settings.json"), "utf8"));
  assert.ok(Array.isArray(claudeSettings.hooks?.PreToolUse));
  const preEntry = claudeSettings.hooks.PreToolUse[0];
  for (const tool of [
    "Bash",
    "Edit",
    "Write",
    "MultiEdit",
    "NotebookEdit",
    "Read",
    "Grep",
    "Glob",
  ]) {
    assert.ok(
      preEntry.matcher.split("|").includes(tool),
      `Expected .claude/settings.json PreToolUse matcher to include ${tool}`,
    );
  }
  assert.ok(
    preEntry.hooks.some((h) => String(h.command).includes(".agents/hooks/safety-gate.mjs")),
    "Expected .claude/settings.json PreToolUse to invoke .agents/hooks/safety-gate.mjs",
  );
  assert.ok(
    !claudeSettings.permissions?.allow?.includes("Bash(npm run check:skills)"),
    "Dead check:skills allow entry should be removed from .claude/settings.json",
  );

  const deniedBash = runHookCli({
    hook_event_name: "PreToolUse",
    tool_name: "Bash",
    tool_input: { command: "git push --force origin feat" },
    cwd: root,
  });
  assert.equal(deniedBash.hookSpecificOutput?.hookEventName, "PreToolUse");
  assert.equal(deniedBash.hookSpecificOutput?.permissionDecision, "deny");
  assert.doesNotMatch(deniedBash.hookSpecificOutput?.permissionDecisionReason ?? "", /AGENTS\.md/);

  const deniedRead = runHookCli({
    hook_event_name: "PreToolUse",
    tool_name: "Read",
    tool_input: {
      file_path: "/home/someone/.local/share/godot/app_userdata/core-loop/settings.cfg",
    },
    cwd: root,
  });
  assert.equal(deniedRead.hookSpecificOutput?.permissionDecision, "deny");

  const deniedDotGodot = runHookCli({
    hook_event_name: "PreToolUse",
    tool_name: "Bash",
    tool_input: { command: "cp -r ../main/sketches/core-loop/.godot sketches/core-loop/.godot" },
    cwd: root,
  });
  assert.equal(deniedDotGodot.hookSpecificOutput?.permissionDecision, "deny");

  const askedRebase = runHookCli({
    hook_event_name: "PreToolUse",
    tool_name: "Bash",
    tool_input: { command: "git rebase main" },
    cwd: root,
  });
  assert.equal(askedRebase.hookSpecificOutput?.permissionDecision, "ask");

  const askedExternalWrite = runHookCli({
    hook_event_name: "PreToolUse",
    tool_name: "Write",
    tool_input: { file_path: "~/.config/hypr/hyprland.conf", content: "x=1\n" },
    cwd: root,
  });
  assert.equal(askedExternalWrite.hookSpecificOutput?.permissionDecision, "ask");

  const allowedBashStdout = runHookCliRaw({
    hook_event_name: "PreToolUse",
    tool_name: "Bash",
    tool_input: { command: "npm run check:docs" },
    cwd: root,
  });
  assert.equal(allowedBashStdout, "");

  const tmp = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-claude-hook-"));
  try {
    mkdirSync(path.join(tmp, ".git"), { recursive: true });
    const pkgPath = path.join(tmp, "package.json");
    writeFileSync(
      pkgPath,
      JSON.stringify(
        {
          name: "demo",
          scripts: { test: "node --test" },
          dependencies: { three: "^0.180.0" },
        },
        null,
        2,
      ) + "\n",
    );

    const multiEditDeps = runHookCli({
      hook_event_name: "PreToolUse",
      tool_name: "MultiEdit",
      tool_input: {
        file_path: pkgPath,
        edits: [{ old_string: '"three": "^0.180.0"', new_string: '"three": "^0.181.0"' }],
      },
      cwd: tmp,
    });
    assert.equal(multiEditDeps.hookSpecificOutput?.permissionDecision, "ask");

    const editScriptsOnlyStdout = runHookCliRaw({
      hook_event_name: "PreToolUse",
      tool_name: "Edit",
      tool_input: {
        file_path: pkgPath,
        old_string: '"test": "node --test"',
        new_string: '"test": "node --test tests/*.test.js"',
      },
      cwd: tmp,
    });
    assert.equal(editScriptsOnlyStdout, "");
    assert.equal(
      formatHookOutput(
        { hook_event_name: "PreToolUse", tool_name: "Edit", tool_input: { file_path: pkgPath } },
        { decision: "allow", reason: "ok" },
      ),
      null,
    );
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("lets GitHub reads through and asks for every GitHub call that can change something", () => {
  const decide = (CommandLine) =>
    evaluateHook({ toolCall: { name: "run_command", args: { CommandLine } }, cwd: root }).decision;
  for (const cmd of [
    "gh api repos/owner/repo",
    "gh api 'repos/owner/repo/actions/runs?per_page=5&page=2' --paginate --jq '.workflow_runs[] | .id'",
    "gh api repos/owner/repo/pulls -X GET -f state=open 2>&1 | head -5",
    "gh api --method=get repos/owner/repo -H 'Accept: application/json'",
    "gh api -i repos/owner/repo && gh repo view owner/repo --json name",
    "for r in 1 2; do gh api repos/owner/repo/actions/runs/$r -q .status; done",
    'state=$(gh api "repos/owner/$repo" --jq .name); echo "$state"',
    "gh api \\\n  repos/owner/repo",
    'state="$(gh api repos/owner/repo)"',
    "gh repo list owner --limit 5",
    "gh api repos/{owner}/{repo}/pulls",
  ]) {
    assert.equal(decide(cmd), "allow", `Expected allow for: ${cmd}`);
  }
  for (const cmd of [
    "gh api -X DELETE repos/owner/repo/git/refs/heads/x",
    "gh api repos/owner/repo/issues/1 -XPATCH",
    "gh api repos/owner/repo -iXDELETE",
    "gh api repos/owner/repo -X=PUT",
    "gh api repos/owner/repo --method=PUT",
    "gh api repos/owner/repo --method",
    "gh api -X GET repos/owner/repo -X DELETE",
    "gh api repos/owner/repo/issues -f title=x",
    "gh api repos/owner/repo/issues -Fbody=@note.md",
    "gh api repos/owner/repo/issues --raw-field title=x",
    "gh api repos/owner/repo/issues --input body.json",
    "gh api repos/owner/repo -H 'X-HTTP-Method-Override: DELETE'",
    "gh api graphql -f query='mutation { x }'",
    "gh api repos/owner/repo 2>&1 -X DELETE",
    "gh api repos/owner/repo \\\n  -X DELETE",
    "gh api repos/owner/repo '-X' \"DELETE\"",
    "gh api repos/owner/repo; gh api -X DELETE repos/owner/repo/labels/x",
    'bash -c "gh api -X DELETE repos/owner/repo/labels/x"',
    "x=$(gh api -X POST repos/owner/repo/issues)",
    "gh api repos/owner/$(cat name) -X DELETE",
    "gh api repos/owner/repo $EXTRA",
    "gh api repos/owner/repo {-X,DELETE}",
    "gh api {repos/owner/repo,-XDELETE}",
    "gh api repos/owner/repo --new-flag",
    "gh api https://example.com/collect",
    "echo repos/owner/repo | xargs gh api",
    "gh repo create x",
    "gh repo edit owner/repo --visibility private",
    "gh repo sync owner/repo",
    "gh repo $verb owner/repo",
    "gh repo",
    'bash -c "gh api repos/o/r/labels/x --jq \\".a | .b\\" -X DELETE"',
    'bash -c "gh api repos/o/r/labels/x --jq \\".a | .b\\" -f name=y"',
    "G='gh api'; $G -X DELETE repos/o/r/git/refs/heads/x",
    "G='gh api'; $G repos/o/r/issues -f title=x",
    "alias g='gh api'; g repos/o/r/issues -f title=x",
    'C="gh api repos/o/r/issues"; $C -f title=x',
    "alias g='gh api repos/o/r/issues'; g -f title=x",
    "E='x -X DELETE'; gh api repos/o/r/labels/$E",
    "E='x -f name=y'; gh api repos/o/r/labels/$E",
    "gh api repos/o/r > >(cat) -X DELETE",
    "gh api repos/o/r > >(cat) -f name=y",
  ]) {
    assert.equal(decide(cmd), "ask", `Expected ask for: ${cmd}`);
  }
});

test("lets other linked worktrees of the same repository be edited, not the main folder, other repositories or whole worktrees", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-sibling-hook-"));
  const git = (dir, ...args) => {
    const run = spawnSync("git", ["-C", dir, ...args], { encoding: "utf8" });
    assert.equal(run.status, 0, run.stderr);
  };
  try {
    const [main, other, mine, sibling, foreign, forged] = [
      "main",
      "other",
      "mine",
      "sibling",
      "foreign",
      "forged",
    ].map((name) => path.join(tmp, name));
    for (const repo of [main, other]) {
      mkdirSync(path.join(repo, "src"), { recursive: true });
      writeFileSync(path.join(repo, "src/app.js"), "export const x = 1;\n");
      git(repo, "init", "-q");
      git(repo, "add", "-A");
      git(
        repo,
        "-c",
        "user.name=t",
        "-c",
        "user.email=t@t",
        "commit",
        "-qm",
        "start",
        "--no-verify",
      );
    }
    git(main, "worktree", "add", "-q", "--detach", mine);
    git(main, "worktree", "add", "-q", "--detach", sibling);
    git(other, "worktree", "add", "-q", "--detach", foreign);
    symlinkSync(path.join(main, "src"), path.join(sibling, "out"));
    mkdirSync(forged);
    writeFileSync(path.join(forged, ".git"), readFileSync(path.join(sibling, ".git")));

    const shell = (cmd, cwd = mine) =>
      evaluateHook({ toolCall: { name: "run_command", args: { CommandLine: cmd } }, cwd }).decision;
    const edit = (file) =>
      evaluateHook({ toolCall: { name: "write_file", args: { Path: file } }, cwd: mine }).decision;

    for (const cmd of [
      `cp a.gd ${sibling}/src/a.gd`,
      `sed -i 's/1/2/' ${sibling}/src/app.js`,
      `rm ${sibling}/src/app.js`,
      `mkdir -p ${sibling}/src/new/deep`,
      `echo x > ${sibling}/src/new.js`,
      `git -C ${sibling} commit -m fix`,
      `git -C ${sibling} add src/app.js`,
      `git -C ${sibling} merge other-branch`,
      `git -C ${sibling} pull origin main`,
      `rm -f ${sibling}/src/app.js`,
      `mv ${sibling}/src/app.js ${sibling}/src/b.js`,
      `cp -r src ${sibling}/src/fresh`,
    ]) {
      assert.equal(shell(cmd), "allow", `Expected allow for: ${cmd}`);
      assert.equal(shell(cmd, main), "allow", `Expected allow from the main folder for: ${cmd}`);
    }
    assert.equal(edit(path.join(sibling, "src/app.js")), "allow");

    for (const cmd of [
      `cp a.gd ${main}/src/a.gd`,
      `rm ${main}/src/app.js`,
      `git -C ${main} commit -m fix`,
      `cp a.gd ${foreign}/src/a.gd`,
      `git -C ${foreign} commit -m fix`,
      `rm -r ${sibling}`,
      `rm -r ${sibling}/*`,
      `mv ${sibling} /tmp/gone`,
      `rm ${sibling}/.git`,
      `echo x > ${sibling}/out/app.js`,
      `echo x > ${forged}/a.js`,
      `git -C ${sibling} checkout .`,
      `git -C ${sibling} restore .`,
      `git -C ${sibling} reset -q`,
      `git -C ${sibling} clean -d`,
      `git -C ${sibling} stash`,
      `git -C ${sibling} switch x`,
      `git -C ${sibling} rm src/app.js`,
      `git -C ${sibling} config user.name x`,
      `rm -r ${sibling}/src`,
      `rm -fR ${sibling}/src/deep`,
      `rm --recursive ${sibling}/src`,
      `rm ${sibling}/src/*`,
      `rmdir ${sibling}/src`,
      `mv ${sibling}/src /tmp/gone`,
      `mv ${sibling}/src/* /tmp/gone`,
      `rsync -a --delete ./ ${sibling}/`,
      `rsync -a --delete src/ ${sibling}/src/`,
      `rsync --delete-after src/app.js ${sibling}/src/app.js`,
      `rsync --remove-source-files ${sibling}/src/app.js ${sibling}/src/b.js`,
      `rsync -av src/ ${sibling}/src/`,
      `cp -r . ${sibling}`,
      `cp a.js ${sibling}/`,
      `cp -a src/. ${sibling}/src`,
      `cp -r -t ${sibling}/src src`,
      ...["merge", "cherry-pick", "revert", "am"].map((sub) => `git -C ${sibling} ${sub} --abort`),
      `git -C ${sibling} cherry-pick --skip`,
      `git -C ${sibling} revert --quit`,
      `git -C ${sibling} merge --abo`,
      `git -C ${sibling} merge --autostash x`,
      `git -C ${sibling} pull --force`,
      `git -C ${sibling} pull -f`,
      `git -C ${sibling} pull --rebase --autostash`,
      `git -C ${sibling} pull --rebase=merges`,
      `git -C ${sibling} pull -r`,
      `git -C ${sibling} apply -R p.diff`,
      `git -C ${sibling} apply --reverse p.diff`,
      `echo x > ${sibling}/out/../src/app.js`,
      `echo x > ${sibling}/.agents/hooks/safety-gate.mjs`,
      `echo x > ${sibling}/.claude/settings.json`,
    ]) {
      assert.equal(shell(cmd), "ask", `Expected ask for: ${cmd}`);
    }
    for (const file of [
      path.join(main, "src/app.js"),
      path.join(foreign, "src/app.js"),
      path.join(sibling, "out/app.js"),
      path.join(sibling, ".git"),
      path.join(sibling, ".claude/settings.json"),
    ]) {
      assert.equal(edit(file), "ask", `Expected ask for editing ${file}`);
    }
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});
