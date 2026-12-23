import assert from "node:assert/strict";
import { spawn, spawnSync } from "node:child_process";
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  rmSync,
  statSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import {
  appendEvent,
  encodePreview,
  laneSummary,
  pageStamp,
  PREVIEWS,
  previewOf,
  prunePreviews,
  readLedger,
  renderPage,
  writeBoard,
} from "./page.mjs";

test("events append in order and an event without lane or kind is refused", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "gauntlet-page-"));
  try {
    const file = path.join(dir, "ledger.json");
    appendEvent(
      file,
      { lane: "roll", kind: "round", delta_pick: "new", bar_pick: "bar" },
      new Date("2026-12-13T10:00:00Z"),
    );
    appendEvent(
      file,
      { lane: "roll", kind: "ship", summary: "dust", sha_main: "abc" },
      new Date("2026-12-13T10:05:00Z"),
    );
    assert.throws(() => appendEvent(file, { kind: "round" }), /lane and kind/);
    assert.throws(
      () => appendEvent(file, { lane: "roll", kind: "bar-check", round: "2", held: "false" }),
      /held: true or false/,
    );
    const ledger = readLedger(file);
    assert.deepEqual(
      ledger.events.map((e) => e.kind),
      ["round", "ship"],
    );
    assert.equal(ledger.events[0].t, "2026-12-13T10:00:00.000Z");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a lane summary counts rounds, ships and bar wins, and its status is the newest event", () => {
  const events = [
    { lane: "roll", kind: "status", text: "builder working on round 1" },
    { lane: "roll", kind: "round", round: 1, bar_pick: "bar" },
    { lane: "roll", kind: "round", round: 2, bar_pick: "ours" },
    { lane: "roll", kind: "ship", round: 2 },
    { lane: "ui", kind: "round", bar_pick: "ours" },
  ];
  const s = laneSummary(events, "roll");
  assert.deepEqual([s.rounds, s.ships, s.barWins, s.status], [2, 1, 1, "round 2 shipped"]);
  const judged = [
    ...events.slice(0, 1),
    {
      lane: "roll",
      kind: "round",
      round: "3",
      delta_pick: "new",
      delta_conf: 0.96,
      bar_pick: "bar",
      bar_conf: 0.97,
    },
  ];
  assert.equal(
    laneSummary(judged, "roll").status,
    "round 3: beat main (0.96) · bar still ahead (0.97)",
  );
  assert.equal(
    laneSummary([...judged, { lane: "roll", kind: "status", text: "on hold" }], "roll").status,
    "on hold",
  );
  assert.equal(laneSummary([], "roll").status, "starting");
  const unconfirmed = laneSummary(
    [
      ...events,
      { lane: "roll", kind: "bar-check", round: "2", held: false, votes: "1 of 3 judges" },
    ],
    "roll",
  );
  assert.deepEqual(
    [unconfirmed.barWins, unconfirmed.lastBar, unconfirmed.status],
    [0, "unconfirmed", "round 2: bar win not confirmed (1 of 3 judges)"],
  );
  const confirmed = laneSummary(
    [...events, { lane: "roll", kind: "bar-check", round: "2", held: true }],
    "roll",
  );
  assert.deepEqual([confirmed.barWins, confirmed.lastBar], [1, "won"]);
  const check = (held) => ({ lane: "roll", kind: "bar-check", round: "2", held });
  const rechecked = laneSummary([...events, check(false), check(true)], "roll");
  assert.deepEqual(
    [rechecked.barWins, rechecked.lastBar],
    [1, "won"],
    "a later panel that confirms the win must override an earlier refutation",
  );
  const overturned = laneSummary([...events, check(true), check(false)], "roll");
  assert.deepEqual([overturned.barWins, overturned.lastBar], [0, "unconfirmed"]);
});

test("the page escapes text the agents wrote", () => {
  const html = renderPage({
    lanes: [{ key: "roll", name: "Roll <b>", bar: "Bar & co" }],
    ledger: {
      events: [
        {
          t: "2026-12-13T10:00:00Z",
          lane: "roll",
          kind: "ship",
          summary: "<script>x</script>",
          sha_main: "abc",
        },
      ],
    },
    refsRoot: "/nope",
    baseRoot: "/nope",
    now: new Date("2026-12-13T10:00:00Z"),
  });
  assert.ok(html.includes("Roll &lt;b&gt;"));
  assert.ok(html.includes("Bar &amp; co"));
  assert.ok(!html.includes("<script>x</script>"));
});

test("a lane without a film still gets a card with its newest status", () => {
  const html = renderPage({
    lanes: [{ key: "roll", name: "Roll", bar: "Bars" }],
    ledger: {
      events: [
        { t: "2026-12-14T06:59:00Z", lane: "all", kind: "note", text: "gauntlet started" },
        { t: "2026-12-14T07:00:00Z", lane: "roll", kind: "status", text: "rolling" },
        { t: "2026-12-14T07:01:00Z", lane: "health", kind: "status", text: "fixing red tests" },
        { t: "2026-12-14T07:02:00Z", lane: "health", kind: "status", text: "rerunning <solo>" },
      ],
    },
    refsRoot: "/nope",
    baseRoot: "/nope",
  });
  assert.ok(html.includes('<h2>health</h2><span class="pill">rerunning &lt;solo&gt;</span>'));
  assert.equal(
    html.split('<section class="lane">').length - 1,
    2,
    "a filmed lane got a second card",
  );
});

function boardFixture(dir) {
  const film = (name) => {
    const d = path.join(dir, name);
    mkdirSync(d, { recursive: true });
    writeFileSync(path.join(d, "clip.mp4"), `clip of ${name}`);
    return d;
  };
  const refs = path.join(dir, "refs");
  for (const r of ["r1", "r2"]) film(path.join("refs", "roll", r));
  writeFileSync(
    path.join(refs, "roll", "bar.json"),
    JSON.stringify({
      clips: [
        { pack_dir: "r2", game: "Game B" },
        { pack_dir: "r1", game: "Game A" },
      ],
    }),
  );
  const rounds = path.join(dir, "rounds");
  mkdirSync(path.join(rounds, "roll", "2"), { recursive: true });
  writeFileSync(
    path.join(rounds, "roll", "2", "round.json"),
    JSON.stringify({ bar: path.join(refs, "roll", "r2") }),
  );
  const oldDir = film("films/old");
  const newDir = film("films/new");
  const ledger = {
    events: [
      {
        t: "2026-12-13T09:00:00Z",
        lane: "roll",
        kind: "ship",
        round: "1",
        before_dir: film("films/first"),
        after_dir: oldDir,
      },
      {
        t: "2026-12-13T10:00:00Z",
        lane: "roll",
        kind: "round",
        round: "2",
        delta_pick: "new",
        bar_pick: "bar",
        old_dir: oldDir,
        new_dir: newDir,
      },
    ],
  };
  const page = (preview, now = new Date("2026-12-13T10:00:00Z")) =>
    renderPage({
      lanes: [{ key: "roll", name: "Roll", bar: "Bars" }],
      ledger,
      refsRoot: refs,
      baseRoot: path.join(dir, "base"),
      roundsRoot: rounds,
      preview,
      now,
    });
  return { refs, oldDir, newDir, page };
}

test("the board shows the bar, main and build the judge saw, carried inside the page", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "gauntlet-board-"));
  try {
    const { refs, oldDir, newDir, page } = boardFixture(dir);
    const previews =
      (asked = []) =>
      (d) => {
        asked.push(d);
        return { key: `k${asked.length}`, mime: "video/mp4", file: path.join(d, "clip.mp4") };
      };
    const asked = [];
    const html = page(previews(asked));
    assert.deepEqual(asked, [path.join(refs, "roll", "r2"), oldDir, newDir]);
    for (const label of ["bar · Game B", "main before round 2", "round 2 build"]) {
      assert.ok(html.includes(`<figcaption>${label}</figcaption>`), label);
    }
    const media = JSON.parse(
      /<script type="application\/json" id="media">(.*?)<\/script>/s.exec(html)[1],
    );
    assert.equal(
      media.k3,
      `data:video/mp4;base64,${Buffer.from("clip of films/new").toString("base64")}`,
    );
    assert.ok(html.includes('<video data-media="k3" muted loop playsinline></video>'));
    assert.ok(!html.includes("file://"), "a page served alone cannot load file links");
    const stamp = pageStamp(html);
    assert.match(stamp, /^[0-9a-f]{12}$/);
    const later = page(previews(), new Date("2026-12-13T11:00:00Z"));
    assert.equal(pageStamp(later), stamp, "a render with nothing new would reload every open view");
    writeFileSync(path.join(newDir, "clip.mp4"), "the same clip, encoded again");
    assert.notEqual(
      pageStamp(page(previews())),
      stamp,
      "new preview bytes under the same key must reach open views",
    );
    assert.ok(html.includes(`<i id="end" data-stamp="${stamp}" hidden></i>`));
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a board rewrite keeps the file's inode, and an unchanged board is left alone", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "gauntlet-board-write-"));
  try {
    const { page } = boardFixture(dir);
    const out = path.join(dir, "index.html");
    const first = page(() => null);
    assert.equal(writeBoard(out, first), true);
    const { ino, mtimeMs } = statSync(out);
    assert.equal(writeBoard(out, first.replace("10:00 UTC", "11:00 UTC")), false);
    assert.equal(statSync(out).mtimeMs, mtimeMs, "an unchanged board was rewritten");
    const next = page((d) => ({ key: "k", mime: "video/mp4", file: path.join(d, "clip.mp4") }));
    assert.notEqual(pageStamp(next), pageStamp(first));
    assert.equal(writeBoard(out, next), true);
    assert.equal(statSync(out).ino, ino, "the rewrite gave the board a new inode");
    assert.equal(readFileSync(out, "utf8"), next);
    writeFileSync(out, next.slice(0, 2000));
    assert.equal(writeBoard(out, next), true, "a torn board was left torn");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a clip is encoded once, and previews no board uses are pruned", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "gauntlet-previews-"));
  try {
    const film = path.join(dir, "film");
    mkdirSync(film);
    writeFileSync(path.join(film, "clip.mp4"), "clip");
    const cache = path.join(dir, "cache");
    mkdirSync(cache);
    let encodes = 0;
    const encode = (src, out) => {
      encodes += 1;
      writeFileSync(out, `preview of ${src}`);
      return true;
    };
    const p = previewOf(film, cache, encode);
    assert.equal(p.mime, "video/mp4");
    assert.deepEqual(previewOf(film, cache, encode), p);
    assert.equal(encodes, 1);
    const tuned = [{ ...PREVIEWS[0], args: ["-vf", "scale=640:-2"] }];
    assert.notEqual(previewOf(film, cache, encode, tuned).key, p.key);
    assert.equal(encodes, 2, "changed encode settings must re-encode the clip");
    assert.equal(previewOf(path.join(dir, "empty"), cache, encode), null);
    assert.deepEqual(
      previewOf(film, cache, () => false),
      p,
      "a cached preview was encoded again",
    );
    writeFileSync(path.join(film, "clip.mp4"), "a new take of the clip");
    assert.equal(
      previewOf(film, cache, () => false),
      null,
    );
    writeFileSync(path.join(cache, "stale.mp4"), "old");
    prunePreviews(cache, new Set([path.basename(p.file)]));
    assert.deepEqual(readdirSync(cache), [path.basename(p.file)]);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

const hasFfmpeg = spawnSync("ffmpeg", ["-version"]).status === 0;

test("a preview is a small 480-wide H.264 clip", { skip: !hasFfmpeg && "no ffmpeg" }, () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "gauntlet-encode-"));
  try {
    const clip = path.join(dir, "clip.mp4");
    const made = spawnSync("ffmpeg", [
      "-v",
      "error",
      "-f",
      "lavfi",
      "-i",
      "testsrc=duration=1:size=1280x720:rate=30",
      "-pix_fmt",
      "yuv420p",
      clip,
    ]);
    assert.equal(made.status, 0);
    const out = path.join(dir, "preview.mp4");
    assert.equal(encodePreview(clip, out, PREVIEWS[0].args), true);
    const probe = spawnSync(
      "ffprobe",
      [
        "-v",
        "error",
        "-select_streams",
        "v:0",
        "-show_entries",
        "stream=codec_name,width,height",
        "-of",
        "csv=p=0",
        out,
      ],
      { encoding: "utf8" },
    );
    assert.equal(probe.stdout.trim(), "h264,480,270");
    assert.ok(!existsSync(`${out}.part.mp4`));
    assert.equal(
      encodePreview(path.join(dir, "missing.mp4"), path.join(dir, "x.mp4"), PREVIEWS[0].args),
      false,
    );
    assert.deepEqual(readdirSync(dir).sort(), ["clip.mp4", "preview.mp4"]);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

const PAGE = fileURLToPath(new URL("./page.mjs", import.meta.url));
const renderBoard = (root) =>
  spawnSync(process.execPath, [PAGE, "render", "--root", root], { encoding: "utf8" });

test(
  "a board run waits while another run holds the board",
  { skip: process.platform !== "linux" && "flock is Linux-only" },
  async () => {
    const root = mkdtempSync(path.join(os.tmpdir(), "gauntlet-board-lock-"));
    const lock = path.join(root, "live", ".lock");
    mkdirSync(path.dirname(lock), { recursive: true });
    const released = path.join(root, "released");
    const holder = spawn("flock", [lock, "sh", "-c", `echo held; sleep 1.5; touch ${released}`], {
      stdio: ["ignore", "pipe", "inherit"],
    });
    try {
      await new Promise((resolve) => holder.stdout.once("data", resolve));
      const res = renderBoard(root);
      assert.equal(res.status, 0, res.stderr);
      assert.ok(existsSync(released), "a render ran while another run held the board");
    } finally {
      holder.kill();
      rmSync(root, { recursive: true, force: true });
    }
  },
);

test(
  "a second render keeps the cached previews and leaves the board alone",
  { skip: !hasFfmpeg && "no ffmpeg" },
  () => {
    const root = mkdtempSync(path.join(os.tmpdir(), "gauntlet-board-render-"));
    try {
      const bar = path.join(root, "refs", "roll", "r1");
      mkdirSync(bar, { recursive: true });
      const made = spawnSync("ffmpeg", [
        "-v",
        "error",
        "-f",
        "lavfi",
        "-i",
        "testsrc=duration=1:size=320x180:rate=30",
        "-pix_fmt",
        "yuv420p",
        path.join(bar, "clip.mp4"),
      ]);
      assert.equal(made.status, 0);
      const out = path.join(root, "live", "index.html");
      const cache = path.join(root, "live", "previews");
      const first = renderBoard(root);
      assert.equal(first.status, 0, first.stderr);
      assert.equal(first.stdout.trim(), out);
      const cached = readdirSync(cache);
      assert.equal(cached.length, 1, "the render pruned the preview it just embedded");
      const second = renderBoard(root);
      assert.equal(second.stdout.trim(), `${out} (unchanged)`);
      assert.deepEqual(readdirSync(cache), cached);
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  },
);
