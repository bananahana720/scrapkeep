#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { randomInt } from "node:crypto";
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { parseArgs } from "node:util";
import { isMain, REPO_ROOT, runPool } from "./lib/cli.mjs";
import { gitExec } from "./lib/git.mjs";
import { answers, changed, HIGH, LEVELS, paired, verdicts, WIDE } from "./lib/look-pairs.mjs";
import { launch, played } from "./lib/play-runtime.mjs";
import { CORES, enterQueue } from "./lib/queue.mjs";
import { settleState } from "./lib/run-state.mjs";

const HOME = path.join(REPO_ROOT, "artifacts/local/batch-look");
const TOOL = "sketches/core-loop/tools/batch_look.gd";
const ROWS = 2;
const SESSIONS = [
  "stages=1,2",
  "stages=3,4",
  "stages=5,6",
  "stages=7,8",
  "bosses=brindle",
  "bosses=waking",
  "bosses=mind",
  "places=lap",
];

const HELP = `Film the same few moments of every park and arena in two versions of the game, and pair the pictures for a judge.

  node scripts/batch-look.mjs <old full SHA> <new full SHA>
  node scripts/batch-look.mjs --verdict <out folder> --answers <file>

The first call makes two checkouts in the out folder, films both without
window or sound, removes the checkouts and prints one line for each moment:
  same      nothing changed in the picture. Nobody has to look
  look      it changed: pairs/NNNa.jpg, b, c show both versions side by side, and nobody is told which one is new
  apart     the two versions do not show the same moment. The call fails
Then give a fresh agent, one that built nothing of this, the file pairs/ASK.md. It writes its answers down.
The second call says which side was which: one line for each moment, yes, no or ask, with the pair. It fails when
something got worse, when an answer is missing, and when a moment was apart.

  --only       sessions to film, e.g. --only stages=3,4 --only bosses=brindle (all: ${SESSIONS.join(" ")})
  --moments    only moments whose names start so, e.g. --moments ram,break,warden
  --fault      a patch to put on the new version first: does the judge find a fault that is known?
  --games      games at a time, old and new count apart (2)
  --out        folder for everything (artifacts/local/batch-look/<old>-<new>)
  --sparse     small, simple pictures, one game at a time, for a computer without a graphics card
  --all        pair every moment, the unchanged ones too`;

const ASK = `# Which side is worse?

Each picture in this folder shows the same moment of the same game twice: one version on the left, another on the right.
From top to bottom, and from NNNa.jpg on to NNNb.jpg and NNNc.jpg, time goes on. All files with one number are one pair. The ball with the animal in it is the player.

Open every picture. Judge what a player would see. Say which side is worse only where something is wrong with it:

- a colour or a material that does not fit: nearly black, washed out, the paint of something else, a hole that is none
- something that hides the ball, or a part of the picture that the player needs
- a camera that lost what it should show: the ball covers the thing it aims at, or it looks at a wall
- a broken part that flies with the ball, lands on it, floats or stays in the air
- something that is missing, cut off, doubled, or ends in a straight line

These differ in every film and are no fault: clouds, smoke, dust, sparks, the pose of a machine that moves, small
stones, the exact place where a broken part lies, the shadow of something that moves.

Do not read any other file, and no history of the project. Write answers.txt beside this folder with one line for each
number, and nothing else:

  NNN | same, left, right, both or differs | what you see, in one sentence

\`left\` means the left side is worse. \`both\` means the same fault on both sides. \`differs\` means that a colour, a shape or a
thing is clearly not the same on both sides and you cannot say which one is wrong: name what differs. When nothing but the
things above differs, write \`same\`.
`;

function run(command, args, options = {}) {
  const done = spawnSync(command, args, { encoding: "utf8", maxBuffer: 1 << 28, ...options });
  if (done.status !== 0)
    throw new Error(
      `${command} ${args.slice(0, 3).join(" ")} failed: ${done.stderr || done.stdout}`,
    );
  return done.stdout;
}

function clear(tree) {
  if (!existsSync(tree)) return;
  gitExec(["worktree", "remove", "--force", tree], { cwd: REPO_ROOT });
  rmSync(tree, { recursive: true, force: true });
}

function checkout(tree, sha, fault = "") {
  if (!/^[0-9a-f]{40}$/.test(sha)) throw new Error(`Expected a full SHA, not ${sha}`);
  clear(tree);
  gitExec(["worktree", "add", "--detach", tree, sha], { cwd: REPO_ROOT });
  if (fault) gitExec(["apply", path.resolve(fault)], { cwd: tree });
  const at = gitExec(["rev-parse", "HEAD"], { cwd: tree });
  if (at !== sha) throw new Error(`${tree} stands at ${at}`);
  copyFileSync(path.join(REPO_ROOT, TOOL), path.join(tree, TOOL));
  run(process.execPath, ["scripts/import-stamp.mjs", "import"], { cwd: tree });
}

export function nothingFilmed(moments, wanted = "") {
  if (moments.length === 0) return "no moment was filmed";
  const lost = wanted
    .split(",")
    .filter(
      (start) => start && !moments.some(({ name }) => name.split(" ").pop().startsWith(start)),
    );
  return lost.length ? `no moment starts with ${lost.join(", ")}` : "";
}

export function gamesAtATime(text) {
  const games = Number(text);
  if (!Number.isInteger(games) || games < 1) throw new Error(`--games ${text} is not 1 or more`);
  return games;
}

async function film(tree, session, { out, plan, lead, sparse, moments }) {
  const folder = path.join(out, session.replace(/\W+/g, "-"));
  const child = launch(folder, {
    checkout: tree,
    size: "1600x900",
    engine: ["--fixed-fps", "60", "--script", "res://tools/batch_look.gd"],
    game: [
      "--table=beyond",
      `--out=${folder}`,
      `--${session}`,
      `--plan=${plan}`,
      `--lead=${lead ? 1 : 0}`,
      ...(sparse ? ["--sparse"] : []),
      ...(moments ? [`--moments=${moments}`] : []),
    ],
  });
  const code = await played(child);
  const text = readFileSync(path.join(folder, "play.log"), "utf8");
  const ok = code === 0 && text.includes("batch_look: done") && !text.includes("SCRIPT ERROR");
  settleState(path.join(folder, "state"), { ok, text });
  if (!ok) throw new Error(`${session} was not filmed: ${path.join(folder, "play.log")}`);
  const [kind, ids] = session.split("=");
  const parts = ids.split(",").map((id) => (kind === "stages" ? `stage${id}` : id));
  return parts.map((id) => {
    const part = JSON.parse(readFileSync(path.join(folder, `${id}.json`), "utf8"));
    for (const moment of part.moments)
      for (const picture of moment.pictures) picture.file = path.join(folder, picture.file);
    return part;
  });
}

function grey(file) {
  const done = spawnSync(
    "ffmpeg",
    `-v error -i ${"FILE"} -vf scale=${WIDE}:${HIGH}:flags=area,format=gray -f rawvideo -`
      .split(" ")
      .map((word) => (word === "FILE" ? file : word)),
  );
  if (done.status !== 0) throw new Error(`cannot read ${file}: ${done.stderr}`);
  return done.stdout;
}

function sheet(left, right, file) {
  const files = left.flatMap((picture, i) => [picture.file, right[i].file]);
  const cells = files.map((_, i) => `[${i}:v]scale=960:540,pad=968:548:4:4:gray[c${i}]`);
  const rows = left.map((_, i) => `[c${2 * i}][c${2 * i + 1}]hstack[r${i}]`);
  const all = left.map((_, i) => `[r${i}]`).join("");
  const stack = left.length > 1 ? `${all}vstack=inputs=${left.length}` : "[r0]null";
  run("ffmpeg", [
    ...["-v", "error", "-y"],
    ...files.flatMap((name) => ["-i", name]),
    ...["-filter_complex", [...cells, ...rows, stack].join(";")],
    ...["-frames:v", "1", "-q:v", "3", file],
  ]);
}

const spots = (moment) =>
  moment ? moment.pictures.map((picture) => path.basename(picture.file)).join(" ") : "";

export function pack(moments, out, { all = false, flip = () => randomInt(2) === 0 } = {}) {
  const pairs = path.join(out, "pairs");
  mkdirSync(pairs, { recursive: true });
  writeFileSync(path.join(pairs, "ASK.md"), ASK);
  const key = [];
  const lines = [];
  for (const moment of moments) {
    const { name, old, now, apart } = moment;
    if (apart) {
      lines.push(`apart  ${name}: ${apart}  ${spots(old ?? now)}`);
      continue;
    }
    const by = changed(
      old.pictures.map((picture) => grey(picture.file)),
      now.pictures.map((picture) => grey(picture.file)),
    );
    if (by < LEVELS && !all) {
      lines.push(`same   ${name}  ${by.toFixed(1)}  ${spots(now)}`);
      continue;
    }
    const pair = String(key.length + 1).padStart(3, "0");
    const left = flip() ? "old" : "now";
    const sides = left === "old" ? [old, now] : [now, old];
    for (let from = 0; from < now.pictures.length; from += ROWS) {
      const [a, b] = sides.map((side) => side.pictures.slice(from, from + ROWS));
      sheet(a, b, path.join(pairs, `${pair}${String.fromCharCode(97 + from / ROWS)}.jpg`));
    }
    key.push({ pair, name, left, by });
    lines.push(`look   ${name}  ${by.toFixed(1)}  pairs/${pair}a.jpg  ${spots(now)}`);
  }
  const report = { key, apart: moments.filter((m) => m.apart).map((m) => `${m.name}: ${m.apart}`) };
  writeFileSync(path.join(out, "key.json"), `${JSON.stringify(report, null, 2)}\n`);
  writeFileSync(path.join(out, "moments.txt"), `${lines.join("\n")}\n`);
  return { lines, ...report };
}

function verdict(out, file) {
  const { key, apart } = JSON.parse(readFileSync(path.join(out, "key.json"), "utf8"));
  const rows = verdicts(key, answers(readFileSync(file, "utf8")));
  for (const row of rows) {
    const word = { worse: "NO ", missing: "NO ", differs: "ask" }[row.verdict] ?? "yes";
    console.log(`${word}  ${row.name}  ${row.verdict}  pairs/${row.pair}a.jpg  ${row.what}`);
  }
  for (const line of apart) console.log(`NO   ${line}`);
  const bad =
    rows.filter((row) => ["worse", "missing"].includes(row.verdict)).length + apart.length;
  console.log(
    `batch-look: ${bad === 0 ? "PASS" : "FAIL"}, ${bad} of ${rows.length + apart.length} moments`,
  );
  return bad === 0 ? 0 : 1;
}

async function main(argv) {
  const { values, positionals } = parseArgs({
    args: argv,
    allowPositionals: true,
    options: {
      ...{ only: { type: "string", multiple: true }, games: { type: "string", default: "2" } },
      ...{ out: { type: "string" }, sparse: { type: "boolean" }, all: { type: "boolean" } },
      ...{ moments: { type: "string" }, fault: { type: "string" } },
      ...{ verdict: { type: "string" }, answers: { type: "string" }, help: { type: "boolean" } },
    },
  });
  if (values.help) return void console.log(HELP);
  if (values.verdict) return void (process.exitCode = verdict(values.verdict, values.answers));
  const [oldSha, newSha] = positionals;
  if (!oldSha || !newSha) throw new Error(HELP);
  const games = values.sparse ? 1 : gamesAtATime(values.games);
  await enterQueue({ cores: CORES.drawn, gb: 20, kind: "drawn", label: "batch-look" });
  const name = [
    oldSha.slice(0, 10),
    newSha.slice(0, 10),
    values.fault && path.parse(values.fault).name,
  ]
    .filter(Boolean)
    .join("-");
  const out = path.resolve(values.out ?? path.join(HOME, name));
  if (existsSync(path.join(out, "key.json"))) throw new Error(`${out} is filled already`);
  const plan = path.join(out, "plan");
  mkdirSync(plan, { recursive: true });
  const films = [[], []];
  let failed;
  const trees = ["old", "new"].map((side) => path.join(out, "trees", side));
  const jobs = (values.only ?? SESSIONS).flatMap((session) =>
    trees.map((tree, side) => async () => {
      const folder = path.join(out, side === 0 ? "old" : "new");
      const how = {
        out: folder,
        plan,
        lead: side === 0,
        sparse: values.sparse,
        moments: values.moments,
      };
      if (failed) return;
      try {
        films[side].push(...(await film(tree, session, how)));
      } catch (error) {
        failed ??= error;
      }
    }),
  );
  try {
    checkout(trees[0], oldSha);
    checkout(trees[1], newSha, values.fault);
    await runPool(jobs, games);
    if (failed) throw failed;
  } finally {
    trees.forEach(clear);
  }
  const moments = paired(films[0], films[1]);
  const none = nothingFilmed(moments, values.moments);
  if (none) throw new Error(none);
  const report = pack(moments, out, { all: values.all });
  console.log(report.lines.join("\n"));
  const { key, apart } = report;
  console.log(
    `batch-look: ${key.length} to look at, ${apart.length} apart. Next: a fresh agent, ${out}/pairs/ASK.md`,
  );
  if (apart.length > 0) process.exitCode = 1;
}

if (isMain(import.meta.url))
  main(process.argv.slice(2)).catch((error) => {
    console.error(`batch-look: ${error.message}`);
    process.exitCode = 3;
  });
