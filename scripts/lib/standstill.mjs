import { existsSync, readFileSync, readdirSync, statSync } from "node:fs";
import path from "node:path";

export function standstills(changes, limitMs) {
  const found = [];
  for (let i = 1; i < changes.length; i++)
    if (changes[i] - changes[i - 1] > limitMs)
      found.push({ from: changes[i - 1], to: changes[i] });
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
    main: shares(
      seen.map((l) => (l.state === "S" ? `waits:${l.wait}` : l.state)),
    ),
    mainBusy: main.length / hz / ((to - from) / 1000),
    mainIn: shares(main.map((s) => s.dso)),
    othersBusy: others.length / hz / ((to - from) / 1000),
    othersIn: shares(others.map((s) => s.dso)),
    readMb: seen.length ? Math.round(seen.at(-1).readMb - seen[0].readMb) : 0,
    log: lines.filter(inside).map((l) => l.text),
  };
}
