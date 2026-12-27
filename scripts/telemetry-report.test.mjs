import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";
import { REPO_ROOT } from "./lib/cli.mjs";
import { buildReport, parseArgs, parseRun, quantile, renderMarkdown } from "./telemetry-report.mjs";

const SCRIPT = path.join(REPO_ROOT, "scripts", "telemetry-report.mjs");
const w1 = { stage: 1, world: 1 };
const run = (extra = {}) => ({
  k: "run",
  v: 1,
  run_id: "a",
  build: "abc1234",
  pilot: "roller",
  table: "park",
  seed: 7,
  mode: "play",
  dev: false,
  sandbox: false,
  ...extra,
});
const enter = (extra = {}) => ({ k: "enter", ...w1, map: "first_map", attempt: 1, ...extra });
const hit = (extra = {}) => ({
  k: "hit",
  ...w1,
  src: "ram",
  atk: "bump",
  by: "chaser",
  lost: 10,
  ...extra,
});
const stage = (extra = {}) => ({ k: "stage", ...w1, outcome: "cleared", s: 120, ...extra });
const end = (extra = {}) => ({ k: "end", outcome: "won", ...w1, s: 300, ...extra });
const fileName = (n) => `run-20260101T0000${String(n).padStart(2, "0")}-r${n}.jsonl`;
const log = (n, rows) =>
  parseRun(
    fileName(n),
    rows.map((row) => (typeof row === "string" ? row : JSON.stringify(row))).join("\n"),
  );
const many = (n, rowsOf) => Array.from({ length: n }, (_, i) => log(i + 1, rowsOf(i)));
const only = (logs, options) => buildReport(logs, options).groups[0];
const both = (report) => [renderMarkdown(report), JSON.stringify(report)];

function inFolder(files, use) {
  const folder = mkdtempSync(path.join(tmpdir(), "telemetry-report-"));
  try {
    for (const [name, rows] of files)
      writeFileSync(path.join(folder, name), rows.map((row) => JSON.stringify(row)).join("\n"));
    return use(folder);
  } finally {
    rmSync(folder, { recursive: true, force: true });
  }
}
const cli = (...args) => spawnSync(process.execPath, [SCRIPT, ...args], { encoding: "utf8" });

const late = { stage: 9, world: 3 };
const LATE_ROWS = [
  enter({ ...late, map: "zz_map" }),
  hit({ ...late, src: "zz_src", atk: "zz_atk", by: "zz_by" }),
  {
    k: "death",
    ...late,
    s: 5,
    src: "zz_dsrc",
    atk: "zz_datk",
    by: "zz_dby",
    last: [{ src: "zz_last" }],
  },
  { k: "offer", ...late, ids: ["zz_offer", "cog"] },
  { k: "pick", ...late, id: "zz_pick", over: ["zz_over"] },
  { k: "skip", ...late, ids: ["zz_skip"] },
  { k: "item", ...late, id: "zz_item", source: "zz_route" },
  { k: "zz_kind", ...late },
  stage({
    ...late,
    outcome: "zz_outcome",
    uses: { zz_ability: 3 },
    slid: { zz_slid: 4 },
    dealt: { zz_dealt: 9 },
    frames: { fight: { n: 500, low1_fps: 20, p50_ms: 9, zz_frame: 1 } },
    spikes: [{ s: 1, ms: 40, alive: 12, zz_spike: 1 }],
  }),
  end({ ...late, outcome: "zz_end" }),
];

test("late names appear nowhere by default, in Markdown or JSON", () => {
  const logs = many(6, () => [
    run(),
    enter(),
    hit(),
    { k: "offer", ...w1, ids: ["cog"] },
    ...LATE_ROWS,
  ]);
  logs.push(log(7, [run(), enter(), ...LATE_ROWS, '{"k":"hit","src":"zz_broken']));
  const report = buildReport(logs);
  for (const body of both(report)) {
    assert.doesNotMatch(body, /zz_/);
    assert.match(body, /hidden 1/);
    assert.match(body, /first_map/);
    assert.match(body, /cog/);
    assert.match(body, /chaser/);
  }
  assert.match(renderMarkdown(report), /--through-world N/);
  assert.match(renderMarkdown(buildReport(logs, { throughWorld: 3 })), /zz_map/);
  assert.match(renderMarkdown(buildReport(logs, { throughWorld: 2 })), /hidden 1/);
});

test("odd run fields and file names never carry text through", () => {
  const odd = parseRun(
    "run-zz_name.jsonl",
    JSON.stringify(
      run({
        build: "zz_build",
        seed: "zz_seed",
        mode: "zz_mode",
        pilot: "zz_pilot",
        table: "zz_table",
      }),
    ),
  );
  for (const body of both(buildReport([odd]))) assert.doesNotMatch(body, /zz_/);
});

test("only a clean run on the shipped stages makes a name safe", () => {
  const rows = [enter(), hit({ by: "zz_late" }), end()];
  const fake = [
    [run({ sandbox: true }), ...rows],
    [run(), ...rows, { k: "sandbox", what: "spawn", args: "zz_late" }],
    [run(), ...rows, end({ sandbox: true })],
    [run(), ...rows, '{"k":"sandbox","what":"spa'],
    [run({ mode: "test" }), ...rows],
    [run({ mode: "bot", table: "slice" }), ...rows],
    [run({ mode: "bot", table: "" }), ...rows],
    [run(), enter({ map: "yard" }), ...rows],
    rows,
    [run(), hit({ by: "zz_late", world: undefined })],
    [run(), hit({ by: "zz_late", world: "1" })],
  ];
  for (const planted of fake)
    for (const body of both(buildReport([log(1, planted)], { includeSandbox: true })))
      assert.doesNotMatch(body, /zz_/, JSON.stringify(planted));
  assert.match(renderMarkdown(buildReport([log(1, [run(), ...rows])])), /zz_late/);
});

const marked = (extra = {}) => [
  run({ pilot: "zz_pilot", ...extra }),
  enter({ map: "seen_map" }),
  hit({ by: "seen_kind", src: "zz_src", atk: "zz_atk" }),
  { k: "offer", ...w1, ids: ["zz_card", "zz_other"] },
  { k: "pick", ...w1, id: "zz_card", over: ["zz_other"] },
  stage({ uses: { zz_move: 3 } }),
  end(),
];

test("a bot vouches for the places and machines of its world, not for pilots, cards or moves", () => {
  for (const out of both(buildReport([log(1, marked({ mode: "bot" }))]))) {
    assert.doesNotMatch(out, /zz_/);
    assert.match(out, /seen_map/);
    assert.match(out, /seen_kind/);
  }
  for (const out of both(buildReport([log(1, marked())]))) assert.match(out, /zz_pilot/);
});

test("a dev run vouches for nothing, and neither does one that does not say", () => {
  for (const dev of [true, undefined])
    for (const mode of ["play", "bot"])
      for (const out of both(buildReport([log(1, marked({ dev, mode }))])))
        assert.doesNotMatch(out, /zz_|seen_/);
});

test("only whole worlds from 1 up are early", () => {
  for (const world of [0, -1, 0.5])
    for (const out of both(
      buildReport([log(1, [run(), enter({ world, map: "zz_map" }), stage({ world }), end()])]),
    ))
      assert.doesNotMatch(out, /zz_/);
});

test("a log with a cut line vouches for nothing", () => {
  const cut = [...marked().slice(0, -1), '{"k":"sand'];
  for (const out of both(buildReport([log(1, cut)]))) assert.doesNotMatch(out, /zz_|seen_/);
});

test("the page shows the time stamp of a file, never its run id", () => {
  const odd = parseRun(
    "run-20260101T000001-zz_name.jsonl",
    [run(), enter(), stage(), end()].map((row) => JSON.stringify(row)).join("\n"),
  );
  for (const out of both(buildReport([odd]))) {
    assert.doesNotMatch(out, /zz_/);
    assert.match(out, /20260101T000001/);
  }
});

test("--show-everything warns at the top and shows names", () => {
  const body = renderMarkdown(
    buildReport([log(1, [run(), ...LATE_ROWS])], { showEverything: true }),
  );
  assert.match(body.split("\n").slice(0, 3).join("\n"), /WARNING, SPOILERS/);
  assert.match(body, /zz_by/);
});

test("sandbox runs are counted and left out unless asked for", () => {
  const logs = [log(1, [run(), end()]), log(2, [run(), { k: "sandbox", what: "tune" }, end()])];
  const report = buildReport(logs);
  assert.equal(report.log.used, 1);
  assert.equal(report.log.sandbox_left_out, 1);
  assert.match(renderMarkdown(report), /1 sandbox run,/);
  assert.equal(buildReport(logs, { includeSandbox: true }).log.used, 2);
});

test("bots and hand play stay apart, and --mode picks one", () => {
  const logs = [log(1, [run(), hit(), end()]), log(2, [run({ mode: "bot" }), hit(), hit(), end()])];
  const groups = buildReport(logs).groups;
  assert.deepEqual(
    groups.map((group) => [group.mode, group.damage[0].hits]),
    [
      ["play", 1],
      ["bot", 2],
    ],
  );
  const report = buildReport(logs, { mode: "bot" });
  assert.deepEqual(
    report.groups.map((group) => group.mode),
    ["bot"],
  );
  assert.equal(report.log.other_mode, 1);
});

test("the newest runs are taken after the filters", () => {
  const logs = many(5, (i) => [run({ mode: i === 4 ? "bot" : "play" }), end()]);
  const report = buildReport(logs, { runs: 2, mode: "play" });
  assert.deepEqual(
    report.groups[0].runs.map((each) => each.file),
    ["20260101T000004", "20260101T000003"],
  );
  assert.equal(report.log.older, 2);
});

test("damaged logs are tolerated and counted", () => {
  const report = buildReport([
    log(1, [
      run({ v: 9 }),
      "{broken",
      "5",
      "null",
      { k: "new_kind" },
      { k: "stage", uses: 4, spikes: [null] },
    ]),
    log(2, [{ k: "offer", ids: "x" }, end({ dropped: 3 })]),
    log(3, []),
  ]);
  const { broken_lines, unknown_rows, unknown_schema, cut_off, no_run_row, dropped_rows } =
    report.log;
  assert.deepEqual(
    [broken_lines, unknown_rows, unknown_schema, cut_off, no_run_row, dropped_rows],
    [3, 1, 1, 2, 2, 3],
  );
  assert.match(renderMarkdown(report), /cut off/);
});

test("stage times, deaths and attempts, whichever row comes first", () => {
  const group = only([
    log(1, [
      run(),
      enter(),
      { k: "death", ...w1, s: 30, src: "ram", atk: "bump", by: "chaser" },
      stage({ outcome: "died", s: 30 }),
      enter({ attempt: 2 }),
      stage({ s: 100 }),
      { k: "clear", ...w1, s: 100, engage_s: 40 },
      end(),
    ]),
    log(2, [run(), enter(), { k: "clear", ...w1, s: 200, engage_s: null }, stage({ s: 210 })]),
    log(3, [run(), enter()]),
  ]);
  const [row] = group.stages;
  assert.deepEqual(
    [row.attempts, row.clears, row.deaths, row.median_s, row.p25_s, row.p75_s, row.warden_s],
    [4, 2, 1, 150, 125, 175, 40],
  );
  assert.equal(group.deaths[0].median_s, 30);
  assert.equal(group.damage[0].deaths, 1);
});

test("take rates count each offer once and compare with chance", () => {
  const offer = { k: "offer", ...w1, ids: ["a", "b", "c", "d"] };
  const group = only([
    log(1, [
      run(),
      offer,
      offer,
      { k: "pick", ...w1, id: "a", over: ["d", "c", "b"] },
      { k: "offer", ...w1, ids: ["a", "b"] },
      { k: "skip", ...w1, ids: ["b", "a"] },
      { k: "offer", ...w1, ids: ["a"] },
      { k: "item", ...w1, id: "a", source: "gate" },
    ]),
  ]);
  const a = group.items.find((row) => row.id === "a");
  assert.deepEqual(
    [a.offered, a.taken, a.skipped, a.unanswered, a.take_rate, a.chance_rate, a.gained],
    [3, 1, 1, 1, 0.5, 0.375, 1],
  );
});

test("a card offered alone is never called nearly always taken", () => {
  const alone = () => [
    run(),
    { k: "offer", ...w1, ids: ["lonely"] },
    { k: "pick", ...w1, id: "lonely", over: [] },
  ];
  assert.deepEqual(only(many(6, alone)).findings, []);
});

test("blows that slid off are summed by source", () => {
  const slid = () => [run(), enter(), stage({ slid: { ram: 2, spark: 1 } })];
  assert.deepEqual(only(many(2, slid)).slid, [
    { id: "ram", count: 4 },
    { id: "spark", count: 2 },
  ]);
});

test("abilities count minutes by pilot from first use, built-in moves from the start", () => {
  const group = only([
    log(1, [
      run(),
      stage({ s: 60, uses: { jump: 0 } }),
      stage({ stage: 2, s: 60, uses: { jump: 4, zap: 3 } }),
    ]),
    log(2, [run({ pilot: "other" }), enter(), stage({ s: 60, uses: { jump: 9 } })]),
  ]);
  const at = (pilot, id) => group.abilities.find((row) => row.pilot === pilot && row.id === id);
  assert.equal(at("roller", "jump").per_minute, 2);
  assert.equal(at("roller", "zap").per_minute, 3);
  assert.equal(at("other", "jump").per_minute, 9);
});

test("frame figures are a median of attempts with the worst run beside it", () => {
  const lows = [90, 30, 50];
  const group = only(
    many(3, (i) => [
      run(),
      enter(),
      stage({
        frames: {
          all: null,
          fight: { n: 300, p50_ms: 8, p99_ms: 20, low1_fps: lows[i], worst_ms: 40 },
        },
        spikes: [{ s: 3, ms: 20 + i, alive: 9 + i }],
      }),
    ]),
  );
  assert.equal(group.frames.length, 1);
  assert.equal(group.frames[0].low1_fps, 50);
  assert.equal(group.frames[0].worst.low1_fps, 30);
  assert.equal(group.frames[0].worst.run, 2);
  assert.deepEqual([group.spikes[0].ms, group.spikes[0].alive], [22, 11]);
  assert.match(
    group.findings.join("\n"),
    /Slow fights: .* 50 fps .*3 attempts; worst 30 fps in run 2/,
  );
});

const busy = (i) => [
  run(),
  enter(),
  ...Array.from({ length: 5 }, () => hit()),
  { k: "offer", ...w1, ids: ["never", "always", "x1", "x2"] },
  { k: "pick", ...w1, id: "always", over: ["never", "x1", "x2"] },
  { k: "offer", ...w1, ids: ["lonely"] },
  { k: "pick", ...w1, id: "lonely", over: [] },
  { k: "clear", ...w1, s: 60 + i * 60, engage_s: 20 },
  stage({ s: 200, uses: { zap: i === 0 ? 1 : 0, jump: 50 } }),
  enter({ stage: 2 }),
  { k: "death", ...w1, stage: 2, s: 9, src: "ram", atk: "bump", by: "chaser" },
  stage({ stage: 2, s: 9, outcome: "died" }),
  end({ outcome: "lost" }),
];

test("the first lines are ranked claims with numbers and sample sizes", () => {
  const { findings } = only(many(6, busy));
  const all = findings.join("\n");
  assert.equal(findings.length, 6);
  assert.match(findings[0], /stage 2 .*6 of 6 attempts \(100 %; 6 runs\)/);
  assert.match(findings[1], /chaser \/ bump \/ ram dealt 100 % .*30 hits/);
  assert.match(all, /Nearly always taken: always was taken 6 of 6 .*25 % expected by chance/);
  assert.match(all, /Hardly used: roller used zap 1 time in 21 minutes \(6 runs\)/);
  assert.match(all, /Uneven clear times: .*6 clears/);
  assert.doesNotMatch(all, /lonely|Too few/);
});

test("small samples say too few runs instead of a claim", () => {
  const { findings } = only(many(2, busy));
  assert.equal(findings.length, 5);
  for (const line of findings) assert.match(line, /^Too few runs/);
});

test("mixed builds raise a warning, one build does not", () => {
  const mixed = many(2, (i) => [run({ build: i ? "abc1234" : "def5678" }), end()]);
  assert.match(renderMarkdown(buildReport(mixed)), /2 different builds/);
  assert.doesNotMatch(
    renderMarkdown(buildReport(many(2, () => [run(), end()]))),
    /different builds/,
  );
});

test("the same logs give the same report in any order", () => {
  const logs = many(6, busy);
  assert.deepEqual(both(buildReport(logs)), both(buildReport(logs.toReversed())));
  assert.equal(quantile([], 0.5), null);
});

test("arguments: the folder is required and values are checked", () => {
  for (const bad of [
    [],
    ["a", "b"],
    ["a", "--mode", "x"],
    ["a", "--runs", "0"],
    ["a", "--through-world", "one"],
    ["a", "--out", "run.jsonl"],
  ])
    assert.throws(() => parseArgs(bad), Error, bad.join(" "));
  const none = cli();
  assert.equal(none.status, 2);
  assert.match(none.stderr, /usage: .*<folder>/);
  assert.equal(none.stdout, "");
  assert.equal(cli(path.join(tmpdir(), "no-such-telemetry-folder")).status, 2);
});

test("the command writes Markdown to a file and JSON to the screen", () => {
  inFolder([[fileName(1), [run(), enter(), hit(), end()]]], (folder) => {
    const out = path.join(folder, "report.md");
    assert.equal(cli(folder, "--out", out).status, 0);
    assert.match(
      readFileSync(out, "utf8"),
      /^# Playtest telemetry report\n\n## What to look at first/,
    );
    assert.equal(JSON.parse(cli(folder, "--json").stdout).groups[0].mode, "play");
  });
  inFolder([], (folder) => assert.match(cli(folder).stdout, /No runs to report on/));
});
