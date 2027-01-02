import {
  about,
  apart,
  back,
  cross,
  dot,
  depthOf,
  insideOf,
  size,
  sub,
  times,
  turned,
  unit,
} from "./glb-motion.mjs";

const DEG = 180 / Math.PI;
const AXES = { x: [1, 0, 0], y: [0, 1, 0], z: [0, 0, 1] };
export const SNAP_DEG = 25;
export const SNAP_TIMES = 4;
const HOLD = 0.2;
const BESIDE = 0.6;
const JUMP = 1.5;
const STILL = 0.12;
const BREAK_TIMES = 1.5;
const BREAK_DEG = 1.5;
export const SINK = 0.03;
export const SLIP = 0.02;
const NEAR_GROUND = 0.003;
const POINTS = 220;
const PLAY = 1;
const LOOKS_PER_S = 15;

export const bare = (name) => name.replace(/[._][LR]$/, "");
const round = (n, digits = 1) => Number(n.toFixed(digits));

export function tableFor(rig, table, model) {
  const own = table.models[model] ?? {};
  const names = new Set(rig.nodes.map((n) => n.name));
  const [family, rows] = Object.entries(table.families).find(([, f]) =>
    f.has.every((n) => names.has(n)),
  ) ?? ["none", {}];
  return {
    family,
    ...rows,
    ...own,
    joints: { ...rows.joints, ...hingesOf(own.hinges, names), ...own.joints },
    clips: { ...own.clips },
  };
}

/** A hinge turns about one axis and no other. Its name may end in * and then stands for all that begin so. */
export function hingesOf(hinges = {}, names) {
  const joints = {};
  for (const [pattern, { speed, ...turns }] of Object.entries(hinges)) {
    const [axis, ...more] = Object.keys(turns);
    if (!(axis in AXES) || more.length)
      throw new Error(`hinge ${pattern}: give one of x, y, z and perhaps speed`);
    const start = pattern.endsWith("*") && pattern.slice(0, -1);
    const found = [...names].filter((n) => (start === false ? n === pattern : n.startsWith(start)));
    if (!found.length) throw new Error(`hinge ${pattern}: no such part`);
    const still = Object.fromEntries(Object.keys(AXES).map((a) => [a, [-PLAY, PLAY]]));
    for (const name of found) joints[name] = { ...still, ...turns, ...(speed && { speed }) };
  }
  return joints;
}

export function moments(clip) {
  const n = Math.max(1, Math.round(clip.length / clip.step));
  return Array.from({ length: n + 1 }, (_, i) => (i * clip.length) / n);
}

export function angles(rig, clip, rows) {
  const rest = rig.local(null, 0);
  const at = moments(clip);
  const poses = at.map((t) => rig.local(clip, t));
  const out = [];
  rig.nodes.forEach((node, i) => {
    const moves = clip.tracks.some((t) => t.node === i && t.path !== "scale" && t.at.length > 1);
    if (!moves) return;
    const row = rows[node.name] ?? rows[bare(node.name)] ?? {};
    const side = /[._][LR]$/.exec(node.name)?.[0] ?? "";
    const next = row.to ? rig.node(row.to + side) : -1;
    const seen = { turn: [], x: [], y: [], z: [] };
    let hinge;
    if (next >= 0) {
      seen.bend = [];
      if (!row.free) seen.side = [];
      hinge = unit(cross(rest[i].t, turned(rest[i].q, rest[next].t)));
    }
    for (const pose of poses) {
      const turn = times(back(rest[i].q), pose[i].q);
      seen.turn.push(apart(rest[i].q, pose[i].q));
      for (const [name, axis] of Object.entries(AXES)) seen[name].push(about(turn, axis));
      if (next < 0) continue;
      const before = unit(pose[i].t);
      const after = unit(turned(pose[i].q, pose[next].t));
      const over = cross(before, after);
      const bend = Math.atan2(row.free ? size(over) : dot(over, hinge), dot(before, after)) * DEG;
      seen.bend.push(bend);
      if (!row.free) seen.side.push(Math.asin(Math.max(-1, Math.min(1, dot(after, hinge)))) * DEG);
    }
    const steps = at.slice(1).map((_, k) => apart(poses[k][i].q, poses[k + 1][i].q));
    const shifts = at.slice(1).map((_, k) => size(sub(poses[k + 1][i].t, poses[k][i].t)));
    if (Math.max(0, ...steps) < 0.5 && Math.max(0, ...shifts) < 1e-4 && Math.max(...seen.turn) < 1)
      return;
    out.push({ joint: node.name, index: i, row, at, seen, steps, shifts });
  });
  return { at, poses, joints: out };
}

export function range(at, values) {
  let low = 0;
  let high = 0;
  values.forEach((v, i) => {
    if (v < values[low]) low = i;
    if (v > values[high]) high = i;
  });
  return { min: round(values[low]), minAt: at[low], max: round(values[high]), maxAt: at[high] };
}

export function limitFaults({ joints }, clipRow = {}) {
  const faults = [];
  for (const { joint, row, at, seen, steps } of joints) {
    const more = { ...row, ...clipRow.joints?.[joint], ...clipRow.joints?.[bare(joint)] };
    for (const what of Object.keys(seen)) {
      if (!more[what]) continue;
      const found = range(at, seen[what]);
      const [min, max] = more[what];
      if (found.min < min)
        faults.push({
          kind: "limit",
          joint,
          how: `${what} below`,
          much: min - found.min,
          at: found.minAt,
          text: `${what} ${found.min}°, least allowed ${min}°`,
        });
      if (found.max > max)
        faults.push({
          kind: "limit",
          joint,
          how: `${what} above`,
          much: found.max - max,
          at: found.maxAt,
          text: `${what} ${found.max}°, most allowed ${max}°`,
        });
    }
    if (more.speed && steps.length) {
      const pace = at[1] - at[0];
      const k = steps.indexOf(Math.max(...steps));
      if (steps[k] / pace > more.speed)
        faults.push({
          kind: "speed",
          joint,
          much: steps[k] / pace,
          at: at[k + 1],
          text: `turns ${round(steps[k], 0)}° between two keys (${round(steps[k] / pace, 0)}°/s, most allowed ${more.speed})`,
        });
    }
  }
  return faults;
}

export function snapFaults({ joints, poses }, tall) {
  const faults = [];
  for (const { joint, index, at, steps, shifts } of joints) {
    const search = (how, list, floor, across, say) => {
      const calm = (k, around) => {
        const near = around.map((i) => list[i]).filter((v) => v !== undefined);
        return near.length && list[k] > floor && list[k] > SNAP_TIMES * Math.max(...near);
      };
      const snap = (k, much, text) =>
        faults.push({ kind: "snap", joint, how, much, at: at[k + 1], text });
      for (let k = 0; k < list.length; k++) {
        if (calm(k, [k - 1, k + 1]))
          snap(k, list[k], `jumps ${say(list[k])} between two keys and is calm around it`);
        const pair = [k - 1, k + 2];
        if (
          calm(k, pair) &&
          calm(k + 1, pair) &&
          across(poses[k][index], poses[k + 2][index]) < list[k] / 2
        )
          snap(k, list[k], `stands ${say(list[k])} off for one key and is back in the next`);
      }
    };
    const turn = (p, q) => apart(p.q, q.q);
    const shift = (p, q) => size(sub(p.t, q.t));
    search("turn", steps, SNAP_DEG, turn, (n) => `${round(n, 0)}°`);
    search(
      "shift",
      shifts.map((n) => 100 * n),
      4 * tall,
      (p, q) => 100 * shift(p, q),
      (n) => `${round(n)} cm`,
    );
  }
  return faults;
}

const spin = (a, b) => {
  const d = times(back(a), b);
  const s = d[3] < 0 ? -1 : 1;
  const long = Math.hypot(d[0], d[1], d[2]);
  const turn = 2 * DEG * Math.atan2(long, s * d[3]);
  return long ? [d[0], d[1], d[2]].map((n) => (s * n * turn) / long) : [0, 0, 0];
};

export function seam(rig, clip) {
  const { step, length } = clip;
  const wrap = (t) => ((t % length) + length) % length;
  const pose = (k) => rig.local(clip, k === 0 ? 0 : wrap(k * step));
  const gap = (a, b) => {
    let most = 0;
    for (const t of clip.tracks) {
      const [p, q] = [a[t.node], b[t.node]];
      if (t.path === "rotation") most = Math.max(most, apart(p.q, q.q));
      else {
        const key = t.path === "scale" ? "s" : "t";
        most = Math.max(most, 100 * size(sub(p[key], q[key])));
      }
    }
    return most;
  };
  const steps = [];
  for (let k = -8; k < 8; k++) steps.push(gap(pose(k), pose(k + 1)));
  const usual = [...steps.slice(0, 6), ...steps.slice(10)].sort((a, b) => a - b)[6];
  const inside = steps.slice(6, 10);
  const others = [];
  for (let k = 2; (k + 3) * step < length; k++) others.push(gap(pose(k), pose(k + 1)));
  const most = Math.max(STILL * 4, ...others);
  const stops = (list, i) =>
    list[i] < usual * HOLD && Math.min(list[i - 1], list[i + 1]) > usual * BESIDE;
  const pauses = others.some((_, i) => i > 0 && i < others.length - 1 && stops(others, i));
  let verdict = "smooth";
  if (inside[1] > most * JUMP || gap(pose(0), rig.local(clip, length)) > usual + most / 2)
    verdict = "jumps";
  else if (usual < STILL) verdict = "rests";
  else if (!pauses && [6, 7, 8, 9].some((i) => stops(steps, i))) verdict = "holds";

  const breaks = [];
  const at = moments(clip);
  const poses = at.map((t) => rig.local(clip, t));
  for (const i of new Set(clip.tracks.filter((t) => t.path === "rotation").map((t) => t.node))) {
    if (at.length < 6) break;
    const speeds = at.slice(1).map((_, k) => spin(poses[k][i].q, poses[k + 1][i].q));
    const changes = speeds
      .slice(1)
      .map((s, k) => size(sub(s, speeds[k])))
      .sort((a, b) => a - b);
    const mostChange = changes.at(-1);
    const here = size(sub(speeds[0], speeds.at(-1)));
    if (here > Math.max(BREAK_DEG, BREAK_TIMES * mostChange))
      breaks.push({
        joint: rig.nodes[i].name,
        change: round(here / step, 0),
        most: round(mostChange / step, 0),
      });
  }
  return { verdict, usual: round(usual, 2), steps: inside.map((s) => round(s, 2)), breaks };
}

export function seamFaults(found, clip) {
  const faults = [];
  if (found.verdict === "holds")
    faults.push({
      kind: "loop",
      how: "holds",
      much: 0,
      at: clip.length,
      text: "a pose stands still at the new start",
    });
  if (found.verdict === "jumps")
    faults.push({
      kind: "loop",
      how: "jumps",
      much: found.steps[1],
      at: clip.length,
      text: "the last pose does not lead into the first",
    });
  else
    for (const b of found.breaks)
      faults.push({
        kind: "loop",
        joint: b.joint,
        much: b.change,
        at: clip.length,
        text: `its speed breaks at the new start: ${b.change}°/s at once, elsewhere ${b.most} at most`,
      });
  return faults;
}

export function armOrder({ joints }, chains = []) {
  const out = [];
  for (const chain of chains)
    for (const side of [".L", ".R"]) {
      const parts = chain.map((name) => joints.find((j) => j.joint === name + side));
      if (parts.some((p) => !p || Math.max(...p.steps) < 3)) continue;
      const peaks = parts.map((p) => p.at[p.steps.indexOf(Math.max(...p.steps)) + 1]);
      out.push({
        arm: side.slice(1),
        peaks,
        follows: peaks[0] <= peaks[1] && peaks[1] <= peaks[2] && peaks[0] < peaks[2],
      });
    }
  return out;
}

export function box(rig) {
  const { joint } = rig.surface;
  if (!joint.length) return null;
  const p = rig.skinned(rig.world(rig.local(null, 0)), [...joint.keys()]);
  const low = [Infinity, Infinity, Infinity];
  const high = [-Infinity, -Infinity, -Infinity];
  for (let i = 0; i < p.length; i++) {
    low[i % 3] = Math.min(low[i % 3], p[i]);
    high[i % 3] = Math.max(high[i % 3], p[i]);
  }
  return { size: high.map((v, i) => v - low[i]), lowest: low[1] };
}

export const height = (rig) => box(rig)?.size[1] ?? 1;

const named = (rig, names) =>
  rig.nodes.map((n) => names.includes(n.name) || names.includes(bare(n.name)));

function spread(list, most) {
  if (list.length <= most) return list;
  return Array.from({ length: most }, (_, i) => list[Math.floor((i * list.length) / most)]);
}

export function throughFaults(rig, clip, pairs = [], tall = 1) {
  const { joint, triangles } = rig.surface;
  const found = [];
  for (const pair of pairs) {
    const part = named(rig, pair.part);
    const body = named(rig, pair.body);
    const points = [];
    joint.forEach((j, v) => part[j] && points.push(v));
    const shell = [];
    for (let t = 0; t < triangles.length; t += 3)
      if ([0, 1, 2].every((k) => body[joint[triangles[t + k]]]))
        shell.push(triangles[t], triangles[t + 1], triangles[t + 2]);
    if (!points.length || !shell.length) continue;
    const used = [...new Set(shell)];
    const slot = new Map(used.map((v, i) => [v, i]));
    const faces = shell.map((v) => slot.get(v));
    const sample = spread(points, POINTS);
    const look = (pose) => {
      const world = rig.world(pose);
      const [skin, at] = [rig.skinned(world, used), rig.skinned(world, sample)];
      return [skin, at, insideOf(skin, faces, at)];
    };
    const built = look(rig.local(null, 0))[2];
    const worst = new Map();
    const looks = Math.max(1, Math.ceil(clip.length * LOOKS_PER_S));
    for (let n = 0; n <= looks; n++) {
      const time = (n * clip.length) / looks;
      const [skin, at, inside] = look(rig.local(clip, time));
      sample.forEach((v, i) => {
        if (built[i] || !inside[i]) return;
        const name = rig.nodes[joint[v]].name;
        const least = worst.get(name)?.depth ?? SINK * tall;
        const deep = depthOf(skin, faces, at.subarray(i * 3, i * 3 + 3), least);
        if (deep)
          worst.set(name, {
            depth: deep.depth,
            time,
            into: rig.nodes[joint[used[faces[deep.triangle * 3]]]].name,
          });
      });
    }
    for (const [name, w] of worst)
      found.push({
        kind: "through",
        joint: name,
        much: 100 * w.depth,
        at: w.time,
        text: `sinks ${round(100 * w.depth)} cm into ${w.into}`,
      });
  }
  return found;
}

export function feet(rig, clip, names = [], tall = 1) {
  if (!names.length) return null;
  const { joint } = rig.surface;
  const at = moments(clip);
  const worlds = at.map((t) => rig.world(rig.local(clip, t)));
  const found = [];
  rig.nodes.forEach((node, i) => {
    if (!names.includes(node.name) && !names.includes(bare(node.name))) return;
    const points = [];
    joint.forEach((j, v) => rig.under(j, i) && points.push(v));
    if (points.length)
      found.push({
        joint: node.name,
        places: worlds.map((w) => rig.skinned(w, spread(points, 600))),
      });
  });
  if (!found.length) return null;
  const lows = found
    .flatMap((f) =>
      f.places.map((p) => {
        let low = Infinity;
        for (let i = 1; i < p.length; i += 3) low = Math.min(low, p[i]);
        return low;
      }),
    )
    .sort((a, b) => a - b);
  const ground = lows[Math.floor(lows.length * 0.05)];
  const pace = at[1] - at[0];
  const moved = [];
  for (const f of found) {
    f.moves = at.slice(1).map((_, k) => {
      const [a, b] = [f.places[k], f.places[k + 1]];
      let [x, z, n] = [0, 0, 0];
      for (let i = 0; i < a.length; i += 3) {
        const top = ground + NEAR_GROUND * tall;
        if (a[i + 1] > top || b[i + 1] > top) continue;
        x += b[i] - a[i];
        z += b[i + 2] - a[i + 2];
        n++;
      }
      return n ? [x / n / pace, z / n / pace] : null;
    });
    moved.push(...f.moves.filter(Boolean));
  }
  if (!moved.length) return null;
  const middle = (axis) =>
    moved.map((m) => m[axis]).sort((a, b) => a - b)[Math.floor(moved.length / 2)];
  const belt = [middle(0), middle(1)];
  const rows = found.map((f) => {
    let [x, z] = [0, 0];
    let worst = { slip: 0, at: 0 };
    let start = null;
    f.moves.forEach((m, k) => {
      if (!m) {
        [x, z, start] = [0, 0, null];
        return;
      }
      start ??= k;
      x += (m[0] - belt[0]) * pace;
      z += (m[1] - belt[1]) * pace;
      const slip = Math.hypot(x, z);
      if (slip > worst.slip) worst = { slip, at: at[k + 1] };
    });
    return {
      joint: f.joint,
      planted: round(f.moves.filter(Boolean).length / f.moves.length, 2),
      ...worst,
    };
  });
  const lands = (f) => f.moves.filter((m, k) => m && !f.moves[(k || f.moves.length) - 1]).length;
  const steps = found.reduce((n, f) => n + lands(f), 0);
  const speed = Math.hypot(...belt);
  return {
    speed: round(speed, 2),
    cadence: round(steps / clip.length, 2),
    stride: steps ? round((speed * clip.length * found.length) / steps, 2) : 0,
    planted: round(rows.reduce((n, r) => n + r.planted, 0) / rows.length, 2),
    feet: rows,
  };
}

export function feetFaults(found, tall, most = SLIP * tall) {
  return (found?.feet ?? [])
    .filter((f) => f.slip > most)
    .map((f) => ({
      kind: "slip",
      joint: f.joint,
      much: 100 * f.slip,
      at: f.at,
      text: `slips ${round(100 * f.slip)} cm while it stands on the ground, most allowed ${round(100 * most)}`,
    }));
}

export function checkHolds(rig, holds = {}) {
  for (const [joint, { at, clips }] of Object.entries(holds)) {
    if (at?.length !== 3) throw new Error(`${joint} holds nothing: its place 'at' is missing`);
    const wrong = [
      ...Object.keys(clips).filter((name) => !rig.clips.has(name)),
      ...[...rig.clips.keys()].filter((name) => !(name in clips)),
    ];
    if (wrong.length)
      throw new Error(
        `${joint}: the holds and the model do not have the same clips: ${wrong.join(", ")}`,
      );
  }
}

export function holdsOf(holds = {}, clip) {
  const slack = clip.step / 2;
  return Object.entries(holds).flatMap(([joint, { at, most_m, clips }]) => {
    const spans = clips[clip.name] === "all" ? [[0, clip.length]] : clips[clip.name];
    const lost = spans.find(
      ([from, to]) => !moments(clip).some((t) => t > from - slack && t < to + slack),
    );
    if (lost)
      throw new Error(`${clip.name} has no picture from ${lost.join(" to ")} s for ${joint}`);
    return spans.map(([from, to]) => ({ joint, at, most_m, from: from - slack, to: to + slack }));
  });
}

export function gripFaults(rig, clip, grips = []) {
  const faults = [];
  for (const grip of grips) {
    const hand = rig.node(grip.joint);
    const on = grip.on ? rig.node(grip.on) : -1;
    if (hand < 0 || (grip.on && on < 0))
      throw new Error(`no joint ${grip.joint} or ${grip.on} for a grip`);
    let first = grip.at;
    let worst = { far: 0, at: 0 };
    for (const time of moments(clip)) {
      if (time < grip.from - 1e-4 || time > (grip.to ?? clip.length) + 1e-4) continue;
      const world = rig.world(rig.local(clip, time));
      const m = world[hand];
      let place = [m[12], m[13], m[14]];
      if (on >= 0) {
        const o = world[on];
        const d = sub(place, [o[12], o[13], o[14]]);
        place = [0, 4, 8].map((c) => dot(d, unit([o[c], o[c + 1], o[c + 2]])));
      }
      first ??= place;
      const far = size(sub(place, first));
      if (far > worst.far) worst = { far, at: time };
    }
    const most = grip.most_m ?? 0.01;
    if (worst.far > most)
      faults.push({
        kind: "grip",
        joint: grip.joint,
        much: 100 * worst.far,
        at: worst.at,
        text: `leaves its grip by ${round(100 * worst.far)} cm, most allowed ${round(100 * most)}`,
      });
  }
  return faults;
}

export function restsOf(rig, clip, names, tall) {
  const at = moments(clip);
  const worlds = at.map((t) => rig.world(rig.local(clip, t)));
  const out = [];
  for (const name of names) {
    const i = rig.node(name);
    if (i < 0) continue;
    const places = worlds.map((w) => [w[i][12], w[i][13], w[i][14]]);
    let from = 0;
    for (let k = 1; k <= at.length; k++) {
      if (k < at.length && size(sub(places[k], places[from])) < 0.01 * tall) continue;
      if (at[k - 1] - at[from] >= 0.12) out.push({ joint: name, from: at[from], to: at[k - 1] });
      from = k;
    }
  }
  return out;
}
