export const WIDE = 160;
export const HIGH = 90;
export const BLOCK = 10;
const ACROSS = WIDE / BLOCK;
const DOWN = HIGH / BLOCK;
const SAME = 0.05;
export const LEVELS = 12;
export const TIMES = 4;
const BACK = 0.35;
const ALIKE = 0.12;
const CUT = 0.5;
const NEAR = [-2, -1, 0, 1, 2];
const FEW = 8;
const COARSE = 5;

export function blocks(a, b) {
  const out = new Float64Array(ACROSS * DOWN);
  for (let y = 0; y < HIGH; y++)
    for (let x = 0; x < WIDE; x++) {
      const at = y * WIDE + x;
      out[Math.floor(y / BLOCK) * ACROSS + Math.floor(x / BLOCK)] +=
        Math.abs(a[at] - b[at]) / BLOCK ** 2;
    }
  return out;
}

const mean = (list) => list.reduce((sum, v) => sum + v, 0) / list.length;

export function fresh(frames) {
  const kept = [];
  for (const frame of frames) {
    const last = kept.at(-1);
    if (last && mean(blocks(last.grey, frame.grey)) < SAME) last.until = frame.at;
    else kept.push({ ...frame, until: frame.at });
  }
  return kept;
}

function patches(marked) {
  const left = new Set(marked);
  const out = [];
  for (const first of marked) {
    if (!left.delete(first)) continue;
    const patch = [first];
    for (const i of patch) {
      const x = i % ACROSS;
      for (const [near, ok] of [
        [i - 1, x > 0],
        [i + 1, x < ACROSS - 1],
        [i - ACROSS, true],
        [i + ACROSS, true],
      ])
        if (ok && left.delete(near)) patch.push(near);
    }
    out.push(patch);
  }
  return out;
}

export function pops(kept) {
  const steps = kept.slice(1).map((f, i) => blocks(kept[i].grey, f.grey));
  const out = [];
  for (let i = 1; i < steps.length - 1; i++) {
    const over = kept[i + 2] ? blocks(kept[i].grey, kept[i + 2].grey) : null;
    const marked = [];
    for (let b = 0; b < ACROSS * DOWN; b++) {
      const now = steps[i][b];
      if (now < LEVELS) continue;
      const blinks = over && steps[i + 1][b] > now / 2 && over[b] < now * BACK;
      if (blinks || now > TIMES * Math.max(steps[i - 1][b], steps[i + 1][b], 1)) marked.push(b);
    }
    const cut = marked.length > ACROSS * DOWN * CUT;
    for (const patch of cut ? [marked] : patches(marked)) {
      const blinks = patch.filter((b) => over[b] < steps[i][b] * BACK).length > patch.length / 2;
      const xs = patch.map((b) => b % ACROSS);
      const ys = patch.map((b) => Math.floor(b / ACROSS));
      out.push({
        kind: cut ? "cut" : blinks ? "blink" : "pop",
        at: kept[i + 1].at,
        near: NEAR.map((n) => kept[Math.min(Math.max(i + 1 + n, 0), kept.length - 1)].n),
        share: patch.length / (ACROSS * DOWN),
        levels: Math.round(Math.max(...patch.map((b) => steps[i][b]))),
        box: [
          Math.min(...xs) / ACROSS,
          Math.min(...ys) / DOWN,
          (Math.max(...xs) + 1) / ACROSS,
          (Math.max(...ys) + 1) / DOWN,
        ],
      });
    }
  }
  return out.sort((a, b) => b.levels * Math.sqrt(b.share) - a.levels * Math.sqrt(a.share));
}

function coarse(grey) {
  const across = WIDE / COARSE;
  const out = new Float64Array((across * HIGH) / COARSE);
  for (let y = 0; y < HIGH; y++)
    for (let x = 0; x < WIDE; x++)
      out[Math.floor(y / COARSE) * across + Math.floor(x / COARSE)] +=
        grey[y * WIDE + x] / COARSE ** 2;
  return out;
}

function gap(a, b) {
  let sum = 0;
  for (let i = 0; i < a.length; i++) sum += Math.abs(a[i] - b[i]);
  return sum / a.length;
}

export function repeats(frames) {
  const small = frames.map((f) => coarse(f.grey));
  const apart = (lag) => mean(small.slice(lag).map((grey, i) => gap(small[i], grey)));
  const longest = Math.floor(frames.length / 2);
  if (longest < FEW) return null;
  const all = Array.from({ length: longest }, (_, i) => apart(i + 1));
  const most = Math.max(...all);
  if (most < 1) return null;
  const top = all.findIndex((v) => v > most / 2);
  const lag = all.findIndex((v, i) => i > top && v < most * ALIKE);
  return lag < 0 ? null : frames[lag + 1].at - frames[0].at;
}
