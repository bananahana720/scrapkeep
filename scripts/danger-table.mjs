#!/usr/bin/env node
import { existsSync, readFileSync, statSync } from "node:fs";
import path from "node:path";
import { isMain } from "./lib/cli.mjs";

const usage = `Usage: node scripts/danger-table.mjs <run folder or arc.ndjson>...
One page from recorded runs (scripts/run-arc.mjs): lowest health per place, what each attack launched and landed,
what healed, what armour came back, and what lowest health would have been under other healing rules.`;

export const PLACES = [
  "Dam",
  "Flume",
  "Brindle",
  "Pit",
  "Sinkhole",
  "Waking",
  "Islands",
  "Crown",
  "Mind",
];
// A volley's marks are laid within this long of each other.
const VOLLEY_S = 0.7;
const RARELY = 0.2;
const STEP_S = 0.1;
// Seconds of fight further apart than this are two fights.
const FIGHT_GAP_S = 5;
// An armour gauge above this reads as full.
const ARMOUR_FULL = 0.95;

// The healing rules as they are, and the ones asked about.
export const VARIANTS = [
  { name: "as played" },
  { name: "no slow mend in fights", stillInFights: true },
  { name: "mend after 8 s", delay: 8 / 5 },
  { name: "piece gives 8 %", piece: 8 / 15 },
  { name: "piece gives half", piece: 0.5 },
  { name: "all three", stillInFights: true, delay: 8 / 5, piece: 8 / 15 },
];

export function parseRows(text) {
  return text
    .split("\n")
    .filter(Boolean)
    .flatMap((line) => {
      try {
        return [JSON.parse(line)];
      } catch {
        return []; // a run stopped from outside can cut its last line
      }
    });
}

const median = (values) => {
  const sorted = [...values].sort((a, b) => a - b);
  const mid = Math.floor(sorted.length / 2);
  return sorted.length % 2 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2;
};
const pct = (value) => `${Math.round(value * 100)}`;
const cogs = (here) => {
  const held = here.flatMap((p) => (p.cogs === undefined ? [] : [p.cogs]));
  return held.length ? [Math.round(median(held)), Math.max(...held)] : ["-", "-"];
};

/** Lowest health (share of full) in each place of one run, as it was played. */
export function lows(rows) {
  const places = {};
  const at = (place) => (places[place] ??= { low: 1, below: 0, deaths: 0 });
  for (const row of rows) {
    if (row.row === "s") {
      const share = row.hp / row.max;
      at(row.place).low = Math.min(at(row.place).low, share);
      if (share < 0.5) at(row.place).below += 1;
      // The last second in a place says what was never spent there.
      if (row.cogs !== undefined) at(row.place).cogs = row.cogs;
    } else if (row.row === "hit") {
      at(row.place).low = Math.min(at(row.place).low, row.hp / row.max);
    } else if (row.row === "died") {
      at(row.place).deaths += 1;
      at(row.place).low = 0;
    }
  }
  return places;
}

/**
 * Plays a run's recorded blows and healing back under other healing rules. The run itself
 * is not played again: the ball takes the same blows at the same moments.
 */
export function replay(rows, rule = {}) {
  const places = {};
  const events = rows
    .filter((r) => r.row === "hit" || r.row === "heal" || r.row === "stage_entered")
    .sort((a, b) => a.t - b.t);
  const seconds = rows.filter((r) => r.row === "s");
  if (!seconds.length) return places;
  let hp = seconds[0].hp;
  let now = seconds[0].t;
  let struck = -Infinity;
  let next = 0;
  let max = seconds[0].max;
  let retried = false;
  const note = (place, fight) => {
    const share = Math.max(0, hp) / max;
    const seen = (places[place] ??= { low: 1, deaths: 0 });
    seen.low = Math.min(seen.low, share);
    if (fight) seen.fightLow = Math.min(seen.fightLow ?? 1, share);
  };
  const die = (place, fight) => {
    (places[place] ??= { low: 0, deaths: 0 }).deaths += 1;
    places[place].low = 0;
    if (fight) places[place].fightLow = 0;
    // The game would have started the stage again; carry on from what was recorded.
    hp = max;
    struck = -Infinity;
  };
  for (const second of seconds) {
    const wait = second.wait * (rule.delay ?? 1);
    const rate = rule.stillInFights && second.fight ? 0 : second.mend * second.roll;
    const mend = (until) => {
      while (now < until - 1e-9) {
        const dt = Math.min(STEP_S, until - now);
        now += dt;
        if (now - struck > wait) hp = Math.min(max, hp + rate * dt);
      }
    };
    while (next < events.length && events[next].t <= second.t) {
      const event = events[next++];
      mend(event.t);
      if (event.row === "stage_entered") {
        if (event.args?.[1]) retried = true;
        continue;
      }
      if (event.row === "hit") {
        max = event.max;
        hp -= event.lost;
        struck = event.t;
        note(event.place, event.fight);
        if (hp <= 0) die(event.place, event.fight);
      } else if (event.cause === "death_save") {
        hp = Math.max(hp, event.offered);
      } else {
        hp = Math.min(max, hp + event.offered * (event.cause === "piece" ? (rule.piece ?? 1) : 1));
      }
    }
    mend(second.t);
    max = second.max;
    if (retried) {
      hp = second.hp;
      retried = false;
    }
    hp = Math.min(hp, max);
    note(second.place, second.fight);
  }
  return places;
}

/** Each Warden or boss fight of one run: what it took, what came back and how low it went. */
export function fights(rows) {
  const out = [];
  let fight;
  for (const second of rows.filter((r) => r.row === "s")) {
    if (!second.fight) continue;
    if (!fight || fight.place !== second.place || second.t - fight.end > FIGHT_GAP_S) {
      fight = { place: second.place, start: second.t - 1, end: second.t, seconds: [] };
      out.push(fight);
    }
    fight.end = second.t;
    fight.seconds.push(second);
  }
  return out.map(({ place, start, end, seconds }) => {
    const during = rows.filter((r) => r.t > start && r.t <= end);
    const hits = during.filter((r) => r.row === "hit");
    const heals = during.filter((r) => r.row === "heal");
    const back = {};
    for (const second of seconds) sum(second.armour_back, back);
    const from = {};
    for (const hit of hits) sum({ [hit.attack]: hit.lost + (hit.armoured ?? 0) }, from);
    const gauged = seconds.filter((s) => s.gauge !== undefined);
    const total = (list, key) => list.reduce((n, r) => n + (r[key] ?? 0), 0);
    return {
      place,
      from,
      seconds: seconds.length,
      lost: total(hits, "lost"),
      armourLost: total(hits, "armoured"),
      pieces: total(
        heals.filter((r) => r.cause === "piece"),
        "gained",
      ),
      otherHeal: total(
        heals.filter((r) => r.cause !== "piece"),
        "gained",
      ),
      overTime: total(seconds, "mended"),
      back,
      low: Math.min(...[...seconds, ...hits].map((r) => r.hp / r.max)),
      full: gauged.length
        ? gauged.filter((s) => s.gauge > ARMOUR_FULL).length / gauged.length
        : null,
    };
  });
}

// The bot gave up: its own words for it, and self_play's exit code for a stall.
const GAVE_UP = ["stalled", "boss_stalled", "fight_capped"];

/** How one run ended. A run that was stopped is unfinished, not a death. */
export function ending(rows) {
  const end = rows.findLast((r) => r.row === "end");
  const last = end ?? rows.findLast((r) => r.row === "s");
  const where = last ? `${last.place} at ${Math.round(last.t)} s` : "before the first second";
  if (rows.some((r) => r.row === "stopped")) return { how: "stopped: solid contact", where };
  if (end?.outcome === "won") return { how: "won", where };
  if (end?.outcome === "died" || end?.outcome === "lost") return { how: "health at zero", where };
  if (GAVE_UP.includes(end?.outcome) || end?.code === 3) return { how: "bot's time limit", where };
  return { how: end?.code === 0 ? "reached its goal" : "stopped", where };
}

const HOWS = ["automatic alone", "ball", "shot", "special or hook", "set off", "nothing recorded"];

/** How the machines of each place fell, in the park and in its Warden or boss fight apart. */
export function fallen(runs) {
  const found = new Map();
  const count = (place, part, fell) => {
    const key = `${place} ${part}`;
    if (!found.has(key))
      found.set(key, { place, part, machines: 0, scrap: 0, autoScrap: 0, how: {} });
    const row = found.get(key);
    row.machines += 1;
    row.scrap += fell.scrap;
    row.how[fell.how] = (row.how[fell.how] ?? 0) + 1;
    if (fell.how === "automatic alone") row.autoScrap += fell.scrap;
  };
  for (const fell of runs.flat().filter((r) => r.row === "fell")) {
    count(fell.place, fell.fight ? "fight" : "park", fell);
    count("all", fell.fight ? "fight" : "park", fell);
  }
  const order = [...PLACES, "all"];
  return [...found.values()].sort(
    (a, b) => order.indexOf(a.place) - order.indexOf(b.place) || b.part.localeCompare(a.part),
  );
}

/** Big hits and small ones apart, per place: what each was to cost, before and after the heat factor, and what it did. */
export function hitSizes(runs) {
  const found = new Map();
  for (const hit of runs.flat().filter((r) => r.row === "hit")) {
    const size = hit.big ? "big" : "small";
    const key = `${hit.place} ${size}`;
    if (!found.has(key))
      found.set(key, {
        place: hit.place,
        size,
        hits: 0,
        hot: 0,
        planned: 0,
        scaled: 0,
        lost: 0,
        armoured: 0,
      });
    const row = found.get(key);
    row.hits += 1;
    row.hot += hit.hot ? 1 : 0;
    for (const amount of ["planned", "scaled", "lost", "armoured"]) row[amount] += hit[amount] ?? 0;
  }
  return [...found.values()].sort(
    (a, b) => PLACES.indexOf(a.place) - PLACES.indexOf(b.place) || a.size.localeCompare(b.size),
  );
}

/** Which attack took how much in one place, per run, in at most `limit` rows. `weaving` says which runs wove. */
export function placeTable(runs, place, weaving = [], limit = 10) {
  const here = runs
    .map((rows, i) => ({ rows: rows.filter((r) => r.place === place), weave: Boolean(weaving[i]) }))
    .filter((run) => run.rows.some((r) => r.row === "s"));
  if (!here.length) return `${place}: no run has reached it`;
  const groups = [here.filter((r) => !r.weave), here.filter((r) => r.weave)];
  const hits = (group, names) =>
    group.flatMap((run) => run.rows.filter((r) => r.row === "hit" && names.has(r.attack)));
  const total = (list, key) => list.reduce((n, r) => n + r[key], 0);
  const all = attacks(here.map((r) => r.rows)).sort(
    (a, b) => b.lost - a.lost || b.armoured - a.armoured || b.launched - a.launched,
  );
  const lost = all.reduce((n, a) => n + a.lost, 0);
  const shown = all.slice(0, all.length > limit ? limit - 1 : limit).map((a) => [a]);
  if (all.length > shown.length) shown.push(all.slice(shown.length));
  const each = (value, n) => (value / n).toFixed(1);
  const lowest = here.map((run) => lows(run.rows)[place].low);
  return [
    `${place}: rests on ${here.length} runs (${groups[0].length} straight, ${groups[1].length} weaving); per run, * = Warden or boss attack`,
    `lowest health: median ${pct(median(lowest))} %, worst ${pct(Math.min(...lowest))} %`,
    table(
      [
        "attack",
        "health",
        "% of health lost",
        "armour",
        "blows",
        "launched",
        "lands %",
        "health, straight runs",
        "health, weaving runs",
      ],
      shown.map((list) => {
        const names = new Set(list.map((a) => a.name));
        const sum = (key) => list.reduce((n, a) => n + a[key], 0);
        return [
          list.length > 1 ? "all others" : `${list[0].boss ? "*" : " "}${list[0].name}`,
          each(sum("lost"), here.length),
          lost ? pct(sum("lost") / lost) : "0",
          each(sum("armoured"), here.length),
          each(sum("blows"), here.length),
          sum("launched") ? each(sum("launched"), here.length) : "-",
          sum("launched") ? pct(sum("landed") / sum("launched")) : "-",
          ...groups.map((g) => (g.length ? each(total(hits(g, names), "lost"), g.length) : "-")),
        ];
      }),
    ),
  ].join("\n");
}

/** Marks of one attack laid together count as one launch; it landed if any of them did. */
export function volleys(marks) {
  const out = [];
  const open = {};
  for (const mark of [...marks].sort((a, b) => a.t0 - b.t0)) {
    let volley = open[mark.id];
    if (!volley || mark.t0 - volley.last > VOLLEY_S) {
      volley = open[mark.id] = { id: mark.id, landed: false, marks: [], last: mark.t0 };
      out.push(volley);
    }
    volley.last = mark.t0;
    volley.marks.push(mark);
    volley.landed ||= mark.outcome === "landed";
  }
  return out;
}

export function attacks(runs) {
  const found = new Map();
  const at = (name) => {
    if (!found.has(name))
      found.set(name, {
        name,
        boss: false,
        aim: "",
        launched: 0,
        landed: 0,
        blows: 0,
        hot: 0,
        lost: 0,
        armoured: 0,
        missed: {},
        marks: [],
        places: new Set(),
      });
    return found.get(name);
  };
  for (const rows of runs) {
    for (const volley of volleys(rows.filter((r) => r.row === "mark"))) {
      const first = volley.marks[0];
      const attack = at(first.attack);
      attack.launched += 1;
      attack.landed += volley.landed ? 1 : 0;
      attack.boss ||= first.boss;
      attack.aim ||= first.aim;
      attack.places.add(first.place);
      attack.marks.push(...volley.marks);
      for (const mark of volley.landed ? [] : volley.marks)
        attack.missed[mark.outcome] = (attack.missed[mark.outcome] ?? 0) + 1;
    }
    for (const hit of rows.filter((r) => r.row === "hit")) {
      const attack = at(hit.attack);
      attack.blows += 1;
      attack.hot += hit.hot ? 1 : 0;
      attack.lost += hit.lost;
      attack.armoured += hit.armoured;
      attack.boss ||= hit.boss;
      attack.places.add(hit.place);
    }
  }
  return [...found.values()].sort((a, b) => b.lost - a.lost || b.launched - a.launched);
}

function table(head, body) {
  const widths = head.map((cell, i) =>
    Math.max(cell.length, ...body.map((row) => String(row[i]).length)),
  );
  const line = (row) =>
    row
      .map((cell, i) => (i ? String(cell).padStart(widths[i]) : String(cell).padEnd(widths[i])))
      .join("  ");
  return [line(head), ...body.map(line)].join("\n");
}

const sum = (object, into) => {
  for (const [key, value] of Object.entries(object ?? {})) into[key] = (into[key] ?? 0) + value;
};

// The two attacks that did the most to health and armour together, over all these fights.
function worstOf(here) {
  const from = {};
  for (const fight of here) sum(fight.from, from);
  const all = Object.values(from).reduce((n, v) => n + v, 0);
  return Object.entries(from)
    .sort((a, b) => b[1] - a[1])
    .slice(0, 2)
    .map(([name, value]) => `${name} ${pct(value / all)} %`)
    .join(", ");
}

export function page(runs) {
  const played = runs.map(lows);
  const seen = PLACES.filter((p) => played.some((run) => run[p]));
  const won = runs.filter((rows) => rows.some((r) => r.row === "run_ended" && r.args?.[0])).length;
  const out = [`${runs.length} runs, ${won} won`, ""];
  out.push(
    table(
      ["run", "ended", "where"],
      runs.map((rows, i) => {
        const { how, where } = ending(rows);
        return [i + 1, how, where];
      }),
    ),
    "",
  );
  out.push(
    table(
      [
        "place",
        "runs",
        "low % median",
        "low % worst",
        "deaths",
        "s below half (median)",
        "cogs unspent at its end (median)",
        "most",
      ],
      seen.map((place) => {
        const here = played.flatMap((run) => (run[place] ? [run[place]] : []));
        return [
          place,
          here.length,
          pct(median(here.map((p) => p.low))),
          pct(Math.min(...here.map((p) => p.low))),
          here.reduce((n, p) => n + p.deaths, 0),
          median(here.map((p) => p.below)),
          ...cogs(here),
        ];
      }),
    ),
  );

  const all = attacks(runs);
  const lost = all.reduce((n, a) => n + a.lost, 0);
  out.push(
    "",
    "Attacks (! = a Warden or boss attack that lands less than one launch in five)",
    table(
      [
        "attack",
        "launched",
        "landed",
        "lands %",
        "blows",
        "while hot",
        "% of health lost",
        "armour took",
        "missed mostly",
      ],
      all.map((a) => {
        const rarely = a.boss && a.launched > 0 && a.landed / a.launched < RARELY;
        const why = Object.entries(a.missed).sort((x, y) => y[1] - x[1])[0];
        return [
          `${rarely ? "! " : "  "}${a.name}`,
          a.launched || "-",
          a.launched ? a.landed : "-",
          a.launched ? pct(a.landed / a.launched) : "-",
          a.blows,
          a.hot,
          lost ? pct(a.lost / lost) : "0",
          Math.round(a.armoured),
          why
            ? `${why[0]} ${pct(why[1] / Object.values(a.missed).reduce((n, v) => n + v, 0))} %`
            : "",
        ];
      }),
    ),
  );

  const fell = fallen(runs);
  if (fell.length)
    out.push(
      "",
      "How machines fell (% of machines; automatic alone = nothing the player did had hit it in the 4 s before)",
      table(
        ["place", "in", "machines per run", ...HOWS, "% of their scrap by automatic alone"],
        fell.map((r) => [
          r.place,
          r.part,
          (r.machines / runs.length).toFixed(1),
          ...HOWS.map((how) => pct((r.how[how] ?? 0) / r.machines)),
          r.scrap ? pct(r.autoScrap / r.scrap) : "-",
        ]),
      ),
    );

  const sizes = hitSizes(runs);
  if (sizes.length)
    out.push(
      "",
      "Big and small hits (health points; per hit: planned before the heat factor, hot after it, then what health and armour lost)",
      table(
        ["place", "size", "hits per run", "% hot", "planned", "after heat", "health", "armour"],
        sizes.map((r) => [
          r.place,
          r.size,
          (r.hits / runs.length).toFixed(1),
          pct(r.hot / r.hits),
          (r.planned / r.hits).toFixed(1),
          (r.scaled / r.hits).toFixed(1),
          (r.lost / r.hits).toFixed(1),
          (r.armoured / r.hits).toFixed(1),
        ]),
      ),
    );

  const aimed = all.filter((a) => a.boss && a.marks.some((m) => m.strike?.edge !== undefined));
  if (aimed.length)
    out.push(
      "",
      "Where the Warden and boss marks lay at the strike (edge: metres from the ball to the mark, below 0 inside)",
      table(
        [
          "attack",
          "aim",
          "marks",
          "ball m/s at launch",
          "edge median",
          "inside",
          "behind",
          "ahead",
          "beside",
        ],
        aimed.map((a) => {
          const struck = a.marks.filter((m) => m.strike?.edge !== undefined);
          const side = (name) => struck.filter((m) => m.strike.side === name).length;
          return [
            a.name,
            a.aim || "?",
            struck.length,
            median(struck.map((m) => m.v0)).toFixed(0),
            median(struck.map((m) => m.strike.edge)).toFixed(1),
            side("on"),
            side("behind"),
            side("ahead"),
            side("beside"),
          ];
        }),
      ),
    );

  const fought = runs.flatMap(fights);
  const foughtIn = PLACES.filter((p) => fought.some((f) => f.place === p));
  if (foughtIn.length)
    out.push(
      "",
      "Warden and boss fights (median fight; health in points, armour in the health it would have saved)",
      table(
        [
          "place",
          "fights",
          "s",
          "health lost",
          "armour lost",
          "back: pieces",
          "over time",
          "other",
          "armour back: drops",
          "other",
          "low %",
          "low % worst",
          "armour > 95 % of the time",
          "most damage from",
        ],
        foughtIn.map((place) => {
          const here = fought.filter((f) => f.place === place);
          const mid = (of) => Math.round(median(here.map(of)));
          const gauged = here.filter((f) => f.full !== null);
          return [
            place,
            here.length,
            mid((f) => f.seconds),
            mid((f) => f.lost),
            mid((f) => f.armourLost),
            mid((f) => f.pieces),
            mid((f) => f.overTime),
            mid((f) => f.otherHeal),
            mid((f) => f.back.drops ?? 0),
            mid((f) =>
              Object.entries(f.back).reduce((n, [k, v]) => (k === "drops" ? n : n + v), 0),
            ),
            pct(median(here.map((f) => f.low))),
            pct(Math.min(...here.map((f) => f.low))),
            gauged.length ? `${pct(median(gauged.map((f) => f.full)))} %` : "-",
            worstOf(here),
          ];
        }),
      ),
    );

  const charges = {};
  for (const rows of runs)
    for (const row of rows) if (row.row === "charge") sum({ [row.what]: 1 }, charges);
  if (Object.keys(charges).length)
    out.push(
      "",
      "Carried charges, all runs together (bitten = a small machine took part of the fuse; eaten = the last of it)",
      table(
        ["what became of it", "times"],
        Object.entries(charges).sort((a, b) => b[1] - a[1]),
      ),
    );

  const healed = {};
  const armour = {};
  let healedAll = 0;
  for (const rows of runs)
    for (const row of rows) {
      if (row.row === "heal") sum({ [row.cause]: row.gained }, healed);
      if (row.row === "s") {
        if (row.mended)
          sum({ [row.fight ? "slow mend in fights" : "slow mend"]: row.mended }, healed);
        sum(row.armour_back, armour);
      }
    }
  for (const value of Object.values(healed)) healedAll += value;
  const lostAll = lost || 1;
  out.push(
    "",
    `Healing by cause, health per run (blows took ${Math.round(lost / runs.length)} per run)`,
    table(
      ["cause", "health", "% of healing", "% of what blows took"],
      Object.entries(healed)
        .sort((a, b) => b[1] - a[1])
        .map(([cause, value]) => [
          cause,
          Math.round(value / runs.length),
          pct(value / (healedAll || 1)),
          pct(value / lostAll),
        ]),
    ),
    "",
    "Armour that came back by cause, health per run",
    table(
      ["cause", "health"],
      Object.entries(armour)
        .sort((a, b) => b[1] - a[1])
        .map(([cause, value]) => [cause, Math.round(value / runs.length)]),
    ),
  );

  const replays = VARIANTS.map((rule) => runs.map((rows) => replay(rows, rule)));
  out.push(
    "",
    "What would have happened: lowest health %, median / worst (the same blows played back, not played again)",
    table(
      ["place", ...VARIANTS.map((v) => v.name)],
      seen.map((place) => [
        place,
        ...replays.map((byRun) => {
          const here = byRun.flatMap((run) => (run[place] ? [run[place]] : []));
          const deaths = here.reduce((n, p) => n + p.deaths, 0);
          return here.length
            ? `${pct(median(here.map((p) => p.low)))} / ${pct(Math.min(...here.map((p) => p.low)))}${deaths ? ` (${deaths}†)` : ""}`
            : "-";
        }),
      ]),
    ),
  );
  if (foughtIn.length)
    out.push(
      "",
      "CALCULATED, not played: lowest health % inside the fight, median / worst",
      table(
        ["place", ...VARIANTS.map((v) => v.name)],
        foughtIn.map((place) => [
          place,
          ...replays.map((byRun) => {
            const here = byRun.flatMap((run) =>
              run[place]?.fightLow === undefined ? [] : [run[place].fightLow],
            );
            return here.length ? `${pct(median(here))} / ${pct(Math.min(...here))}` : "-";
          }),
        ]),
      ),
    );
  return out.join("\n");
}

export function load(target) {
  const file = statSync(target).isDirectory() ? path.join(target, "arc.ndjson") : target;
  const rows = parseRows(readFileSync(file, "utf8"));
  const log = path.join(path.dirname(file), "play.log");
  if (existsSync(log) && readFileSync(log, "utf8").includes("Solid contact"))
    rows.push({ row: "stopped" });
  return rows;
}

if (isMain(import.meta.url)) {
  const place = process.argv.find((a) => a.startsWith("--place="))?.slice(8);
  const targets = process.argv.slice(2).filter((a) => !a.startsWith("--place="));
  if (!targets.length || targets[0].startsWith("--")) {
    console.error(usage);
    process.exitCode = 1;
  } else if (place)
    console.log(
      placeTable(
        targets.map(load),
        place,
        targets.map((t) =>
          path
            .resolve(t)
            .replace(/\/arc\.ndjson$/, "")
            .endsWith("-w"),
        ),
      ),
    );
  else console.log(page(targets.map(load)));
}
