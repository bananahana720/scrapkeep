import { existsSync, mkdirSync, mkdtempSync, readFileSync } from "node:fs";
import { once } from "node:events";
import path from "node:path";
import { setTimeout as sleep } from "node:timers/promises";
import { copySave, launch, local, userDir } from "./play-runtime.mjs";
import { settleState } from "./run-state.mjs";

export async function reach(stage, name) {
  const all = stage === "all";
  const boss = stage.startsWith("boss");
  const n = all ? 6 : Number(stage.replace(/^boss/, ""));
  if (!(boss ? [2, 4, 6] : [1, 2, 3, 4, 5, 6]).includes(n))
    throw new Error("Expected 1..6, boss2, boss4, boss6 or all");
  const saves = path.join(local, "saves");
  mkdirSync(saves, { recursive: true });
  const targets = all
    ? ["stage1", "stage2", "stage3", "stage4", "stage5", "stage6", "boss2", "boss4", "boss6"]
    : [name];
  for (const target of targets) {
    if (existsSync(path.join(saves, target))) throw new Error("Save already exists: " + target);
  }
  const out = mkdtempSync(path.join(local, "reach-"));
  console.log(out);
  const dir = path.join(userDir(out), "self-play-reach");
  const file = path.join(dir, "run.json");
  let bot;
  const stop = () => bot?.kill();
  process.once("SIGTERM", stop);
  process.once("SIGINT", stop);
  process.once("SIGHUP", stop);
  bot = launch(out, {
    headless: true,
    engine: ["--fixed-fps", "30"],
    game: [
      "--self-play",
      "--self-play-keys=1",
      "--self-play-eyes=1",
      "--self-play-save=reach",
      "--self-play-stall=600",
      "--self-play-hold=0.5",
      "--self-play-seed=1",
      "--self-play-until=" + (boss || all ? "exit" : "") + n,
    ],
  });
  const done = once(bot, "exit");
  const found = new Set();
  function capture() {
    if (!existsSync(file)) return;
    const { run } = JSON.parse(readFileSync(file));
    if (!run || run.ended || (run.cleared && !run.landed)) return;
    const key = (run.cleared ? "boss" : "stage") + run.stage;
    if (found.has(key) || (!all && key !== (boss ? "boss" : "stage") + n)) return;
    const target = path.join(saves, all ? key : name);
    mkdirSync(target);
    copySave(dir, target);
    found.add(key);
    console.log(target);
  }
  try {
    while (bot.exitCode === null && !bot.signalCode) {
      capture();
      await sleep(50);
    }
    capture();
    if ((await done)[0] !== 0 || found.size !== (all ? 9 : 1))
      throw new Error("Bot did not reach the entrance. See " + out + "/play.log");
    settleState(path.join(out, "state"), { logs: [path.join(out, "play.log")] });
  } finally {
    process.off("SIGTERM", stop);
    process.off("SIGINT", stop);
    process.off("SIGHUP", stop);
    stop();
  }
}
