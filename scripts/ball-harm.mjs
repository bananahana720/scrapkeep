// quirk: Every place in the game that can hurt the ball, how a player sees it coming, and how long before. `node scripts/ball-harm.mjs` prints the list. Rule L81 turns red for a place that is missing here, has no sign, or shows it for less than `tellS` of scripts/challenge/fairness.json.
import { readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { dodges, dodgeTable } from "./dodge-clock.mjs";
import { stripGdLineComment } from "./sketch-lint-arch.mjs";
import { sketchSources } from "./source-names.mjs";

// quirk: the recorder of the bots' runs reads the same file. A boss's blow without a row there ends a run as "unknown".
export const FAIRNESS = JSON.parse(
  readFileSync(new URL("./challenge/fairness.json", import.meta.url), "utf8"),
);
const RUN = String.raw`\b_?run(?:_ref|_state)?`;
const HITS = [
  /\b(?:hit_player|counter_hit)\.emit(?:\(|\.)/,
  /\bemit_signal\(&?"(?:hit_player|counter_hit)"/,
  /(?<!func )\b(?:deal_big_hit|big_hit)(?:\(|\.)/,
  new RegExp(String.raw`${RUN}\.damage(?:\(|\.)`),
  /\.call(?:_deferred)?\(&?"(?:damage|big_hit|_on_player_hit)"/,
  /\bCallable\([\w.]+, &?"(?:damage|big_hit|_on_player_hit)"\)/,
  new RegExp(String.raw`${RUN}\.hp\s*(?:-=|=(?!=))`),
  new RegExp(String.raw`${RUN}\.set_max_hp\(.* - `),
];
// quirk: this only passes on a blow whose own place has its row.
const WIRES = /\b(?:hit_player|counter_hit)\.connect\(_/;
// quirk: no harm in these: the run keeps its own books, and a yard is no part of the game.
const ELSEWHERE = /^src\/dev\/|^src\/core\/run_state\.gd$/;

// quirk: A mark lies on the ground (docs/DESIGN.md), and the blow asks that same mark whether the ball is in it. `s` names the constant that says how long it fills: [file, NAME] when it stands in another file, several for the shortest of them. `pace` names how much faster than that its clock can run. `world` is the name the recorder of the runs knows it by, in `worldCauses`. The time is the one the code asks for. That a busy machine still shows all of it is for a test in the running game. `asks` is the function that puts the question, when it is not the one that strikes.
const mark = (s, more = {}) => ({ by: "mark", s, ...more });
// quirk: Another sign that a player sees for that long: `sign` says which.
const sign = (s, text, more = {}) => ({ by: "sign", s, sign: text, ...more });
// quirk: A slow drain the player sees on the health gauge. `per_s` is how much it takes in a second.
const drain = (per_s, text) => ({ by: "drain", per_s, sign: text });
// quirk: It cannot end a run, or the player pays it by choice: `why` says which, and `holds` is the code that makes sure.
const safe = (why, holds) => ({ by: "safe", why, holds });
// quirk: It only hands a blow on. Its callers stand here in its place.
const door = () => ({ by: "door" });

// quirk: one row for each function that hurts the ball, `file function`. `hits` when it does so in more than one line.
export const BALL_HARM = {
  "src/combat/ballast_heavy.gd _go_live": mark(["PRIMARY_WARN", "TUG_WARN"]),
  "src/combat/bola_thrower.gd _live": mark("warn_seconds"),
  "src/combat/boom_tender.gd _strike": mark("PRIMARY_WARN", { asks: "_live" }),
  "src/combat/boom_tender.gd _live_buoy": mark("BUOY_WARN"),
  "src/combat/burrower.gd _go_live": mark("WARN"),
  "src/combat/burrower.gd _live": mark("WALL_SKIM_WARN"),
  "src/combat/cable_crew.gd _jerk": mark(
    [["src/combat/counter.gd", "warn_seconds"]],
    {
      asks: "_bite",
    },
  ),
  "src/combat/chaser.gd _step_vault": mark("VAULT_WINDUP"),
  "src/combat/chaser.gd _check_hit": mark("WINDUP"),
  "src/combat/dispatcher.gd _go_live": mark(["WARN", "FLUSH_WARN"], {
    hits: 2,
  }),
  "src/combat/drill_crew.gd _go_live": mark("PRIMARY_WARN"),
  "src/combat/drill_crew.gd _jet_hit_check": mark("JET_WARN"),
  "src/combat/enemy.gd deal_big_hit": door(),
  "src/combat/enemy.gd _step_elite_attack": mark([
    ["src/combat/elite_affixes.gd", "warn_seconds"],
  ]),
  "src/combat/foreman.gd _complete_overtime": mark("OVERTIME_WARN"),
  "src/combat/gap_net.gd _live": sign(
    "SHOCK_WARN",
    "the net itself crackles before it is live",
  ),
  "src/combat/gap_net.gd _shock_below": mark(["PRIMARY_WARN", "SHOCK_WARN"]),
  "src/combat/hooker.gd _strike_whip": mark("WHIP_WARN"),
  "src/combat/jolt_layer.gd _live_whip": mark("WHIP_WARN"),
  "src/combat/kite_drone.gd _live": mark(["PRIMARY_WARN", "SWOOP_WARN"], {
    hits: 2,
  }),
  "src/combat/lamp_swarm.gd _live": mark(["PRIMARY_WARN", "BEAM_WARN"], {
    hits: 2,
  }),
  "src/combat/line_cutter.gd _live": mark("PRIMARY_WARN", { hits: 2 }),
  "src/combat/line_cutter.gd _live_boomerang": mark("BOOMERANG_WARN"),
  "src/combat/mag_trapper.gd _live": mark("REPULSE_WARN"),
  "src/combat/mind_hand.gd _go_live": mark("WARN"),
  "src/combat/miniboss.gd _land_slam": mark([
    ["src/combat/fight_phases.gd", "CUED_WARN"],
  ]),
  "src/combat/miniboss.gd _check_charge": mark([
    ["src/combat/fight_phases.gd", "CUED_WARN"],
  ]),
  "src/combat/netcaster.gd _live_drop": mark("DROP_WARN"),
  "src/combat/pit_jaw.gd _go_live": mark("SPIT_WARN"),
  "src/combat/pit_jaw.gd _snap": mark("PRIMARY_WARN", { asks: "_go_live" }),
  "src/combat/plated_brute.gd _go_live": mark(
    ["SLAM_WARN", ["src/combat/elite_affixes.gd", "warn_seconds"]],
    { hits: 2 },
  ),
  "src/combat/plated_brute.gd _live": mark("CHARGE_WARN"),
  "src/combat/pourer.gd _on_burned": sign(
    "WARN",
    "the lane it marked before it poured, then the slag glows where it burns",
  ),
  "src/combat/powder_car.gd _go_live": mark("WARN"),
  "src/combat/projectile.gd _physics_process": mark([
    ["src/combat/lobber.gd", "TELEGRAPH"],
    ["src/combat/lobber.gd", "CLUSTER_TELEGRAPH"],
  ]),
  "src/combat/prop_crew.gd _go_live": mark("JACK_WARN"),
  "src/combat/prop_crew.gd knock_prop": mark("ROOF_WARN", {
    asks: ["src/world/events/rubble_fall.gd", "_land"],
  }),
  "src/combat/ramp_flipper.gd _fling": mark(
    ["PRIMARY_WARN", "DOUBLE_SNAP_WARN"],
    {
      asks: "_go_live",
    },
  ),
  "src/combat/reactor_relic.gd _go_live": mark("CHARGE"),
  "src/combat/reactor_relic.gd _live": mark("CHARGE"),
  "src/combat/splitter_pod.gd _go_live": mark("FUSE"),
  "src/combat/swarm_remnant.gd _dive_check": mark([
    ["src/combat/swarm.gd", "LOCK_WARN"],
  ]),
  "src/combat/swatter.gd _step_sky_spank": mark("SKY_WARN"),
  "src/combat/tail_loader.gd _go_live": mark("WARN"),
  "src/combat/toller.gd _live": mark("WARN"),

  "src/combat/rogue.gd _land": mark(
    [["src/core/challenge_dials.gd", "TELL_FLOOR"]],
    {
      asks: "_strike",
    },
  ),
  "src/combat/warden.gd _step_slag": mark("SLAG_WARN", { asks: "_slag_burns" }),
  "src/combat/warden.gd _step_counter": mark([
    ["src/core/challenge_dials.gd", "TELL_FLOOR"],
  ]),
  "src/combat/warden.gd _pulse": mark("PULSE_TELEGRAPH"),
  "src/combat/warden_islands.gd _step_marks": mark([
    "PLUCK_WARN",
    ["src/combat/hung_load.gd", "WARN"],
  ]),
  "src/combat/warden_mind.gd strike_ground": mark("MARK_S"),
  "src/combat/pit_ore_fall.gd _land": mark("WARN"),
  "src/combat/caisson_rig.gd drop": mark("WARN"),
  "src/combat/caisson_rig.gd _erupt": mark("WARN"),
  "src/combat/warden_dam.gd _hurt": door(),
  "src/combat/warden_dam.gd step": sign(
    [["src/combat/dam_count.gd", "COUNT"]],
    "the lamps count the water down",
    { hits: 2, pace: ["src/combat/dam_count.gd", "ASKED_PACE"] },
  ),
  "src/combat/warden_dam.gd _pressure": sign(
    [["src/combat/dam_vent.gd", "WARNING"]],
    "the vent's own mark fills",
  ),
  "src/combat/warden_glaze.gd _blow": mark([
    ["src/combat/glaze_phrase.gd", "CROSS_WARN_S"],
    ["src/combat/glaze_phrase.gd", "TAIL_WARN_S"],
    ["src/combat/glaze_phrase.gd", "curl"],
    ["src/combat/glaze_phrase.gd", "thrown"],
    ["src/combat/glaze_phrase.gd", "breath"],
  ]),
  "src/combat/warden_flume.gd _hurt": door(),
  "src/combat/warden_flume.gd step": sign(
    [["src/combat/flume_swing.gd", "LAST_STRAND"]],
    "the line frays before it parts",
  ),
  "src/combat/warden_flume.gd _water": sign(
    [
      ["src/combat/flume_pressure.gd", "WARN"],
      ["src/combat/flume_pressure.gd", "RISE"],
    ],
    "the spot boils before it bursts, and the water is seen to rise",
    { hits: 2 },
  ),

  "src/boss/boss.gd _marked_hit": door(),
  "src/boss/boss.gd _step_crane": mark(
    [["src/boss/boss_rules.gd", "CRANE_WARN"]],
    {
      boss: ["crane"],
    },
  ),
  "src/boss/boss.gd _crate_hit": mark([["src/boss/crate_toss.gd", "WARN"]], {
    asks: "_step_hazards",
    boss: ["brindle_crate"],
  }),
  "src/boss/boss.gd _slag_hit": mark(
    [
      ["src/boss/boss_rules.gd", "SLAG_WARN"],
      ["src/boss/boss_rules.gd", "CUED_WARN"],
    ],
    {
      asks: "_step_hazards",
      boss: ["brindle_slag"],
    },
  ),
  "src/boss/boss.gd _charge_hit": mark(
    [
      ["src/boss/boss_rules.gd", "CHARGE_WARN"],
      ["src/boss/boss_rules.gd", "CUED_WARN"],
    ],
    {
      asks: "_run_charge",
      boss: ["brindle_charge"],
    },
  ),
  "src/boss/boss.gd _step_rush": sign(
    [["src/boss/boss_rules.gd", "RUSH_WARN"]],
    "the lane he will ride down fills first",
    { boss: ["brindle_charge"] },
  ),
  "src/boss/waking.gd _hurt": door(),
  "src/boss/waking.gd _catch": mark("FAIR_WARN", {
    boss: ["waking_bite", "waking_fall"],
  }),
  "src/boss/waking.gd _cue": sign(
    [["src/boss/waking_floors.gd", "BROOM_LEAD"]],
    "the strip it sweeps next is hatched ahead of it",
    { boss: ["waking_broom"] },
  ),
  "src/boss/mind.gd _step_attacks": mark(
    ["LOOSE_WARN", ["src/boss/mind_attacks.gd", "WARN_FLOOR"]],
    {
      boss: ["mind_lane", "mind_split_lane", "mind_rush", "mind_plate"],
    },
  ),
  "src/world/great_round.gd roll": sign(
    [["src/world/great_ball.gd", "SHADOW_S"]],
    "its shadow runs on before it, grit hops and it rumbles",
    { pace: ["src/world/great_round.gd", "FASTEST"], world: "great_ball" },
  ),
  "src/presentation/great_boss.gd enter_arena": sign(
    [["src/world/great_ball.gd", "SHADOW_S"]],
    "its shadow runs on before it",
    { world: "great_ball" },
  ),

  "src/combat/combat.gd _on_player_hit": door(),
  "src/combat/combat.gd _curse_bites": sign(
    [["src/combat/curse_ball.gd", "WARN_S"]],
    "red arrows on the ground run on before the dark ball, and it only hurts who rolls into its front",
    { world: "curse_ball" },
  ),
  "src/combat/combat.gd setup": sign(
    [["src/combat/silt_boil.gd", "WARN"]],
    "the ring where the ground boils up",
  ),
  "src/combat/combat.gd leader_throws": mark(
    [["src/combat/landing_book.gd", "warn"]],
    {
      asks: ["src/combat/projectile.gd", "_physics_process"],
    },
  ),
  "src/combat/combat.gd _wire_redline": sign(
    [["src/combat/redline.gd", "COOK_OFF_S"]],
    "the ball glows white and its kettle beats faster",
  ),
  "src/world/activities.gd _advance_hazards": sign(
    [["src/world/park/park_schema.gd", "LEAD_HAZARD_S"]],
    "the ring that stays safe lights up before the fog comes down",
  ),
  "src/world/contraptions.gd _apply_surge": mark("SURGE_MIN_WARN"),
  "src/world/sluice_valves.gd _apply_wash": mark("WARN_MIN_S"),
  "src/world/death_leavings.gd _marked_hit": sign(
    "FALL_WARN_S",
    "the ring where the wreck comes down",
  ),
  "src/world/events/perch_phrase.gd _step_strike": mark("WARN"),
  "src/world/events/strike_field.gd _miss": sign(
    [["src/world/events/carried_strike.gd", "FUSE_S"]],
    "the bolt the ball carries burns down on it",
  ),
  "src/world/world.gd _host_blasts": sign(
    [["src/world/pit_blast.gd", "MARK_S"]],
    "the lane of the loose rock fills before it comes down",
  ),
  "src/world/world.gd _on_neutral_player_hit": mark(
    [["src/world/neutral_works.gd", "SURGE_WARN_S"]],
    {
      asks: ["src/world/neutral_works.gd", "_discharge"],
    },
  ),
  "src/world/world.gd _set_crews_to_work": sign(
    [["src/world/great_ball.gd", "SHADOW_S"]],
    "its shadow runs on before it, and the signs at a road turn red",
    { world: "great_ball" },
  ),
  "src/world/world.gd _step_cut_governor": drain(
    "STALL_HP_PER_S",
    "only with the part that says so, and only while the ball stands",
  ),

  "src/combat/combat.gd crowd_nips": safe(
    "stops at a fifth of the health",
    /NIP_LEAVES/,
  ),
  "src/world/world.gd _step_cinder": safe(
    "leaves the last health",
    /cinder_heat\.step_at\(/,
  ),
  "src/build/consumables.gd fire_w50": safe(
    "the player's own price, never the last tenth",
    /maxf\(floor_hp,/,
  ),
  "src/combat/consumables_runtime.gd _fire_foreman_memo": safe(
    "the player's own price",
    /maxf\(1\.0,/,
  ),
  "src/world/hull_mark.gd stake": safe(
    "the player's own stake, with a floor",
    /trade_memory\[KEY\]/,
  ),
  "src/world/stake_devices.gd take": safe(
    "the player's own stake, refused when it is too dear",
    /can_take\(/,
  ),
  "src/world/trade_pockets.gd settle_overtime_contract": safe(
    "the player's own contract, with a floor",
    /- floor_hp\)/,
  ),
  "src/core/flow.gd _take_up": safe(
    "gives back the health of a saved run",
    /KEEP_HP_SHARE/,
  ),
  "src/game.gd _apply_player_run_options": safe(
    "sets the health at the start of a run",
    /run\.hp = run\.max_hp/,
  ),
};

// quirk: A drain is fair when the last of the health lasts as long as a warning must.
const LAST_HP = 10;

function functionsOf(text) {
  const out = new Map();
  let name = "";
  text.split("\n").forEach((raw, index) => {
    const code = stripGdLineComment(raw);
    name = /^(?:static\s+)?func\s+(\w+)/.exec(code)?.[1] ?? name;
    if (!out.has(name)) out.set(name, []);
    out.get(name).push({ code, line: index + 1 });
  });
  return out;
}

// quirk: What `NAME` is in this file: a constant, or every number a field of that name is set to, the smallest of them.
export function secondsOf(text, name) {
  const found = [
    ...text.matchAll(
      new RegExp(
        `^(?:const|\\s*var|\\s*)\\s*"?${name}"?\\s*(?::\\s*\\w+\\s*)?(?::=|=)\\s*(.+)$`,
        "gm",
      ),
    ),
  ]
    .map((match) => match[1].replace(/\s*#.*$/, ""))
    .concat(
      [...text.matchAll(new RegExp(`"${name}":\\s*([\\d.]+)`, "g"))].map(
        (match) => match[1],
      ),
    )
    .map((value) => valueOf(text, value))
    .filter((value) => !Number.isNaN(value));
  return found.length ? Math.min(...found) : NaN;
}

const TELL_FLOOR = /^ChallengeDials\.TELL_FLOOR$/;

function valueOf(text, value) {
  const sum = value.split("+").map((part) => {
    const term = part.trim();
    if (/^[\d.]+$/.test(term)) return Number(term);
    // quirk: the floor of every tell is checked against `tellS` in its own row.
    if (TELL_FLOOR.test(term)) return FAIRNESS.tellS;
    return /^[A-Z_]+$/.test(term) ? secondsOf(text, term) : NaN;
  });
  return sum.reduce((a, b) => a + b, 0);
}

export function ballHarm(rels, read, rows = BALL_HARM, fairness = FAIRNESS) {
  const findings = [];
  const list = [];
  const files = new Map();
  const has = new Set(rels);
  const textOf = (rel) => (has.has(rel) ? read(rel) : "");
  const functions = (rel) => {
    if (!files.has(rel)) files.set(rel, functionsOf(textOf(rel)));
    return files.get(rel);
  };
  const add = (rel, line, message) =>
    findings.push({ rule: "L81", rel, line, message });
  const doors = Object.entries(rows)
    .filter(([, row]) => row.by === "door")
    .map(([key]) => key.split(" "));
  const seen = new Set();
  const inBoss = (rel) => rel.startsWith("src/boss/");

  for (const rel of rels) {
    if (!rel.startsWith("src/") || !rel.endsWith(".gd") || ELSEWHERE.test(rel))
      continue;
    const text = read(rel);
    const own = doors
      .filter(([file]) => file === rel)
      .map(([, name]) => new RegExp(`(?<!func )(?<![\\w.])${name}(?:\\(|\\.)`));
    const hits = [...HITS, ...own];
    if (!hits.some((hit) => hit.test(text))) continue;
    for (const [name, lines] of functions(rel)) {
      const at = lines.filter(
        ({ code }) => !WIRES.test(code) && hits.some((hit) => hit.test(code)),
      );
      if (!at.length) continue;
      const key = `${rel} ${name}`;
      const row = rows[key];
      seen.add(key);
      if (!row) {
        add(
          rel,
          at[0].line,
          `${name} hurts the ball and no row of BALL_HARM in scripts/ball-harm.mjs says how a player sees it coming. Give it a mark that fills before the blow, then a row`,
        );
        continue;
      }
      if (row.by === "door") continue;
      if (at.length !== (row.hits ?? 1))
        add(
          rel,
          at.at(-1).line,
          `${name} hurts the ball in ${at.length} lines, its row in scripts/ball-harm.mjs says ${row.hits ?? 1}. Say how each is announced`,
        );
      check(rel, name, lines, at, row);
    }
  }
  for (const key of Object.keys(rows))
    if (!seen.has(key) && has.has(key.split(" ")[0]))
      add(
        key.split(" ")[0],
        1,
        `${key.split(" ")[1]} hurts the ball no more. Take its row out of scripts/ball-harm.mjs`,
      );
  return { findings, list };

  function check(rel, name, lines, at, row) {
    const body = lines.map(({ code }) => code).join("\n");
    const { line } = at[0];
    if (row.by === "safe") {
      if (!row.holds.test(body))
        add(
          rel,
          line,
          `${name} is down as harmless (${row.why}), but ${row.holds} is gone from it`,
        );
      list.push({ rel, name, line, seconds: null, how: row.why });
      return;
    }
    const named =
      row.by === "drain"
        ? LAST_HP / secondsOf(read(rel), row.per_s)
        : shortest(rel, row.s) /
          (row.pace ? secondsOf(textOf(row.pace[0]), row.pace[1]) : 1);
    // quirk: a plain number given to the mark counts as well, whatever the constant says.
    const plain = secondsOf(read(rel), "warn_seconds");
    const seconds = plain < named ? plain : named;
    if (!(seconds >= fairness.tellS))
      add(
        rel,
        line,
        `${name} is announced ${Number.isNaN(seconds) ? "for a time that is not to be found" : `${seconds} s`} before the blow. A player needs ${fairness.tellS} s`,
      );
    if (row.by === "mark") {
      const [file, asks] = Array.isArray(row.asks)
        ? row.asks
        : [rel, row.asks ?? name];
      const before =
        asks === name && file === rel
          ? lines.filter((one) => one.line <= at[0].line)
          : (functions(file).get(asks) ?? []);
      if (!before.some(({ code }) => /(?<!arena)\.contains\(/.test(code)))
        add(
          rel,
          line,
          `${name} hurts the ball without asking its mark first (\`contains\` in ${asks}). A ball outside the mark must be safe`,
        );
    }
    if (row.world && !fairness.worldCauses.includes(row.world))
      add(
        rel,
        line,
        `${name}: ${row.world} is not in worldCauses of scripts/challenge/fairness.json, so a run it ends reads "unknown"`,
      );
    if (inBoss(rel))
      for (const source of row.boss ?? [""])
        if (!fairness.bossAttacks[source])
          add(
            rel,
            line,
            `${name}: ${source || "this blow"} has no row in bossAttacks of scripts/challenge/fairness.json, so a run it ends reads "unknown"`,
          );
    list.push({
      rel,
      name,
      line,
      seconds,
      how: row.sign ?? "a mark on the ground",
    });
  }

  function shortest(rel, s) {
    const all = (Array.isArray(s) ? s : [s]).map((one) => {
      const [file, name] = Array.isArray(one) ? one : [rel, one];
      return secondsOf(textOf(file), name);
    });
    return Math.min(...all);
  }
}

// quirk: the line of the blow in its own file, for a finding about its clock.
const fits = (read) => {
  const { list, findings } = dodges(read, secondsOf, BALL_HARM);
  return {
    list,
    findings: findings.map(({ key, message }) => {
      const [rel, name] = key.split(" ");
      const line =
        1 +
        read(rel)
          .split("\n")
          .findIndex((one) => one.startsWith(`func ${name}(`));
      return {
        rule: "L81",
        rel,
        line: Math.max(1, line),
        message: `${name}: ${message}`,
      };
    }),
  };
};

export const lintBallHarm = (rels, read) => [
  ...ballHarm(rels, read).findings,
  // quirk: a part of the sources, as in a test of one rule, has no whole game to reckon with.
  ...(Object.keys(BALL_HARM).every((key) => rels.includes(key.split(" ")[0]))
    ? fits(read).findings
    : []),
];

if (
  process.argv[1] &&
  import.meta.url === pathToFileURL(process.argv[1]).href
) {
  const game = path.join(
    path.dirname(fileURLToPath(import.meta.url)),
    "../sketches/core-loop",
  );
  const read = (rel) => readFileSync(path.join(game, rel), "utf8");
  const { findings, list } = ballHarm(sketchSources(game), read);
  const clock = fits(read);
  findings.push(...clock.findings);
  for (const { rel, name, line, seconds, how } of list)
    console.log(
      `${seconds === null ? "  safe" : `${seconds.toFixed(2)} s`.padStart(6)}  ${rel}:${line} ${name}: ${how}`,
    );
  console.log(`\n${dodgeTable(clock.list)}\n`);
  for (const { rel, line, message } of findings)
    console.log(`L81 ${rel}:${line} ${message}`);
  console.log(
    `${list.length} places hurt the ball, ${findings.length} without a fair warning`,
  );
  process.exitCode = findings.length ? 1 : 0;
}
