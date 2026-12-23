import { existsSync, readFileSync, readdirSync, statSync } from "node:fs";
import path from "node:path";

export function standstills(changes, limitMs) {
  const found = [];
  for (let i = 1; i < changes.length; i++)
    if (changes[i] - changes[i - 1] > limitMs) found.push({ from: changes[i - 1], to: changes[i] });
  return found;
}

export function filesUnder(dir) {
  if (!existsSync(dir)) return [];
  return readdirSync(dir, { recursive: true })
    .map((rel) => ({ rel, stat: statSync(path.join(dir, rel)) }))
    .filter(({ stat }) => stat.isFile())
    .map(({ rel, stat }) => ({ file: rel, bytes: stat.size }));
}

export function threadLook(pid, read = (file) => readFileSync(file, "utf8")) {
  try {
    const stat = read(`/proc/${pid}/stat`);
    const fields = stat.slice(stat.lastIndexOf(")") + 2).split(" ");
    return {
      state: fields[0],
      wait: read(`/proc/${pid}/wchan`).trim(),
      majorFaults: +fields[9],
      readMb: +/^read_bytes: (\d+)/m.exec(read(`/proc/${pid}/io`))[1] / 1e6,
    };
  } catch {
    return null;
  }
}

export function parseSamples(text, startedMs) {
  const samples = [];
  for (const m of text.matchAll(/^\s*(\d+)\s+(\d+\.\d+):\s+\S+\s+(.*)$/gm)) {
    const dso = /\(([^()]*)\)\s*$/.exec(m[3])?.[1] ?? "?";
    samples.push({
      tid: +m[1],
      at: +m[2] * 1000 - startedMs,
      dso: path.basename(dso),
    });
  }
  return samples;
}

function shares(rows, total = rows.length) {
  const counts = {};
  for (const row of rows) counts[row] = (counts[row] ?? 0) + 1;
  return Object.entries(counts)
    .sort((a, b) => b[1] - a[1])
    .slice(0, 4)
    .map(([name, n]) => `${name} ${Math.round((100 * n) / total)}%`);
}

export function explain({ from, to }, { looks, samples, lines, mainTid, hz }) {
  const inside = ({ at }) => at >= from && at <= to;
  const seen = looks.filter(inside);
  const taken = samples.filter(inside);
  const main = taken.filter((s) => s.tid === mainTid);
  const others = taken.filter((s) => s.tid !== mainTid);
  return {
    from,
    ms: to - from,
    main: shares(seen.map((l) => (l.state === "S" ? `waits:${l.wait}` : l.state))),
    mainBusy: main.length / hz / ((to - from) / 1000),
    mainIn: shares(main.map((s) => s.dso)),
    othersBusy: others.length / hz / ((to - from) / 1000),
    othersIn: shares(others.map((s) => s.dso)),
    readMb: seen.length ? Math.round(seen.at(-1).readMb - seen[0].readMb) : 0,
    log: lines.filter(inside).map((l) => l.text),
  };
}

// A stop belongs to the place where most of it happens: it can begin a moment before the line
// that names the place it stands in.
function placeOf({ from, to }, phases) {
  const inside = phases.map(
    ({ at }, i) => Math.min(to, phases[i + 1]?.at ?? Infinity) - Math.max(from, at),
  );
  return inside.indexOf(Math.max(...inside));
}

export const FIRST_START = { stillMs: 1000, firstPictureMs: 5000, freeGb: 12 };

export function firstStartVerdict({ changes, phases, goal, errors, machines, threads }) {
  const reasons = [];
  if (!phases.some(({ name }) => name === goal)) reasons.push(`never reached ${goal}`);
  if (errors) reasons.push(`${errors} errors in the log`);
  if (!changes.length) reasons.push("no picture");
  else if (changes[0] > FIRST_START.firstPictureMs)
    reasons.push(`first picture after ${changes[0]} ms`);
  for (const { from, to } of standstills(changes, FIRST_START.stillMs))
    reasons.push(
      `${phases[placeOf({ from, to }, phases)].name}: picture stood still ${to - from} ms at ${from} ms`,
    );
  const full = machines.some(({ load, freeGb }) => load > threads || freeGb < FIRST_START.freeGb);
  if (!reasons.length) return { verdict: "PASS", reasons };
  return { verdict: full ? "NOT MEASURABLE NOW" : "FAIL", reasons };
}

// The game logs every frame over 50 ms by its own clock, before play and in it.
export function longFrames(log) {
  return [
    ...log.matchAll(
      /LIVE_FRAME t=(\d+) gap=(\d+)|SCRAPKEEP_BOOT menu frame gap=(\d+)[^\n]*? ms=(\d+)/g,
    ),
  ].map((m) => {
    const to = m[1] === undefined ? +m[4] : +m[1] / 1000;
    return { from: to - +(m[2] ?? m[3]) / 1000, to };
  });
}

// The recording sometimes dies while the game goes on. The rest of the run then counts by the
// game's own frames, or a dead recording would read as one long standstill.
export function mendRecording(changes, frames) {
  const end = changes.at(-1);
  const lost = changes.at(-2);
  const rest = frames.filter(({ to }) => to > lost).sort((a, b) => a.from - b.from);
  const longest = Math.max(0, ...rest.map(({ from, to }) => to - from));
  if (!(end - lost > 5000) || !rest.length || longest > (end - lost) / 2) return { changes };
  const mended = changes.slice(0, -1);
  const fill = (until) => {
    while (mended.at(-1) + 100 < until) mended.push(mended.at(-1) + 100);
  };
  for (const { from, to } of rest) {
    if (to <= mended.at(-1) || to >= end) continue;
    fill(from);
    if (from > mended.at(-1)) mended.push(Math.round(from));
    mended.push(Math.round(to));
  }
  fill(end);
  return { changes: [...mended, end], lostAt: lost };
}

// One row for each place on the way: how long it lasts, how long the picture stands there in all
// (every stop over 0.3 s), its longest stop, and how many last over a second.
export function standstillTable(changes, phases, end) {
  const rows = phases.filter(({ at }) => at < end);
  const stops = standstills(changes, 300).filter(({ from }) => from < end);
  return rows.map(({ name, at }, i) => {
    const lengths = stops.filter((s) => placeOf(s, rows) === i).map(({ from, to }) => to - from);
    return {
      place: name,
      seconds: ((rows[i + 1]?.at ?? end) - at) / 1000,
      still: lengths.reduce((sum, ms) => sum + ms, 0) / 1000,
      longest: Math.max(0, ...lengths) / 1000,
      overSecond: lengths.filter((ms) => ms > FIRST_START.stillMs).length,
    };
  });
}
