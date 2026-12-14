#!/usr/bin/env node

import { existsSync, mkdirSync, readFileSync, renameSync, writeFileSync } from "node:fs";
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

export function appendEvent(file, event, now = new Date()) {
  const ledger = readLedger(file);
  const row = { t: now.toISOString(), ...event };
  if (!row.lane || !row.kind) throw new Error("an event needs lane and kind");
  ledger.events.push(row);
  mkdirSync(path.dirname(file), { recursive: true });
  const tmp = `${file}.tmp`;
  writeFileSync(tmp, JSON.stringify(ledger, null, 2) + "\n");
  renameSync(tmp, file);
  return row;
}

export function laneSummary(events, key) {
  const mine = events.filter((e) => e.lane === key);
  const rounds = mine.filter((e) => e.kind === "round");
  const ships = mine.filter((e) => e.kind === "ship");
  const last = rounds.at(-1) ?? null;
  const barWins = rounds.filter((r) => r.bar_pick === "ours").length;
  const status =
    mine.filter((e) => e.kind === "status").at(-1)?.text ??
    (rounds.length ? "looping" : "starting");
  return {
    rounds: rounds.length,
    ships: ships.length,
    barWins,
    last,
    lastShip: ships.at(-1) ?? null,
    status,
  };
}

function media(dir, label) {
  if (!dir) return `<div class="ph">${esc(label)}: none yet</div>`;
  const clip = path.join(dir, "clip.mp4");
  const strip = path.join(dir, "strip.png");
  if (existsSync(clip)) {
    return `<figure><video src="file://${esc(clip)}" autoplay muted loop playsinline></video><figcaption>${esc(label)}</figcaption></figure>`;
  }
  if (existsSync(strip))
    return `<figure><img src="file://${esc(strip)}" alt=""><figcaption>${esc(label)}</figcaption></figure>`;
  return `<div class="ph">${esc(label)}: missing</div>`;
}

export function renderPage({ lanes, ledger, refsRoot, baseRoot, now = new Date() }) {
  const events = ledger.events ?? [];
  const cards = lanes
    .map((lane) => {
      const s = laneSummary(events, lane.key);
      const bar = path.join(refsRoot, lane.key, "r1");
      const before = s.lastShip?.before_dir ?? path.join(baseRoot, lane.key);
      const after = s.lastShip?.after_dir ?? s.last?.new_dir ?? null;
      const verdict = s.last
        ? `<p class="v ${s.last.delta_pick === "new" ? "up" : "down"}">${s.last.delta_pick === "new" ? "▲ new beat old" : "▼ old beat new"} · ${
            s.last.bar_pick === "ours" ? "★ beat the bar" : "bar still wins"
          }</p><p class="gap">${esc(s.last.bar_gap ?? "")}</p>`
        : `<p class="gap">first round running</p>`;
      return `<section class="lane">
  <header><h2>${esc(lane.name)}</h2><span class="pill">${esc(s.status)}</span></header>
  <p class="meta">bar: ${esc(lane.bar)} · rounds ${s.rounds} · shipped ${s.ships} · bar wins ${s.barWins}</p>
  <div class="grid">${media(existsSync(bar) ? bar : null, "bar")}${media(existsSync(before) ? before : null, "before")}${media(after, "latest")}</div>
  ${verdict}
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
  return `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta http-equiv="refresh" content="30">
<title>Scrapkeep gauntlet</title>
<style>
:root{color-scheme:dark;--bg:#0e0f12;--card:#17191e;--line:#2a2d35;--fg:#e8e6e1;--mute:#9a978f;--up:#7bd88f;--down:#ff8a65;--acc:#ffb547}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--fg);font:15px/1.45 system-ui,sans-serif}
main{max-width:1500px;margin:0 auto;padding:20px}
.top{display:flex;align-items:baseline;gap:16px;margin-bottom:16px}.top h1{margin:0;font-size:22px}.top p{margin:0;color:var(--mute)}
.lanes{display:grid;grid-template-columns:repeat(auto-fill,minmax(680px,1fr));gap:16px}
.lane{background:var(--card);border:1px solid var(--line);border-radius:12px;padding:14px}
.lane header{display:flex;justify-content:space-between;align-items:center}.lane h2{margin:0;font-size:17px}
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
<div class="top"><h1>Scrapkeep gauntlet</h1><p>each lane loops: build, film, blind judge against the bar, ship what wins · updated ${esc(now.toISOString().slice(0, 16).replace("T", " "))} UTC</p></div>
<div class="lanes">
${cards}
</div>
<section class="ships"><h2>Shipped to main</h2><ul>
${ships || "<li>nothing yet</li>"}
</ul></section>
</main></body></html>
`;
}

function main(argv = process.argv.slice(2)) {
  const [command, ...rest] = argv;
  const flags = {};
  for (let i = 0; i < rest.length; i += 2) flags[rest[i].replace(/^--/, "")] = rest[i + 1];
  const root = flags.root ?? path.join(os.homedir(), "scratch", "gauntlet");
  const ledgerFile = flags.ledger ?? path.join(root, "ledger.json");
  if (command === "record") {
    const row = appendEvent(ledgerFile, JSON.parse(flags.json ?? "{}"));
    console.log(JSON.stringify(row));
  } else if (command !== "render") {
    console.log("Usage: page.mjs record --json '<event>' | render [--root dir]");
    return 2;
  }
  const out = path.join(root, "live", "index.html");
  mkdirSync(path.dirname(out), { recursive: true });
  const html = renderPage({
    lanes: loadLanes(),
    ledger: readLedger(ledgerFile),
    refsRoot: path.join(root, "refs"),
    baseRoot: path.join(root, "base"),
  });
  writeFileSync(`${out}.tmp`, html);
  renameSync(`${out}.tmp`, out);
  console.log(out);
  return 0;
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  process.exitCode = main();
}
