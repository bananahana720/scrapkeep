#!/usr/bin/env node
import { readFileSync, statSync } from "node:fs";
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

// The healing rules as they are, and the ones asked about.
export const VARIANTS = [
  { name: "as played" },
  { name: "no slow mend in fights", stillInFights: true },
  { name: "mend after 8 s", delay: 8 / 5 },
  { name: "piece gives 8 %", piece: 8 / 15 },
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

/** Lowest health (share of full) in each place of one run, as it was played. */
export function lows(rows) {
  const places = {};
  const at = (place) => (places[place] ??= { low: 1, below: 0, deaths: 0 });
  for (const row of rows) {
    if (row.row === "s") {
      const share = row.hp / row.max;
      at(row.place).low = Math.min(at(row.place).low, share);
      if (share < 0.5) at(row.place).below += 1;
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
  const note = (place) => {
    const share = Math.max(0, hp) / max;
    const seen = (places[place] ??= { low: 1, deaths: 0 });
    seen.low = Math.min(seen.low, share);
  };
  const die = (place) => {
    (places[place] ??= { low: 0, deaths: 0 }).deaths += 1;
    places[place].low = 0;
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
        note(event.place);
        if (hp <= 0) die(event.place);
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
    note(second.place);
  }
  return places;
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

export function page(runs) {
  const played = runs.map(lows);
  const seen = PLACES.filter((p) => played.some((run) => run[p]));
  const won = runs.filter((rows) => rows.some((r) => r.row === "run_ended" && r.args?.[0])).length;
  const out = [`${runs.length} runs, ${won} won`, ""];
  out.push(
    table(
      ["place", "runs", "low % median", "low % worst", "deaths", "s below half (median)"],
      seen.map((place) => {
        const here = played.flatMap((run) => (run[place] ? [run[place]] : []));
        return [
          place,
          here.length,
          pct(median(here.map((p) => p.low))),
          pct(Math.min(...here.map((p) => p.low))),
          here.reduce((n, p) => n + p.deaths, 0),
          median(here.map((p) => p.below)),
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
          lost ? pct(a.lost / lost) : "0",
          Math.round(a.armoured),
          why
            ? `${why[0]} ${pct(why[1] / Object.values(a.missed).reduce((n, v) => n + v, 0))} %`
            : "",
        ];
      }),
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
  return out.join("\n");
}

export function load(target) {
  const file = statSync(target).isDirectory() ? path.join(target, "arc.ndjson") : target;
  return parseRows(readFileSync(file, "utf8"));
}

if (isMain(import.meta.url)) {
  const targets = process.argv.slice(2);
  if (!targets.length || targets[0].startsWith("--")) {
    console.error(usage);
    process.exitCode = 1;
  } else console.log(page(targets.map(load)));
}
