import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import path from "node:path";
import test from "node:test";
import { REPO_ROOT } from "./lib/cli.mjs";
import { gameArgv, parseArgs } from "./frametime-check.mjs";
import { playerSoundEnv } from "./play.mjs";

// A person listens to other things while our tools run the game. A start is silent when its own argument list says
// --headless or --audio-driver Dummy. These files hold one list each that does not say it, and why that is right:
const OTHERS = {
  "play.mjs": "a person plays",
  "start-drive.mjs": "--window, a person drives",
  "frametime-check.mjs": "the bot is silent, tested below; without it a person plays",
  "gate/display-run.mjs": "its callers with a window say it",
  "live-loading.mjs": "the same command says it, further on",
  "pickups-seen.mjs": "its drawing list says it",
  "power-read.mjs": "both of its commands say it",
};

// Every argument list in the text that starts the game on a project folder.
function startLists(text) {
  const lists = [];
  for (const hit of text.matchAll(/"--path"/g)) {
    let from = hit.index;
    for (let depth = 0; from >= 0; from--) {
      if (text[from] === "]") depth++;
      if (text[from] === "[" && depth-- === 0) break;
    }
    let to = from + 1;
    for (let depth = 1; to < text.length && depth > 0; to++) {
      if (text[to] === "[") depth++;
      if (text[to] === "]") depth--;
    }
    lists.push({
      line: text.slice(0, from).split("\n").length,
      text: text.slice(from, to),
    });
  }
  return lists;
}
// A --headless behind a question mark is not always there.
const silent = (list) =>
  /(?<!\?\s*\[)"--headless"|"--audio-driver",\s*"Dummy"|\.\.\.silence\(args\)/.test(list);
const loud = (text) => startLists(text).filter((list) => !silent(list.text));

test("every start of the game by a tool is silent", () => {
  const scripts = path.join(REPO_ROOT, "scripts");
  const found = {};
  let seen = 0;
  for (const file of readdirSync(scripts, { recursive: true })) {
    if (!file.endsWith(".mjs") || file.endsWith(".test.mjs")) continue;
    const text = readFileSync(path.join(scripts, file), "utf8");
    seen += startLists(text).length;
    // A list without the engine's own words is not a start: git config takes --path too.
    const lists = loud(text).filter((list) => !/"config"|indexOf/.test(list.text));
    if (lists.length > 0) found[file] = lists.length;
  }
  assert.ok(seen > 20, `only ${seen} starts found`);
  assert.deepEqual(found, Object.fromEntries(Object.keys(OTHERS).map((file) => [file, 1])));
});

test("a planted start with sound is found, a silent one is not", () => {
  assert.equal(loud('spawn(godot, ["--path", path.join(a, b[0]), "--windowed"])').length, 1);
  assert.equal(loud('spawn(godot, ["--audio-driver", "Dummy", "--path", dir])').length, 0);
  assert.equal(loud('spawn(godot, ["--headless", "--path", dir, ...more])').length, 0);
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
