// What scripts/world2-tester.mjs reads out of a ride: its rows, events, log, picture brightness and sound.
import { renderErrors } from "./render-errors.mjs";

export const FPS = 60;
const LIMIT = {
  silenceS: 3,
  stopS: 3,
  pictureS: 0.5,
  silentDb: -50,
};
const TOLD_STOP_S = 2;
// The ball counts as stopped while it stays this close to one place.
const STOP_M = 2;
const DARK = 10;
const BRIGHT = 245;
const WARDEN_M = 60;
const HURT_S = 3;
const EMPTY_S = 5;
const WINDOW_S = 0.05;
const FULL = 32760;

export const CHECKS = {
  errors: "no script or shader errors",
  silence: `no silence over ${LIMIT.silenceS} s, silence is under ${LIMIT.silentDb} dBFS`,
  stops: `no dead stop over ${LIMIT.stopS} s, a stop is ${STOP_M} m around one place, time in a menu or on the pilot's own pole does not count`,
  picture: `no ${LIMIT.pictureS} s with a mean brightness under ${DARK} or over ${BRIGHT} of 255`,
};

export function readSound(wav) {
  let at = 12;
  let channels = 2;
  let rate = 44100;
  while (at + 8 <= wav.length) {
    const id = wav.toString("latin1", at, at + 4);
    const size = wav.readUInt32LE(at + 4);
    if (id === "fmt ") {
      channels = wav.readUInt16LE(at + 10);
      rate = wav.readUInt32LE(at + 12);
    }
    if (id === "data") {
      const end = Math.min(wav.length, at + 8 + size);
      const samples = new Int16Array(Math.floor((end - at - 8) / 2));
      for (let i = 0; i < samples.length; i++)
        samples[i] = wav.readInt16LE(at + 8 + i * 2);
      return { samples, channels, rate };
    }
    at += 8 + size + (size % 2);
  }
  throw new Error("no sound in the film");
}

function spans(flags, stepS, leastS) {
  const found = [];
  let from = -1;
  for (let i = 0; i <= flags.length; i++) {
    if (flags[i] && from < 0) from = i;
    if (!flags[i] && from >= 0) {
      if ((i - from) * stepS >= leastS)
        found.push({ from: from * stepS, to: i * stepS });
      from = -1;
    }
  }
  return found;
}

export function silences({ samples, channels, rate }, leastS = 0.5) {
  const step = Math.round(rate * WINDOW_S) * channels;
  const floor = (32768 * 10 ** (LIMIT.silentDb / 20)) ** 2;
  const flags = [];
  for (let at = 0; at + step <= samples.length; at += step) {
    let sum = 0;
    for (let i = at; i < at + step; i++) sum += samples[i] ** 2;
    flags.push(sum / step < floor);
  }
  return spans(flags, WINDOW_S, leastS);
}

// Three or more samples in a row at full scale on one channel. Runs closer than 0.1 s are one place.
export function clippedRuns({ samples, channels, rate }) {
  const places = [];
  for (let c = 0; c < channels; c++) {
    let run = 0;
    for (let i = c; i < samples.length; i += channels) {
      run = Math.abs(samples[i]) >= FULL ? run + 1 : 0;
      if (run === 3) places.push(i / channels / rate);
    }
  }
  const joined = [];
  for (const at of places.sort((a, b) => a - b)) {
    const last = joined.at(-1);
    if (last && at - last.end < 0.1) {
      last.end = at;
      last.count++;
    } else joined.push({ at, end: at, count: 1 });
  }
  return joined;
}

export function stops(rows, leastS = TOLD_STOP_S) {
  const found = [];
  let from = 0;
  for (let i = 1; i <= rows.length; i++) {
    const gone =
      i < rows.length &&
      Math.hypot(...rows[i].at.map((v, k) => v - rows[from].at[k])) > STOP_M;
    if (i < rows.length && !gone) continue;
    const seconds = (i - from) / FPS;
    if (seconds > leastS) {
      const held =
        rows.slice(from, i).filter((row) => row.held || row.mounted).length /
        FPS;
      found.push({
        from: from / FPS,
        seconds,
        place: rows[from].at,
        held,
        goal: rows[from].goal,
      });
    }
    from = i;
  }
  return found;
}

const part = (values, share) => {
  const sorted = [...values].sort((a, b) => a - b);
  return sorted[Math.min(sorted.length - 1, Math.floor(sorted.length * share))];
};

function tally(list, key) {
  const counts = {};
  for (const row of list) counts[row[key]] = (counts[row[key]] ?? 0) + 1;
  return counts;
}

// The second with the most hull lost, blows given and Warden pieces lost in the half second around it.
function hardestAt(rows, hurts, struck, broken) {
  const heat = new Float64Array(rows.length);
  const add = (list, weight) => {
    for (const row of list)
      for (
        let i = Math.round((row.at - 0.25) * FPS);
        i < (row.at + 0.25) * FPS;
        i++
      )
        if (i >= 0 && i < heat.length) heat[i] += weight(row);
  };
  add(hurts, (row) => 3 + row.hull / 5);
  add(struck, () => 1);
  add(broken, () => 20);
  for (let i = 0; i < heat.length; i++)
    heat[i] += rows[i].attacking * 0.5 + rows[i].near * 0.05;
  let best = 0;
  for (let i = 0; i < heat.length; i++) if (heat[i] > heat[best]) best = i;
  // The middle of the hottest stretch, not its first picture.
  let end = best;
  while (end + 1 < heat.length && heat[end + 1] === heat[best]) end++;
  return Math.floor((best + end) / 2) / FPS;
}

// A ride without a film has no light, no sound and no curve.
export function measure({
  rows,
  events,
  log,
  light = [],
  quiet = [],
  clipped = [],
  curve = [],
}) {
  const start = rows[0].f;
  const timed = events.map((event) => ({
    ...event,
    place: event.at,
    at: (event.f - start) / FPS,
  }));
  const inside = timed.filter((event) => event.at >= 0);
  const of = (kind) => inside.filter((event) => event.kind === kind);
  const first = (kind) => of(kind)[0]?.at ?? null;
  const when = (test) => {
    const i = rows.findIndex(test);
    return i < 0 ? null : i / FPS;
  };
  const share = (test) => rows.filter(test).length / FPS;
  const broken = [];
  for (let i = 1; i < rows.length; i++)
    if (rows[i].chunks >= 0 && rows[i].chunks < rows[i - 1].chunks)
      broken.push({ at: i / FPS, left: rows[i].chunks });
  const flags = {
    black: light.map((p) => p.mean < DARK),
    white: light.map((p) => p.mean > BRIGHT),
  };
  const seen = events.find((event) => event.kind === "ride") ?? {};
  const loud = curve.map(([, lufs]) => lufs);
  const engaged =
    first("warden_engaged") ??
    (events.some((e) => e.kind === "warden_engaged") ? 0 : null);
  const hurtAt = of("hurt").map((event) => event.at);
  // A threat is a machine near or attacking, the Warden within reach of its fight, or a blow in the last seconds.
  const safe = rows.map(
    (row, i) =>
      row.near === 0 &&
      row.attacking === 0 &&
      !(engaged !== null && i / FPS >= engaged && row.warden_m < WARDEN_M) &&
      !hurtAt.some((at) => i / FPS >= at && i / FPS < at + HURT_S),
  );
  const hurts = of("hurt");
  const struck = of("struck");
  const place = (at) =>
    rows[Math.min(rows.length - 1, Math.round(at * FPS))].at;
  return {
    seconds: rows.length / FPS,
    filmed: light.length > 0,
    empties: spans(safe, 1 / FPS, EMPTY_S).map((gap) => ({
      ...gap,
      places: [place(gap.from), place((gap.from + gap.to) / 2), place(gap.to)],
    })),
    hitsPerMinute: (hurts.length * 60 * FPS) / rows.length,
    map: seen.map,
    pilot: seen.pilot,
    heft: seen.heft,
    parts: seen.parts,
    hull: [
      rows[0].hp,
      Math.min(...rows.map((row) => row.hp)),
      rows.at(-1).hp,
      seen.hull,
    ],
    safe: safe.filter(Boolean).length / FPS,
    longestSafe: Math.max(
      0,
      ...spans(safe, 1 / FPS, 0).map((gap) => gap.to - gap.from),
    ),
    nobodyNear: share((row) => row.near === 0),
    nobodyAttacks: share((row) => row.attacking === 0),
    longestQuiet: Math.max(
      0,
      ...spans(
        rows.map((row) => row.attacking === 0),
        1 / FPS,
        0,
      ).map((s) => s.to - s.from),
    ),
    firstEnemy: when((row) => row.near > 0),
    firstAttack: when((row) => row.attacking > 0),
    mostNear: Math.max(...rows.map((row) => row.near)),
    hurts,
    hurtBy: tally(hurts, "by"),
    struck: struck.length,
    struckKinds: tally(struck, "who"),
    struckWarden: struck.filter((row) => row.warden).length,
    killed: of("killed").length,
    engaged,
    beaten: first("warden_broken"),
    died: first("died"),
    chunks: [
      rows[0].chunks,
      first("warden_broken") === null ? rows.at(-1).chunks : 0,
    ],
    broken,
    stops: stops(rows),
    speed: [
      part(
        rows.map((row) => row.speed),
        0.5,
      ),
      Math.max(...rows.map((row) => row.speed)),
    ],
    cpu: [
      part(
        rows.map((row) => row.cpu_ms),
        0.5,
      ),
      part(
        rows.map((row) => row.cpu_ms),
        0.99,
      ),
      Math.max(...rows.map((row) => row.cpu_ms)),
    ],
    longestAt:
      rows.reduce(
        (best, row, i) => (row.cpu_ms > rows[best].cpu_ms ? i : best),
        0,
      ) / FPS,
    wall: [
      part(
        rows.map((row) => row.wall_ms),
        0.99,
      ),
      Math.max(...rows.map((row) => row.wall_ms)),
    ],
    scriptErrors: log
      .split("\n")
      .filter((line) => /SCRIPT ERROR|Parse Error/.test(line)),
    shaderErrors: log
      .split("\n")
      .filter((line) => line.includes("SHADER ERROR")),
    renderErrors: renderErrors(log).errors,
    light: {
      low: Math.min(...light.map((p) => p.mean)),
      high: Math.max(...light.map((p) => p.mean)),
    },
    black: spans(flags.black, 1 / FPS, LIMIT.pictureS),
    white: spans(flags.white, 1 / FPS, LIMIT.pictureS),
    silences: quiet,
    clipped,
    lufs: loud.length
      ? {
          middle: part(loud, 0.5),
          top: Math.max(...loud),
          low: part(loud, 0.05),
        }
      : null,
    musicGone: spans(
      rows.map((row) => row.music_db < -60),
      1 / FPS,
      1,
    ),
    hardest: hardestAt(rows, hurts, struck, broken),
  };
}

const s = (value) => (value === null ? "never" : `${value.toFixed(1)} s`);
const named = (counts) =>
  Object.entries(counts)
    .sort((a, b) => b[1] - a[1])
    .map(([key, count]) => `${key} ${count}`)
    .join(", ") || "none";
const list = (found, words) =>
  found.length ? found.map(words).join("; ") : "none";
const span = (gap) => `${gap.from.toFixed(1)} to ${gap.to.toFixed(1)} s`;

export function table(ride) {
  const lost = ride.hurts.reduce((sum, row) => sum + row.hull, 0);
  const rows = [
    [
      "ride",
      `${s(ride.seconds)}, map ${ride.map}, pilot ${ride.pilot}, heft ${ride.heft}, ${ride.parts} parts`,
    ],
    [
      "hull",
      `${ride.hull[0]} at the start, lowest ${ride.hull[1]}, ${ride.hull[2]} at the end, full is ${ride.hull[3]}`,
    ],
    [
      "no threat at all",
      `${s(ride.safe)}, longest stretch ${s(ride.longestSafe)}`,
    ],
    [
      `empty stretches over ${EMPTY_S} s`,
      list(
        ride.empties,
        (gap) =>
          `${span(gap)} from ${gap.places.map((at) => `${at[0]},${at[2]}`).join(" by ")}`,
      ),
    ],
    ["no enemy within 40 m", s(ride.nobodyNear)],
    [
      "no crowd attack begun",
      `${s(ride.nobodyAttacks)}, longest stretch ${s(ride.longestQuiet)}`,
    ],
    [
      "first enemy within 40 m",
      `${s(ride.firstEnemy)}, first attack ${s(ride.firstAttack)}, most at once ${ride.mostNear}`,
    ],
    [
      "hits taken",
      `${ride.hurts.length}, ${ride.hitsPerMinute.toFixed(1)} a minute, hull lost ${lost.toFixed(0)}: ${named(ride.hurtBy)}`,
    ],
    [
      "hits given",
      `${ride.struck}, ${ride.struckWarden} on the Warden, ${ride.killed} machines broken: ${named(ride.struckKinds)}`,
    ],
    [
      "Warden",
      `engaged ${s(ride.engaged)}, pieces ${ride.chunks[0]} to ${ride.chunks[1]}, lost at ${list(ride.broken, (b) => s(b.at))}, beaten ${s(ride.beaten)}`,
    ],
    ["death", s(ride.died)],
    [
      `dead stops over ${TOLD_STOP_S} s`,
      list(
        ride.stops,
        (stop) =>
          `${stop.seconds.toFixed(1)} s from ${stop.from.toFixed(1)} s at ${stop.place.join(",")} (${stop.goal}${stop.held > 0.1 ? `, of it in a menu or on its own pole ${stop.held.toFixed(1)} s` : ""})`,
      ),
    ],
    ["ball speed", `middle ${ride.speed[0]} m/s, top ${ride.speed[1]} m/s`],
    [
      "frame time",
      `game's own work without the film writer and the bot: middle ${ride.cpu[0]} ms, p99 ${ride.cpu[1]} ms, longest ${ride.cpu[2]} ms at ${s(ride.longestAt)}; with the film writer p99 ${ride.wall[0]} ms, longest ${ride.wall[1]} ms. This machine only: never compare a Mac time with the Linux limits`,
    ],
    [
      "script errors",
      list([...new Set(ride.scriptErrors)], (line) => line.trim()),
    ],
    [
      "shader errors",
      list([...new Set(ride.shaderErrors)], (line) => line.trim()),
    ],
    [
      "other render errors",
      String(ride.renderErrors - ride.shaderErrors.length),
    ],
    [
      "picture brightness",
      `darkest ${ride.light.low.toFixed(0)}, brightest ${ride.light.high.toFixed(0)} of 255`,
    ],
    [
      "loudness",
      ride.lufs
        ? `middle ${ride.lufs.middle} LUFS, quiet end ${ride.lufs.low}, loudest ${ride.lufs.top}`
        : "none",
    ],
    ["silences over 0.5 s", list(ride.silences, span)],
    ["music bus silent over 1 s", list(ride.musicGone, span)],
    [
      "clipping",
      ride.clipped.length
        ? `${ride.clipped.length} places: ${ride.clipped
            .slice(0, 12)
            .map((run) => s(run.at))
            .join(", ")}`
        : "none",
    ],
    ["hardest moment", s(ride.hardest)],
  ];
  const film = [
    "music bus silent over 1 s",
    "picture brightness",
    "loudness",
    "silences over 0.5 s",
    "clipping",
  ];
  return rows
    .filter(([name]) => ride.filmed || !film.includes(name))
    .map(([name, value]) => `${name.padEnd(26)} ${value}`);
}

export function judge(ride) {
  const longest = (found) =>
    Math.max(0, ...found.map((gap) => gap.to - gap.from));
  const errors = ride.scriptErrors.length + ride.shaderErrors.length;
  const still = Math.max(
    0,
    ...ride.stops.map((stop) => stop.seconds - stop.held),
  );
  const lost = Math.max(longest(ride.black), longest(ride.white));
  const checks = [
    { id: "errors", ok: errors === 0, why: `${errors} lines` },
    {
      id: "silence",
      ok: longest(ride.silences) <= LIMIT.silenceS,
      why: `longest ${longest(ride.silences).toFixed(1)} s`,
    },
    {
      id: "stops",
      ok: still <= LIMIT.stopS,
      why: `longest ${still.toFixed(1)} s`,
    },
    {
      id: "picture",
      ok: lost === 0,
      why: lost
        ? `black or white for ${lost.toFixed(1)} s`
        : "never black or white",
    },
  ];
  return ride.filmed
    ? checks
    : checks.filter(({ id }) => id === "errors" || id === "stops");
}
