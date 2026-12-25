import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import {
  chmodSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  realpathSync,
  rmSync,
  statSync,
  utimesSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { after, test } from "node:test";
import { engineBehind, testGodot } from "../lib/godot-runtime.mjs";

const here = import.meta.dirname;
const box = realpathSync(mkdtempSync(path.join(os.tmpdir(), "engine-starter-")));
after(() => rmSync(box, { recursive: true, force: true }));

const mac = process.platform === "darwin";
const engine = path.join(box, "engine/Godot");
const starter = path.join(box, "bin/Godot");
const standIn = path.join(box, "stand-in");
const checkout = path.join(box, "checkout");
const project = path.join(checkout, "sketches/core-loop");
const other = path.join(box, "other-project");
const inHome = mac ? "Library/Application Support" : ".local/share";
const standInData = path.join(standIn, inHome);

// quirk: Like the engine it writes its log before it looks at any argument.
const FAKE_ENGINE = `#!/bin/bash
${mac ? 'data="$HOME/Library/Application Support"' : "case ${XDG_DATA_HOME:-} in /*) data=$XDG_DATA_HOME ;; *) data=$HOME/.local/share ;; esac"}
case $data in "$BOX"/*) ;; *) echo "outside: $data"; exit 9 ;; esac
mkdir -p "$data/godot/app_userdata/core-loop/logs"
echo started > "$data/godot/app_userdata/core-loop/logs/godot.log"
echo "engine: $*"
echo "data: $data"
echo "all: $HOME $XDG_DATA_HOME $XDG_CONFIG_HOME $XDG_CACHE_HOME"
case " $* " in *" --die "*) kill -TERM $$ ;; esac
exit 7
`;

for (const dir of [path.dirname(engine), path.dirname(starter), path.join(checkout, ".git")])
  mkdirSync(dir, { recursive: true });
for (const [dir, name] of [
  [project, "godot/app_userdata/core-loop"],
  [other, "somebody-else"],
]) {
  mkdirSync(dir, { recursive: true });
  writeFileSync(path.join(dir, "project.godot"), `config/custom_user_dir_name="${name}"\n`);
}
writeFileSync(engine, FAKE_ENGINE);
chmodSync(engine, 0o755);
const template = readFileSync(path.join(here, "godot"), "utf8");
writeFileSync(starter, template.replace("@ENGINE@", engine));
chmodSync(starter, 0o755);

const clean = Object.fromEntries(
  Object.entries(process.env).filter(
    ([key]) => !/^(XDG_|CLAUDE|AI_AGENT$|CODEX_|ANTIGRAVITY|GEMINI_CLI$|SCRAPKEEP_)/.test(key),
  ),
);

function start(args, { env = {}, cwd = project, shell = [], file = starter } = {}) {
  rmSync(standIn, { recursive: true, force: true });
  rmSync(path.join(checkout, "artifacts"), { recursive: true, force: true });
  mkdirSync(standIn);
  const [command, ...rest] = [...shell, file, ...args];
  const ran = spawnSync(command, rest, {
    cwd,
    encoding: "utf8",
    env: { ...clean, BOX: box, HOME: standIn, SCRAPKEEP_ALSO_REAL_SAVES: standInData, ...env },
  });
  return { ...ran, data: /^data: (.*)$/m.exec(ran.stdout)?.[1], touched: readdirSync(standIn) };
}

const TEST_START = ["--headless", "--path", ".", "-s", "res://tests/sound_twins_test.gd"];
const shells = ["/bin/sh", "bash", "zsh", "dash"].filter(
  (shell) => spawnSync(shell, ["-c", "exit 0"]).status === 0,
);

function assertOwnFolder(ran, message) {
  assert.equal(ran.status, 7, `${message}: ${ran.stdout}${ran.stderr}`);
  assert.deepEqual(ran.touched, [], `${message}: the stand-in stays empty, logs included`);
  assert.ok(ran.data.startsWith(path.join(checkout, "artifacts/local/engine-home/")), message);
  assert.match(ran.stderr, /^godot: own save folder for this start /, message);
}

test("without the starter the same command writes into the stand-in", () => {
  const ran = start(TEST_START, { file: engine });
  assert.equal(ran.status, 7);
  assert.notDeepEqual(ran.touched, []);
});

test("a tool's start on the real saves gets a folder of its own, in every shell", () => {
  for (const shell of shells) assertOwnFolder(start(TEST_START, { shell: [shell] }), shell);
  const starts = [
    ["--headless", "--path", ".", "--check-only", "-s", "res://scratch.gd"],
    ["--path", ".", "--", "--self-play"],
    ["--path", ".", "--", "--dev"],
    ["--audio-driver", "Dummy", "--path", "."],
    ["--headless", "--editor", "--import"],
  ];
  for (const args of starts) assertOwnFolder(start(args), args.join(" "));
  assertOwnFolder(start(["--path", project], { cwd: box, env: { CLAUDECODE: "1" } }), "an agent");
});

test("an empty or relative XDG_DATA_HOME, //, /./ and /../ are the real folder too", () => {
  const named = mac ? ["/elsewhere"] : ["", "artifacts/local/x", "./x", standInData];
  for (const XDG_DATA_HOME of named)
    assertOwnFolder(start(TEST_START, { env: { XDG_DATA_HOME } }), `named ${XDG_DATA_HOME}`);
  for (const HOME of [`${standIn}/`, `${box}//./bin/../stand-in`])
    assertOwnFolder(start(TEST_START, { env: { HOME } }), `HOME=${HOME}`);
});

test("one of HOME and XDG_DATA_HOME is not enough, the one this system's engine reads decides", () => {
  const own = path.join(box, "own");
  const ownHome = start(TEST_START, { env: { HOME: own, XDG_DATA_HOME: standInData } });
  const ownData = start(TEST_START, { env: { HOME: standIn, XDG_DATA_HOME: own } });
  const [passes, reaches] = mac ? [ownHome, ownData] : [ownData, ownHome];
  assert.equal(passes.status, 7, passes.stdout);
  assert.ok(passes.data.startsWith(own));
  assert.equal(passes.stderr, "", "a full path in the system's temp folder is fine");
  assertOwnFolder(reaches, "the other one");
  const folders = /^all: (.*)$/m.exec(reaches.stdout)[1].split(" ");
  assert.equal(folders.length, 4);
  for (const folder of folders)
    assert.ok(folder.startsWith(path.join(checkout, "artifacts/local/engine-home/")), folder);
});

test("the shape of a home folder is enough, without a stand-in named", () => {
  for (const HOME of ["/home/someone", "/Users/someone"]) {
    if (!mac && HOME.startsWith("/Users")) continue;
    const env = { SCRAPKEEP_ALSO_REAL_SAVES: "", HOME };
    if (HOME.startsWith("/home") && mac) continue;
    assertOwnFolder(start(TEST_START, { env }), HOME);
    assert.equal(start(["--headless"], { cwd: box, env }).status, 78);
  }
});

test("without a checkout to put a folder in, the start is refused with 78", () => {
  const ran = start(["--headless", "-s", "x.gd"], { cwd: box });
  assert.equal(ran.status, 78);
  assert.deepEqual(ran.touched, []);
  assert.equal(ran.stdout, "");
  assert.match(ran.stderr, mac ? /Set HOME to a full path/ : /Set XDG_DATA_HOME to a full path/);
  assert.equal(ran.stderr.trim().split("\n").length, 1);
});

test("an own folder, a player's start, the editor and another project go to the engine untouched", () => {
  const own = path.join(checkout, "artifacts/local/mine");
  const isolated = start(TEST_START, { env: mac ? { HOME: own } : { XDG_DATA_HOME: own } });
  assert.equal(isolated.data, mac ? path.join(own, inHome) : own);
  assert.equal(isolated.stderr, "");
  assert.ok(isolated.stdout.startsWith(`engine: ${TEST_START.join(" ")}\n`));
  for (const args of [[], ["--path", "."], ["-e", "--path", "."]]) {
    const ran = start(args);
    assert.equal(ran.data, standInData, `a player's start: ${args.join(" ")}`);
    assert.equal(ran.stderr, "");
  }
  assert.equal(start(["--headless", "--path", other]).data, standInData);
  assert.equal(start(["--headless", "--version"]).stderr, "");
});

test("a plain start from a linked worktree gets its own folder", () => {
  const git = path.join(checkout, ".git");
  rmSync(git, { recursive: true });
  writeFileSync(git, "gitdir: elsewhere\n");
  try {
    assertOwnFolder(start(["--path", "."]), "linked worktree");
  } finally {
    rmSync(git);
    mkdirSync(git);
  }
});

test("own folders of starts that ended go after a day, those of running ones stay", () => {
  const homes = path.join(checkout, "artifacts/local/engine-home");
  start(TEST_START);
  const old = new Date(Date.now() - 3 * 86_400_000);
  const ended = path.join(homes, "99999999");
  const running = path.join(homes, String(process.pid));
  const fresh = path.join(homes, "99999998");
  for (const dir of [ended, running, fresh]) mkdirSync(dir);
  for (const dir of [ended, running]) utimesSync(dir, old, old);
  const env = { ...clean, BOX: box, HOME: standIn, SCRAPKEEP_ALSO_REAL_SAVES: standInData };
  assert.equal(spawnSync(starter, TEST_START, { cwd: project, env }).status, 7);
  assert.deepEqual([ended, running, fresh].map(existsSync), [false, true, true]);
});

test("words, exit code and signal come through as they are", () => {
  const own = path.join(box, "own");
  const odd = ["--headless", "--", "two words", "*", "", "$HOME", "--die"];
  const ran = start(odd, { env: { HOME: own, XDG_DATA_HOME: own } });
  assert.equal(ran.signal, "SIGTERM");
  assert.match(ran.stdout, /^engine: --headless -- two words \*  \$HOME --die$/m);
});

test("the installer keeps the engine's name and size, and the node scripts see the engine behind it", () => {
  // quirk: The installer refuses a script as the engine, and node is a program that answers --version.
  const real = realpathSync(process.execPath);
  const place = path.join(box, "installed/Godot");
  mkdirSync(path.dirname(place), { recursive: true });
  writeFileSync(place, "older\n");
  const install = (from) =>
    spawnSync("sh", [path.join(here, "install.sh"), from, place], { encoding: "utf8" });
  const ran = install(real);
  assert.equal(ran.status, 0, ran.stderr);
  assert.equal(statSync(place).size, statSync(real).size);
  assert.ok(statSync(place).blocks * 512 < 100_000, "the rest is a hole");
  assert.equal(readFileSync(`${place}.before-starter`, "utf8"), "older\n");
  assert.equal(engineBehind(place), real);
  assert.equal(engineBehind(real), real);
  assert.equal(engineBehind("/not/there"), "/not/there");
  assert.equal(install(place).status, 2, "a starter is no engine");
  assert.ok(existsSync(place));

  const stock = path.join(box, "stock-starter");
  writeFileSync(stock, template.replace("@ENGINE@", "/usr/bin/godot"));
  assert.equal(
    testGodot(stock, { env: {}, exists: () => true, home: "/home/u" }).binary,
    "/home/u/.cache/scrapkeep-engine/godot-tests",
  );
});

test("the starter and the lock in the game know the same switches and the same agents", () => {
  const cpp = readFileSync(
    path.join(here, "../../sketches/core-loop/native/horde_stepper/save_lock.cpp"),
    "utf8",
  );
  const listed = (name) =>
    [...new RegExp(`${name}\\[\\] = \\{([^}]*)\\}`).exec(cpp)[1].matchAll(/"([^"]+)"/g)].map(
      (m) => m[1],
    );
  const cases = /# tool switches[^\n]*\n([\s\S]*?)\)\n/.exec(template)[1];
  const words = cases.split("|").map((word) => word.replaceAll(/[\\\s]/g, ""));
  assert.deepEqual(words.toSorted(), listed("TOOL_SWITCHES").toSorted());
  const agents = [...template.matchAll(/\$\{([A-Z_]+):-\}/g)].map((m) => m[1]);
  for (const name of listed("AGENT_SHELLS")) assert.ok(agents.includes(name), name);
});
