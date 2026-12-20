#!/usr/bin/env node

import { spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import {
  existsSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  renameSync,
  rmSync,
  statSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { loadLanes } from "./eyes.mjs";

const esc = (v) =>
  String(v ?? "").replace(
    /[&<>"']/g,
    (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c],
  );

export function readLedger(file) {
  if (!existsSync(file)) return { events: [] };
  return JSON.parse(readFileSync(file, "utf8"));
}

function readJson(file) {
  try {
    return JSON.parse(readFileSync(file, "utf8"));
  } catch {
    return null;
  }
}

export function appendEvent(file, event, now = new Date()) {
  const ledger = readLedger(file);
  const row = { t: now.toISOString(), ...event };
  if (!row.lane || !row.kind) throw new Error("an event needs lane and kind");
  if (row.kind === "bar-check" && typeof row.held !== "boolean") {
    throw new Error("a bar-check needs held: true or false");
  }
  ledger.events.push(row);
  mkdirSync(path.dirname(file), { recursive: true });
  const tmp = `${file}.tmp`;
  writeFileSync(tmp, JSON.stringify(ledger, null, 2) + "\n");
  renameSync(tmp, file);
  return row;
}

const conf = (v) => (v === undefined || v === null || v === "" ? "" : ` (${v})`);

function statusText(event) {
  if (!event) return "starting";
  if (event.kind === "status") return event.text;
  if (event.kind === "ship") return event.round ? `round ${event.round} shipped` : "shipped";
  if (event.kind === "bar-check") {
    const votes = event.votes ? ` (${event.votes})` : "";
    return `round ${event.round}: bar win ${event.held ? "confirmed" : "not confirmed"}${votes}`;
  }
  const mainDelta =
    event.delta_pick === "new"
      ? `beat main${conf(event.delta_conf)}`
      : `lost to main${conf(event.delta_conf)}`;
  const bar =
    event.bar_pick === "ours"
      ? `beat the bar${conf(event.bar_conf)}`
      : `bar still ahead${conf(event.bar_conf)}`;
  return `round ${event.round}: ${mainDelta} · ${bar}`;
}

const STATUS_KINDS = ["status", "round", "ship", "bar-check"];

export function laneSummary(events, key) {
  const mine = events.filter((e) => e.lane === key);
  const rounds = mine.filter((e) => e.kind === "round");
  const ships = mine.filter((e) => e.kind === "ship");
  const held = new Map(
    mine.filter((e) => e.kind === "bar-check").map((e) => [String(e.round), e.held]),
  );
  const barWon = (r) => r.bar_pick === "ours" && held.get(String(r.round)) !== false;
  const last = rounds.at(-1) ?? null;
  const newest = mine.filter((e) => STATUS_KINDS.includes(e.kind)).at(-1);
  return {
    rounds: rounds.length,
    ships: ships.length,
    barWins: rounds.filter(barWon).length,
    last,
    lastBar: !last
      ? null
      : barWon(last)
        ? "won"
        : last.bar_pick === "ours"
          ? "unconfirmed"
          : "lost",
    lastShip: ships.at(-1) ?? null,
    status: statusText(newest),
  };
}

export const PREVIEWS = [
  {
    source: "clip.mp4",
    ext: ".mp4",
    mime: "video/mp4",
    args: [
      "-an",
      "-vf",
      "fps=15,scale=480:-2:flags=lanczos",
      "-c:v",
      "libx264",
      "-preset",
      "slow",
      "-crf",
      "32",
      "-pix_fmt",
      "yuv420p",
      "-movflags",
      "+faststart",
      "-threads",
      "1",
    ],
  },
  {
    source: "strip.png",
    ext: ".jpg",
    mime: "image/jpeg",
    args: ["-vf", "scale=960:-2:flags=lanczos", "-q:v", "4"],
  },
];

export function encodePreview(src, out, args) {
  const part = `${out}.part${path.extname(out)}`;
  const oneThread = ["-threads", "1", "-filter_threads", "1"];
  const res = spawnSync(
    "nice",
    ["-n", "10", "ffmpeg", "-v", "error", "-y", ...oneThread, "-i", src, ...args, part],
    { encoding: "utf8" },
  );
  if (res.status !== 0) {
    process.stderr.write(`page: no preview for ${src}: ${res.error ?? res.stderr.trim()}\n`);
    return false;
  }
  renameSync(part, out);
  return true;
}

export function previewOf(dir, cacheDir, encode = encodePreview, kinds = PREVIEWS) {
  for (const kind of kinds) {
    const src = path.join(dir, kind.source);
    if (!existsSync(src)) continue;
    const { size, mtimeMs } = statSync(src);
    const key = createHash("sha1")
      .update(`${src}:${size}:${mtimeMs}:${kind.args.join(" ")}`)
      .digest("hex")
      .slice(0, 16);
    const file = path.join(cacheDir, `${key}${kind.ext}`);
    if (!existsSync(file) && !encode(src, file, kind.args)) return null;
    return { key, mime: kind.mime, file };
  }
  return null;
}

function boardClient() {
  const stamp = document.documentElement.dataset.stamp;
  // quirk: T3 Code serves the board sandboxed, and Chrome does not restore scroll for a sandboxed page, so a reload carries the position in the URL fragment.
  const reload = () => {
    history.replaceState(null, "", `#y=${Math.round(scrollY)}`);
    location.reload();
  };
  addEventListener("DOMContentLoaded", () => {
    if (document.getElementById("end")?.dataset.stamp !== stamp) {
      setTimeout(() => location.reload(), 5000);
      return;
    }
    const y = /^#y=(\d+)$/.exec(location.hash)?.[1];
    if (y) scrollTo(0, Number(y));
    const mediaMap = JSON.parse(document.getElementById("media").textContent);
    const shown = new IntersectionObserver(
      (entries) => {
        for (const { target, isIntersecting } of entries) {
          if (!isIntersecting) {
            target.pause();
            continue;
          }
          if (!target.src) target.src = mediaMap[target.dataset.media];
          target.play().catch(() => {});
        }
      },
      { rootMargin: "200px" },
    );
    for (const el of document.querySelectorAll("[data-media]")) {
      if (el.tagName === "VIDEO") shown.observe(el);
      else el.src = mediaMap[el.dataset.media];
    }
  });
  if (location.protocol === "file:") {
    setTimeout(reload, 60000);
    return;
  }
  const timer = setInterval(async () => {
    try {
      const res = await fetch(location.href, { cache: "no-store" });
      if (!res.ok) {
        clearInterval(timer);
        const notice = document.getElementById("notice");
        notice.textContent =
          "This view has stopped updating because its link expired. Open the board again from the latest link in the chat.";
        notice.hidden = false;
        return;
      }
      const reader = res.body.getReader();
      const text = new TextDecoder();
      let head = "";
      while (head.length < 512) {
        const { done, value } = await reader.read();
        if (done) break;
        head += text.decode(value, { stream: true });
      }
      reader.cancel();
      const latest = /data-stamp="([^"]+)"/.exec(head)?.[1];
      if (latest && latest !== stamp) reload();
    } catch {}
  }, 15000);
}

function media(dir, label, preview, data) {
  if (!dir || !existsSync(dir)) return `<div class="ph">${esc(label)}: none yet</div>`;
  const p = preview(dir);
  if (!p) return `<div class="ph">${esc(label)}: no film</div>`;
  data[p.key] = `data:${p.mime};base64,${readFileSync(p.file).toString("base64")}`;
  const tag = p.mime.startsWith("video/")
    ? `<video data-media="${p.key}" muted loop playsinline></video>`
    : `<img data-media="${p.key}" alt="${esc(label)}">`;
  return `<figure>${tag}<figcaption>${esc(label)}</figcaption></figure>`;
}

function panels(lane, s, { refsRoot, baseRoot, roundsRoot }) {
  const round =
    s.last && roundsRoot
      ? readJson(path.join(roundsRoot, lane.key, String(s.last.round), "round.json"))
      : null;
  const bar = round?.bar ?? path.join(refsRoot, lane.key, "r1");
  const pack = path.basename(bar);
  const game = readJson(path.join(refsRoot, lane.key, "bar.json"))?.clips?.find(
    (row) => row.pack_dir === pack,
  )?.game;
  const n = s.last?.round;
  return [
    [bar, game ? `bar · ${game}` : "bar"],
    [
      s.last?.old_dir ?? s.lastShip?.before_dir ?? path.join(baseRoot, lane.key),
      n ? `main before round ${n}` : "main",
    ],
    [s.last?.new_dir ?? s.lastShip?.after_dir ?? null, n ? `round ${n} build` : "latest"],
  ];
}

export function pageStamp(html) {
  return /data-stamp="([^"]+)"/.exec(html.slice(0, 512))?.[1] ?? null;
}

export function renderPage({
  lanes,
  ledger,
  refsRoot,
  baseRoot,
  roundsRoot,
  preview = () => null,
  now = new Date(),
}) {
  const events = ledger.events ?? [];
  const data = {};
  const cards = lanes
    .map((lane) => {
      const s = laneSummary(events, lane.key);
      const views = panels(lane, s, { refsRoot, baseRoot, roundsRoot })
        .map(([dir, label]) => media(dir, label, preview, data))
        .join("");
      const verdict = s.last
        ? `<p class="v ${s.last.delta_pick === "new" ? "up" : "down"}">${s.last.delta_pick === "new" ? "▲ new beat old" : "▼ old beat new"} · ${
            { won: "★ beat the bar", unconfirmed: "bar win not confirmed", lost: "bar still wins" }[
              s.lastBar
            ]
          }</p><p class="gap">${esc(s.last.bar_gap ?? "")}</p>`
        : `<p class="gap">first round running</p>`;
      return `<section class="lane">
  <header><h2>${esc(lane.name)}</h2><span class="pill">${esc(s.status)}</span></header>
  <p class="meta">bar: ${esc(lane.bar)} · rounds ${s.rounds} · shipped ${s.ships} · bar wins ${s.barWins}</p>
  <div class="grid">${views}</div>
  ${verdict}
</section>`;
    })
    .join("\n");
  const filmed = new Set(lanes.map((lane) => lane.key));
  const unfilmed = [
    ...new Set(events.filter((e) => STATUS_KINDS.includes(e.kind)).map((e) => e.lane)),
  ]
    .filter((key) => !filmed.has(key))
    .sort()
    .map((key) => {
      const s = laneSummary(events, key);
      return `<section class="lane">
  <header><h2>${esc(key)}</h2><span class="pill">${esc(s.status)}</span></header>
  <p class="meta">no film · shipped ${s.ships}</p>
</section>`;
    })
    .join("\n");
  const ships = events
    .filter((e) => e.kind === "ship")
    .slice(-40)
    .reverse()
    .map(
      (e) =>
        `<li><time>${esc(e.t.slice(11, 16))}</time> <b>${esc(e.lane)}</b> ${esc(e.summary)} <code>${esc((e.sha_main ?? "").slice(0, 9))}</code></li>`,
    )
    .join("\n");
  const mediaJson = JSON.stringify(data).replace(/</g, "\\u003c");
  const page = (stamp, when) => `<!doctype html>
<html lang="en" data-stamp="${stamp}"><head><meta charset="utf-8">
<title>Scrapkeep gauntlet</title>
<script>(${boardClient.toString()})();</script>
<style>
:root{color-scheme:dark;--bg:#0e0f12;--card:#17191e;--line:#2a2d35;--fg:#e8e6e1;--mute:#9a978f;--up:#7bd88f;--down:#ff8a65;--acc:#ffb547}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--fg);font:15px/1.45 system-ui,sans-serif}
main{max-width:1500px;margin:0 auto;padding:20px}
.notice{position:sticky;top:0;z-index:1;margin:0 0 12px;padding:8px 12px;border:1px solid var(--acc);border-radius:8px;background:#2b2210;color:var(--acc)}
.top{display:flex;align-items:baseline;gap:16px;margin-bottom:16px}.top h1{margin:0;font-size:22px}.top p{margin:0;color:var(--mute)}
.lanes{display:grid;grid-template-columns:repeat(auto-fill,minmax(680px,1fr));gap:16px}
.lane{background:var(--card);border:1px solid var(--line);border-radius:12px;padding:14px}
.lane header{display:flex;justify-content:space-between;align-items:center;gap:12px}.lane h2{margin:0;font-size:17px}
.pill{font-size:12px;border:1px solid var(--line);border-radius:999px;padding:2px 10px;color:var(--acc)}
.meta{margin:4px 0 10px;color:var(--mute);font-size:13px}
.grid{display:grid;grid-template-columns:repeat(3,1fr);gap:8px}
figure{margin:0}video,img{width:100%;aspect-ratio:16/9;object-fit:cover;border-radius:6px;background:#000;display:block}
figcaption{font-size:12px;color:var(--mute);margin-top:3px}
.ph{aspect-ratio:16/9;border:1px dashed var(--line);border-radius:6px;display:grid;place-items:center;color:var(--mute);font-size:12px}
.v{margin:10px 0 2px;font-weight:600}.v.up{color:var(--up)}.v.down{color:var(--down)}.gap{margin:0;color:var(--mute);font-size:13px}
.ships{margin-top:20px;background:var(--card);border:1px solid var(--line);border-radius:12px;padding:14px}
.ships h2{margin:0 0 8px;font-size:17px}.ships ul{margin:0;padding-left:18px}.ships li{margin:3px 0}
time{color:var(--mute);font-variant-numeric:tabular-nums}code{color:var(--acc)}
</style></head><body><main>
<p id="notice" class="notice" hidden></p>
<div class="top"><h1>Scrapkeep gauntlet</h1><p>each lane loops: build, film, blind judge against the bar, ship what wins · changed ${when} UTC</p></div>
<div class="lanes">
${cards}
${unfilmed}
</div>
<section class="ships"><h2>Shipped to main</h2><ul>
${ships || "<li>nothing yet</li>"}
</ul></section>
</main>
<script type="application/json" id="media">${mediaJson}</script>
<i id="end" data-stamp="${stamp}" hidden></i>
</body></html>
`;
  const stamp = createHash("sha1").update(page("", "")).digest("hex").slice(0, 12);
  return page(stamp, esc(now.toISOString().slice(0, 16).replace("T", " ")));
}

export function writeBoard(out, html) {
  const old = existsSync(out) ? readFileSync(out, "utf8") : "";
  const stamp = pageStamp(html);
  if (pageStamp(old) === stamp && old.includes(`<i id="end" data-stamp="${stamp}" hidden></i>`)) {
    return false;
  }
  // quirk: T3 Code shows this file through a link tied to its inode, so the board is rewritten in place; a write-and-rename would give it a new inode and break every open view.
  writeFileSync(out, html);
  return true;
}

export function prunePreviews(cacheDir, keep) {
  for (const name of readdirSync(cacheDir)) {
    if (!keep.has(name)) rmSync(path.join(cacheDir, name), { force: true });
  }
}

const BOARD_LOCKED = "GAUNTLET_BOARD_LOCKED";

function main(argv = process.argv.slice(2)) {
  const [command, ...rest] = argv;
  const flags = {};
  for (let i = 0; i < rest.length; i += 2) flags[rest[i].replace(/^--/, "")] = rest[i + 1];
  if (command !== "record" && command !== "render") {
    console.log("Usage: page.mjs record --json '<event>' | render [--root dir]");
    return 2;
  }
  const root = flags.root ?? path.join(os.homedir(), "scratch", "gauntlet");
  const out = path.join(root, "live", "index.html");
  const cacheDir = path.join(root, "live", "previews");
  mkdirSync(cacheDir, { recursive: true });
  if (process.platform === "linux" && process.env[BOARD_LOCKED] !== "1") {
    // quirk: Node cannot hold a file lock, so the run re-executes itself under flock(1); runs that overlap would encode into the same preview files and prune each other's previews.
    const res = spawnSync(
      "flock",
      [path.join(root, "live", ".lock"), process.execPath, fileURLToPath(import.meta.url), ...argv],
      { stdio: "inherit", env: { ...process.env, [BOARD_LOCKED]: "1" } },
    );
    if (res.error) throw res.error;
    return res.status ?? 1;
  }
  const ledgerFile = flags.ledger ?? path.join(root, "ledger.json");
  if (command === "record") {
    const row = appendEvent(ledgerFile, JSON.parse(flags.json ?? "{}"));
    console.log(JSON.stringify(row));
  }
  const used = new Set();
  const html = renderPage({
    lanes: loadLanes(),
    ledger: readLedger(ledgerFile),
    refsRoot: path.join(root, "refs"),
    baseRoot: path.join(root, "base"),
    roundsRoot: path.join(root, "rounds"),
    preview: (dir) => {
      const p = previewOf(dir, cacheDir);
      if (p) used.add(path.basename(p.file));
      return p;
    },
  });
  prunePreviews(cacheDir, used);
  const changed = writeBoard(out, html);
  console.log(changed ? out : `${out} (unchanged)`);
  return 0;
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  process.exitCode = main();
}
