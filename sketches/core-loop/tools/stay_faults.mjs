// Proves the checks of a place to stay and of a Warden that comes down: plants one fault at a time in the game's code and sees that its check turns red.
//   GODOT_BIN=... node sketches/core-loop/tools/stay_faults.mjs [--jobs=4] [--only=name]
// First every test runs without a fault. Several games run side by side in one checkout: a game says READY once all its
// scripts are loaded, and only then is its fault taken out and the next one put in. The files are as before at the end,
// also after Ctrl-C. One line for each result, and exit code 0 only when all is as it should be.
import { execFileSync, spawn } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { userDataEnv } from "../../../scripts/godot-home.mjs";

const STAY = "src/world/stay_place.gd";
const DOWN = "src/world/warden_release.gd";
// name, test, file, the code, the fault in its place, the check that must turn red
const FAULTS = [
  ["base-plate-turns", "stay_wheel", "src/world/sluice_wheel.gd", "const WHEEL_FROM_Z := 0.47", "const WHEEL_FROM_Z := 0.45", "stage 5: the wheel turns and never goes into the ground"],
  ["never-closes", "stay_wheel", STAY, "if not moving and _closed < 1.0 and _finished():", "if false:", "stage 5: after the last step the plate closes it and it stands still"],
  ["sluice-turns-whole", "stay_wheel", "src/world/overtime.gd", 'SluiceWheel.take_off(wheel_glb.find_child("Wheel", true, false) as MeshInstance3D)', 'wheel_glb.find_child("Wheel", true, false) as MeshInstance3D', "and its stand does not move"],
  ["broken-sent-again", "stay_room", STAY, "_world().director.landed(group.tag)", "_standing_of(group.tag)", "machines broken as they land are not sent again at once"],
  ["counted-twice", "stay_room", STAY, '\t\tgroup.tag = ""\n\t\tif group.due == 0:', "\t\tif group.due == 0:", "and it is not forgotten: it comes when there is room"],
  ["turns-when-full", "stay_room", STAY, '_kind_for({}) != "" and _finds_room()', '_kind_for({}) != ""', "it stands still while the park is full"],
  ["closed-too-soon", "stay_event", STAY, '_warden_fell and not (_row.has("event") and step == 0)', "_warden_fell", "the Warden has fallen first: no plate closes the wheel, for a hit still opens the way"],
  ["pays-the-dead", "stay_event", STAY, "if _still >= 0.0 and _ctx.flow.in_stage():", "if _still >= 0.0:", "whoever dies while the rock still moves is not paid"],
  ["over-the-limit", "stay_room", STAY, "mini(group.due, room)", "group.due", "and asks for that one only"],
  ["solid-mast", "stay_mast", "src/world/stay_mast.gd", '"passable": true', '"passable": false', "a ball at 6 m/s goes through mast 1 as if it were not there"],
  ["lands-on-the-ball", "warden_release", DOWN, "var room := _room(warden, ball, stand)", "var room := 1.0", "it does not come down on a ball at 60 Hz"],
  ["never-gives-way", "warden_release", DOWN, "const GIVE_RATE := 8.0", "const GIVE_RATE := 0.0", "and it has made room before the ball is there at 60 Hz"],
  ["no-mark-while-it-waits", "warden_release", DOWN, "(1.0 if _waits else MARK_COMING) if coming else 0.0", "0.0", "the ground shows its place while it waits at 60 Hz"],
  ["camera-body-stays", "warden_release", "src/combat/warden.gd", "\t\t\tshell.collision_layer = 0\n", "", "nor does one it is given while it sleeps"],
].map(([name, test, file, code, fault, check]) => ({ name, test, file, code, fault, check }));

const arg = (name, or) => process.argv.find((a) => a.startsWith(`--${name}=`))?.slice(name.length + 3) ?? or;
const jobs = Number(arg("jobs", 4));
const only = arg("only", "");
const LIMIT_S = 180;
const project = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const godot = process.env.GODOT_BIN;
if (!godot || !fs.existsSync(godot)) throw new Error("set GODOT_BIN");

const faults = FAULTS.filter((f) => f.name.includes(only));
const files = [...new Set(faults.map((f) => f.file))];
const before = new Map(files.map((f) => [f, fs.readFileSync(path.join(project, f), "utf8")]));
if (execFileSync("git", ["status", "--porcelain", "--", ...files], { cwd: project, encoding: "utf8" }).trim()) throw new Error("commit first: a file that gets a fault has changes");
for (const f of faults) if (before.get(f.file).split(f.code).length !== 2) throw new Error(`${f.name}: its code is not in ${f.file} exactly once`);

const homes = fs.mkdtempSync(path.join(os.tmpdir(), "stay-faults-"));
const children = new Set();
const restore = () => before.forEach((text, f) => fs.writeFileSync(path.join(project, f), text));
for (const signal of ["SIGINT", "SIGTERM", "SIGHUP"]) {
  process.on(signal, () => {
    for (const child of children) child.kill("SIGKILL");
    restore();
    fs.rmSync(homes, { recursive: true, force: true });
    process.exit(130);
  });
}

// The answer of a check in a log: PASS, FAIL or nothing yet.
const lineOf = (text, check) => text.split("\n").find((line) => line.startsWith(`[${check}]`) && /-> (PASS|FAIL)\s*$/.test(line));

// Starts one game. "ready" comes when its scripts are loaded, "done" with its log when it has ended or has answered.
function play(name, test, check) {
  const home = path.join(homes, name);
  fs.mkdirSync(home);
  const began = Date.now();
  const fps = /fixed-fps=(\d+)/.exec(fs.readFileSync(path.join(project, `tests/${test}_test.gd`), "utf8"))[1];
  const child = spawn(godot, ["--headless", "--audio-driver", "Dummy", "--fixed-fps", fps, "--path", project, "--script", `res://tests/${test}_test.gd`], { env: { ...process.env, HOME: home, ...userDataEnv(home) } });
  children.add(child);
  let text = "";
  let late = false;
  const { promise: ready, resolve: isReady } = Promise.withResolvers();
  const { promise: done, resolve: isDone } = Promise.withResolvers();
  const timer = setTimeout(() => {
    late = true;
    child.kill("SIGKILL");
  }, LIMIT_S * 1000);
  const take = (chunk) => {
    text += chunk;
    if (/^READY$/m.test(text)) isReady();
    if (check && lineOf(text, check)) child.kill("SIGKILL");
  };
  child.stdout.setEncoding("utf8").on("data", take);
  child.stderr.setEncoding("utf8").on("data", take);
  child.on("close", (code) => {
    clearTimeout(timer);
    children.delete(child);
    isReady();
    isDone({ text, code, late, seconds: Math.round((Date.now() - began) / 1000) });
  });
  return { ready, done };
}

let bad = 0;
const say = (good, line) => {
  bad += good ? 0 : 1;
  console.log(line);
};
const running = new Set();
async function start(name, test, fault, judge) {
  while (running.size >= jobs) await Promise.race(running);
  const at = fault && path.join(project, fault.file);
  if (fault) fs.writeFileSync(at, before.get(fault.file).replace(fault.code, () => fault.fault));
  const game = play(name, test, fault?.check);
  const job = game.done.then(judge).finally(() => running.delete(job));
  running.add(job);
  await game.ready;
  if (fault) fs.writeFileSync(at, before.get(fault.file));
}

try {
  const clean = new Map();
  for (const test of new Set(faults.map((f) => f.test))) {
    await start(`clean-${test}`, test, null, ({ text, code, late, seconds }) => {
      clean.set(test, text);
      const red = text.split("\n").filter((line) => /-> FAIL\s*$/.test(line));
      const good = code === 0 && !red.length && /^READY$/m.test(text);
      say(good, `CLEAN       ${test}: ${good ? "green" : `RED${late ? `, stopped after ${LIMIT_S} s` : ""}, exit ${code}`}, ${text.split("\n").filter((line) => /-> PASS\s*$/.test(line)).length} checks passed, ${seconds} s`);
      for (const line of red.length || good ? red : text.split("\n").filter((l) => /ERROR/.test(l)).slice(0, 5)) console.log(`            ${line}`);
    });
  }
  for (const fault of faults) {
    await start(fault.name, fault.test, fault, ({ text, late, seconds }) => {
      const line = lineOf(text, fault.check);
      const caught = line && /-> FAIL\s*$/.test(line);
      const why = !line ? (late ? `no answer in ${LIMIT_S} s` : "the check never spoke") : line;
      say(caught, `${caught ? "CAUGHT     " : "NOT CAUGHT "} ${fault.name}: ${why} (${seconds} s)`);
    });
  }
  await Promise.all(running);
  // A check that is red without a fault proves nothing when it is red with one.
  for (const fault of faults) if (!/-> PASS\s*$/.test(lineOf(clean.get(fault.test) ?? "", fault.check) ?? "")) say(false, `NOT USABLE  ${fault.name}: its check is not green without the fault`);
} finally {
  restore();
  fs.rmSync(homes, { recursive: true, force: true });
}
const left = execFileSync("git", ["status", "--porcelain", "--", ...files], { cwd: project, encoding: "utf8" }).trim();
say(!left, left ? `FILES       NOT as before: ${left}` : "FILES       as before");
console.log(bad ? `RESULT      ${bad} not as it should be` : `RESULT      all good: ${faults.length} of ${faults.length} caught`);
process.exitCode = bad ? 1 : 0;
