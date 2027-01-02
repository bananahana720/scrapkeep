import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { readFileSync, readdirSync } from "node:fs";
import path from "node:path";
import test from "node:test";
import { gameArgv, parseArgs } from "./frametime-check.mjs";
import { REPO_ROOT } from "./lib/cli.mjs";
import { playerSoundEnv } from "./play.mjs";

const OTHERS = {
  "play.mjs": { lists: 1, why: "a person plays", proof: /playerSoundEnv\(process\.env\)/ },
  "start-drive.mjs": { lists: 1, why: "a person drives", proof: /if \(values\.window\) \{/ },
  "frametime-check.mjs": {
    lists: 1,
    why: "gameArgv silences the bot, tested below; without the bot a person plays",
    proof: /const game = gameArgv\(args\);/,
  },
  "gate/display-run.mjs": {
    lists: 1,
    why: "its callers say it, tested below; captures say it here",
    proof: /const flags = \[[^\]]*"--audio-driver",\s*"Dummy",?\s*\]/,
  },
  "live-loading.mjs": {
    lists: 1,
    why: "the words after it in the same command",
    proof: /"--path", [^\]]*\]\),\s*"--audio-driver",\s*"Dummy"/,
  },
  "pace-sim.mjs": {
    lists: 2,
    why: "start() adds it",
    proof: /spawn\(requireGodotBinary\(\), \["--headless", \.\.\.args\]/,
  },
  "pickups-seen.mjs": {
    lists: 1,
    why: "the next words of the same command",
    proof: /\.\.\.drawing\],\s*\.\.\.\["--audio-driver", "Dummy"/,
  },
  "power-read.mjs": {
    lists: 1,
    why: "both of its commands",
    proof: /argv: \["--headless", \.\.\.tool[^]*const view = \["--audio-driver", "Dummy"/,
  },
};

const code = (text) => text.replace(/(^|\s)\/\/.*$/gm, "$1").replace(/\/\*[^]*?\*\//g, "");

function startLists(text) {
  const lists = [];
  for (const hit of text.matchAll(/"--path"/g)) {
    let from = hit.index;
    for (let depth = 0; from >= 0; from--) {
      if (text[from] === "]") depth++;
      if (text[from] === "[" && depth-- === 0) break;
    }
    // quirk: a "--path" that is only looked for stands in no list.
    if (from < 0) continue;
    let to = from + 1;
    for (let depth = 1; to < text.length && depth > 0; to++) {
      if (text[to] === "[") depth++;
      if (text[to] === "]") depth--;
    }
    lists.push(text.slice(from, to));
  }
  return lists;
}

function always(list, at) {
  if (/(\?|:|&&|\|\|)\s*$/.test(list.slice(0, at))) return false;
  let depth = 0;
  for (let i = at - 1; i > 0; i--) {
    if ("])".includes(list[i])) depth++;
    if ("[(".includes(list[i]) && depth-- === 0) {
      if (list.slice(i - 3, i + 1) !== "...[") return false;
      depth = 0;
    }
  }
  return true;
}

function silent(list) {
  const words = /"--headless"|"--audio-driver",\s*"Dummy"|\.\.\.silence\(args\)/g;
  return [...list.matchAll(words)].some((word) => always(list, word.index));
}

const loud = (text) => startLists(code(text)).filter((list) => !silent(list));

function tools() {
  const scripts = path.join(REPO_ROOT, "scripts");
  return readdirSync(scripts, { recursive: true })
    .filter((file) => file.endsWith(".mjs") && !file.endsWith(".test.mjs"))
    .map((file) => ({ file, text: readFileSync(path.join(scripts, file), "utf8") }));
}

test("every start of the game by a tool is silent", () => {
  const found = {};
  let seen = 0;
  for (const { file, text } of tools()) {
    seen += startLists(code(text)).length;
    const lists = loud(text).filter((list) => !/^\["config"|indexOf\(/.test(list));
    if (lists.length > 0) found[file] = lists.length;
    if (OTHERS[file]) assert.match(code(text), OTHERS[file].proof, `${file}: ${OTHERS[file].why}`);
  }
  assert.ok(seen > 20, `only ${seen} starts found`);
  const allowed = Object.entries(OTHERS).map(([file, { lists }]) => [file, lists]);
  assert.deepEqual(found, Object.fromEntries(allowed));
});

test("whoever opens a window through display-run is silent", () => {
  const callers = tools().filter(
    ({ file, text }) => file !== "gate/display-run.mjs" && /\brunWindowed\b/.test(text),
  );
  assert.ok(callers.length >= 2);
  for (const { file, text } of callers) {
    const words = code(text).match(/const ENGINE_ARGS = (\[[^\]]*\])/);
    assert.ok(words && silent(words[1]), `${file}: ENGINE_ARGS plays sound`);
    const starts = [...code(text).matchAll(/\b(?:runWindowed|window)\(\{[^]*?\}\)/g)];
    assert.ok(starts.length > 0, `${file}: no start found`);
    for (const [start] of starts) assert.match(start, /engineArgs: ENGINE_ARGS/, file);
  }
});

test("a planted start with sound is found, a silent one is not", () => {
  for (const start of [
    '["--path", path.join(a, b[0]), "--windowed"]',
    '[...(quick ? ["--headless"] : []), "--path", dir]',
    '[quick ? "--headless" : "--windowed", "--path", dir]',
    '[quick ? "--windowed" : "--headless", "--path", dir]',
    '[...(quick && ["--headless"]), "--path", dir]',
    '[...(quick ? ["--audio-driver", "Dummy"] : []), "--path", dir]',
    '["--path", dir, // "--headless"\n "--windowed"]',
    '["--path", dir, /* "--headless" */ "--windowed"]',
  ])
    assert.equal(loud(start).length, 1, start);
  for (const start of [
    '["--audio-driver", "Dummy", "--path", dir]',
    '["--headless", "--path", dir, ...more]',
    '["--path", path.join(a, b[0]), ...(c ? ["x"] : []), ...["--audio-driver", "Dummy"]]',
  ])
    assert.equal(loud(start).length, 0, start);
});

test("the frame times' bot plays silently unless --sound asks for it", () => {
  assert.deepEqual(gameArgv(parseArgs(["--self-play"])).slice(0, 2), ["--audio-driver", "Dummy"]);
  assert.ok(!gameArgv(parseArgs(["--self-play", "--sound"])).includes("Dummy"));
});

test("the game a person starts has a sound id of its own, or the one they give it", () => {
  assert.equal(playerSoundEnv({ A: "1" }).PULSE_PROP, "application.id=scrapkeep-play");
  assert.equal(playerSoundEnv({ A: "1" }).A, "1");
  assert.equal(playerSoundEnv({ PULSE_PROP: "x=y" }).PULSE_PROP, "x=y");
});

test(
  "a thread's game server starts the engine silently",
  { skip: process.platform === "win32" },
  () => {
    const folder = path.join(REPO_ROOT, "tools/godot-mcp");
    const wrapper = path.join(folder, "silent-godot.sh");
    const env = { ...process.env, GODOT_MCP_ENGINE: "/bin/echo" };
    const run = spawnSync(wrapper, ["--path", "a b"], { env, encoding: "utf8" });
    assert.equal(run.stdout.trim(), "--audio-driver Dummy --path a b");
    const server = readFileSync(path.join(folder, "run.sh"), "utf8");
    assert.match(server, /^export .*GODOT_PATH="\$repo\/tools\/godot-mcp\/silent-godot\.sh"$/m);
  },
);
