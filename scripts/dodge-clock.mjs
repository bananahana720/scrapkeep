// quirk: Is there time to get away? For every attack: the time from the last aim to the blow, against the time a ball needs from the worst spot in the mark. `node scripts/ball-harm.mjs` prints the list, and rule L81 turns red where there is not.
// quirk: The arrow at the ball shows one thing, the way to roll. So rolling along it has to be enough, from rest and at speed, with nothing else. Jumping and boosting are extra. An attack with another answer says which and what shows it.
export const REACT_S = 0.25;
const STEP_S = 1 / 240;
const TUNING = "src/movement/tuning.gd";
const FEEL = "data/tuning/movement.tres";
const MUSTER = "src/combat/pack_muster.gd";
const ROSTER = "src/combat/roster.gd";
const AFFIXES = "src/combat/elite_affixes.gd";
const GLAZE = "src/combat/glaze_phrase.gd";
const BOSS = "src/boss/boss_rules.gd";
const MIND = "src/boss/mind_attacks.gd";
const ARENA = "src/boss/arena.gd";
const WORKS = "src/boss/brindle_works.gd";
const WAKING = "src/boss/waking_floors.gd";
const DIALS = "src/core/challenge_dials.gd";
const COUNT = "src/boss/mind_beat.gd";
const NEUTRAL = "src/world/neutral_works.gd";

// quirk: `warn` is the time from the last aim to the blow, `out` the metres from the worst spot to the edge, `reach` how high it hurts.
const roll = (warn, out, reach, more = {}) => ({
  answer: "roll",
  warn,
  out,
  reach,
  ...more,
});
// quirk: `shown` says what tells the player so, `holds` is the code that makes it true.
const jump = (warn, reach, shown) => ({ answer: "jump", warn, reach, shown });
// quirk: it only strikes a ball slower than this share of cruise, wherever in the mark it is.
const pace = (warn, share, reach) => ({
  answer: "roll on",
  warn,
  pace: share,
  reach,
  shown: "the arrow",
});
// quirk: Brindle's empty mark slides after the ball for the head of its warning (boss_rules.gd aim_of). What is left counts.
const aimed = (m, warn) =>
  warn - Math.min(Math.max(warn - m("FAST_SEES", BOSS), 0), m("AIM_SECONDS", BOSS));
const half = ([from, to]) => (to - from) / 2;
const other = (answer, shown) => ({ answer, shown });

// quirk: the same keys as BALL_HARM, `file function`, and one row for each attack that strikes there. `m` reads a constant of that file, or of another one. `lead` is how much a pack leader of that kind grows its marks, `body` how near its middle a ball can come.
export const DODGES = {
  "src/combat/ballast_heavy.gd _go_live": ({ m, lead, body }) => ({
    slam: roll(m("PRIMARY_WARN"), m("SLAM_RADIUS") * lead() - body(1), m("SLAM_REACH")),
    tug: roll(m("TUG_WARN"), (m("TUG_WIDTH") / 2) * lead(), 3),
  }),
  "src/combat/bola_thrower.gd _live": ({ m, lead }) => ({
    bola: roll(m("warn_seconds") + m("FLIGHT"), m("RING_RADIUS") * lead(), m("RING_REACH")),
  }),
  "src/combat/boom_tender.gd _strike": ({ m, lead }) => ({
    boom: roll(m("PRIMARY_WARN"), (m("LANE_WIDTH") / 2) * lead("boom_tender"), 3.5),
  }),
  "src/combat/boom_tender.gd _live_buoy": ({ m, lead }) => ({
    buoy: roll(m("BUOY_WARN"), (m("BUOY_WIDTH") / 2) * lead("boom_tender"), 3.5),
  }),
  "src/combat/burrower.gd _go_live": ({ m, lead }) => ({
    burst: roll(m("WARN"), m("BURST_RADIUS") * lead(), 2),
  }),
  "src/combat/burrower.gd _live": ({ m, lead }) => ({
    "wall skim": roll(m("WALL_SKIM_WARN"), (m("WALL_SKIM_WIDTH") / 2) * lead(), 3),
  }),
  "src/combat/cable_crew.gd _jerk": ({ m, lead }) => ({
    tow: roll(m("warn_seconds", "src/combat/counter.gd"), (m("lane_width") / 2) * lead(), 3.5),
  }),
  "src/combat/chaser.gd _step_vault": ({ m, lead }) => ({
    vault: roll(
      m("VAULT_WINDUP") + m("VAULT_FLIGHT"),
      m("VAULT_RADIUS") * lead(),
      m("VAULT_REACH"),
    ),
  }),
  "src/combat/chaser.gd _check_hit": ({ m, lead, ball }) => ({
    // quirk: a ball faster than PATIENT_BELOW gets less, but an ordinary blow glances off it.
    lunge: roll(
      m("PATIENT_BELOW") >= ball.cruise ? m("PATIENT_WINDUP") : m("WINDUP"),
      (m("LUNGE_WIDTH") / 2) * lead(),
      3.5,
    ),
  }),
  "src/combat/dispatcher.gd _go_live": ({ m }) => ({
    drop: roll(m("SUCK") + m("FLIGHT"), m("DROP_RADIUS"), 3.5),
    flush: roll(m("FLUSH_SIREN") + m("FLUSH_FLIGHT"), m("FLUSH_RADIUS"), 3.5),
  }),
  "src/combat/drill_crew.gd _go_live": ({ m, lead }) => ({
    bore: roll(m("PRIMARY_WARN"), m("BORE_RADIUS") * lead(), 2),
  }),
  "src/combat/drill_crew.gd _jet_hit_check": ({ m, lead }) => ({
    jet: roll(m("JET_WARN"), (m("JET_WIDTH") / 2) * lead(), 3),
  }),
  "src/combat/enemy.gd _step_elite_attack": ({ tricks }) => tricks(() => 1, 0),
  "src/combat/foreman.gd _complete_overtime": ({ m, lead, body }) => ({
    overtime: roll(
      m("OVERTIME_WARN"),
      m("OVERTIME_RING_RADIUS") * lead("foreman") - body(1.2, "foreman"),
      m("OVERTIME_RING_REACH"),
    ),
  }),
  "src/combat/gap_net.gd _live": () => ({
    "live net": other("keep off it", "the net itself crackles"),
  }),
  "src/combat/gap_net.gd _shock_below": () => ({
    "shock under it": other("roll at cruise speed", "the net itself crackles"),
  }),
  "src/combat/hooker.gd _strike_whip": ({ m, body }) => ({
    whip: roll(
      m("WHIP_WARN"),
      fromWedge(m("WHIP_RADIUS"), m("WHIP_HALF_DEG"), body(1, "hooker")),
      m("WHIP_REACH"),
    ),
  }),
  "src/combat/jolt_layer.gd _live_whip": ({ m, lead }) => ({
    whip: roll(m("WHIP_WARN"), (m("WHIP_WIDTH") / 2) * lead(), m("WHIP_REACH")),
  }),
  "src/combat/kite_drone.gd _live": ({ m, lead }) => ({
    dive: roll(m("PRIMARY_WARN") + m("DIVE"), m("MARK_RADIUS") * lead(), m("MARK_REACH")),
    swoop: roll(m("SWOOP_WARN"), (m("SWOOP_WIDTH") / 2) * lead(), 4),
  }),
  "src/combat/lamp_swarm.gd _live": ({ m, lead }) => ({
    bloom: jump(m("PRIMARY_WARN"), m("BLOOM_REACH"), "a front that runs over the ground"),
    beam: roll(m("BEAM_WARN"), (m("BEAM_WIDTH") / 2) * lead("lamp_swarm"), 3),
  }),
  "src/combat/line_cutter.gd _live": ({ m, lead }) => ({
    disc: roll(m("PRIMARY_WARN") + m("FLIGHT"), m("RING_RADIUS") * lead(), m("RING_REACH")),
  }),
  "src/combat/line_cutter.gd _live_boomerang": ({ m, lead }) => ({
    boomerang: roll(m("BOOMERANG_WARN"), (m("BOOMERANG_WIDTH") / 2) * lead(), m("RING_REACH")),
  }),
  "src/combat/mag_trapper.gd _live": ({ m }) => ({
    // quirk: a ball in the cruise tier (speed_tier.gd) is not thrown back.
    repulse: pace(m("REPULSE_WARN"), 0.55, m("REPULSE_REACH")),
  }),
  "src/combat/mind_hand.gd _go_live": ({ m, lead }) => ({
    lane: roll(m("WARN"), (m("LANE_WIDTH") / 2) * lead(), 3.5),
  }),
  "src/combat/miniboss.gd _land_slam": ({ m }) => ({
    slam: roll(m("SLAM_CROUCH") * m("PHASE_TWO_WIND") + m("SLAM_LEAP"), m("SLAM_RADIUS"), 4),
  }),
  "src/combat/miniboss.gd _check_charge": ({ m }) => ({
    charge: roll(m("CUED_WARN", "src/combat/fight_phases.gd"), m("CHARGE_WIDTH") / 2, 4),
  }),
  "src/combat/netcaster.gd _live_drop": ({ m }) => ({
    "dropped net": roll(m("DROP_WARN"), m("FIELD_RADIUS"), m("DROP_HEIGHT")),
  }),
  "src/combat/pit_jaw.gd _go_live": ({ m, lead }) => ({
    spit: roll(m("SPIT_WARN"), m("SPIT_RADIUS") * lead(), 3),
  }),
  "src/combat/pit_jaw.gd _snap": ({ m, lead }) => ({
    snap: roll(m("PRIMARY_WARN"), m("JAW_RADIUS") * lead(), 2),
  }),
  "src/combat/plated_brute.gd _go_live": ({ m, lead, body, tricks }) => ({
    slam: roll(
      m("SLAM_WARN"),
      m("SLAM_RADIUS") * lead("plated_brute") - body(1, "plated_brute"),
      2.2,
    ),
    hurl: roll(m("SLAM_WARN"), m("HURL_RADIUS") * lead("plated_brute"), 3.5),
    ...tricks(lead, m("AFFIX_GROWN_WARN")),
  }),
  "src/combat/plated_brute.gd _live": ({ m, lead }) => ({
    charge: roll(m("CHARGE_WARN"), (m("CHARGE_WIDTH") / 2) * lead("plated_brute"), 2.6),
  }),
  "src/combat/pourer.gd _on_burned": ({ m, lead }) => ({
    slag: roll(m("WARN"), (m("WIDTH") / 2) * lead("pourer"), 1.55),
  }),
  "src/combat/powder_car.gd _go_live": ({ m, lead }) => ({
    blast: roll(m("WARN"), m("RADIUS") * lead("powder_car"), 3.5),
  }),
  "src/combat/projectile.gd _physics_process": ({ m }) => ({
    shell: roll(m("CLUSTER_FLIGHT", "src/combat/lobber.gd"), m("BLAST_RADIUS"), 3.5),
  }),
  "src/combat/prop_crew.gd _go_live": ({ m, lead, body }) => ({
    jack: roll(m("JACK_WARN"), m("JACK_RADIUS") * lead("prop_crew") - body(1, "prop_crew"), 2.5),
  }),
  "src/combat/prop_crew.gd knock_prop": ({ m, lead }) => ({
    roof: roll(
      m("ROOF_WARN"),
      m("ROOF_RADIUS") * lead("prop_crew") * m("WALL_RAM_RADIUS_MULT"),
      3.5,
    ),
  }),
  "src/combat/ramp_flipper.gd _fling": ({ m, lead }) => ({
    plate: roll(m("PRIMARY_WARN"), m("PLATE_RADIUS") * lead(), 2),
    "second snap": roll(m("DOUBLE_SNAP_WARN"), m("PLATE_RADIUS") * lead(), 2),
  }),
  "src/combat/reactor_relic.gd _go_live": ({ m }) => ({
    vent: roll(m("CHARGE"), m("VENT_RADIUS"), 3),
  }),
  "src/combat/reactor_relic.gd _live": ({ m }) => ({
    vent: roll(m("CHARGE"), m("VENT_RADIUS"), 3),
  }),
  "src/combat/splitter_pod.gd _go_live": ({ m }) => ({
    fuse: roll(m("FUSE"), m("BLAST_RADIUS") - m("BODY_RADIUS") - 1, 2.2),
  }),
  "src/combat/swarm_remnant.gd _dive_check": ({ m, lead }) => ({
    dive: roll(
      m("LOCK_WARN", "src/combat/swarm.gd"),
      (m("LANE_WIDTH", "src/combat/swarm.gd") / 2) * lead(),
      3.5,
    ),
  }),
  "src/combat/swatter.gd _step_sky_spank": ({ m }) => ({
    "sky spank": other("slam", `its band starts ${m("SKY_MIN_H")} m up`),
  }),
  "src/combat/tail_loader.gd _go_live": ({ m, lead, body }) => ({
    tail: roll(
      m("WARN"),
      fromWedge(m("FAN_RADIUS") * lead("tail_loader"), m("FAN_HALF_DEG"), body(1, "tail_loader")),
      m("FAN_REACH"),
    ),
  }),
  "src/combat/toller.gd _live": ({ m }) => ({
    toll: jump(m("WARN"), m("WAVE_REACH"), "a front that runs over the ground"),
  }),
  "src/combat/rogue.gd _land": ({ m, all }) => {
    // quirk: counted in beats: three quarters of the wind-up in its second phase, then the strike, at its own beat.
    const [wind, strike, radius] = all("whip");
    const beat = 60 / Math.max(...all("bpm"));
    return {
      "widest ring": roll(
        (wind * m("PHASE_TWO_WIND") + strike) * beat,
        radius * m("SCALE_MAX"),
        3.5,
      ),
    };
  },
  "src/combat/warden.gd _step_slag": ({ m }) => ({
    slag: roll(m("SLAG_WARN"), m("SLAG_WIDTH") / 2, 3.5),
  }),
  "src/combat/warden.gd _step_counter": ({ m, body, all }) => {
    const warn = Math.min(...all("warden.counter_telegraph_by_stage", DIALS));
    const grows = m("COUNTER_GROWS_M") * 2 + Math.max(...all("COUNTER_BONUS_M"));
    return {
      counter: roll(warn, m("CORE_RADIUS") - body(m("RADIUS"), null), 3.5),
      "counter, widest": roll(
        warn + m("COUNTER_WARN_PER_M") * grows,
        m("CORE_RADIUS") + grows - body(m("RADIUS"), null),
        3.5,
      ),
    };
  },
  "src/combat/warden.gd _pulse": ({ m, body }) => ({
    pulse: roll(m("PULSE_TELEGRAPH"), m("CORE_RADIUS") - body(m("RADIUS"), null), 3.5),
  }),
  "src/combat/warden_islands.gd _step_marks": ({ m }) => ({
    rope: roll(m("PLUCK_WARN"), m("PLUCK_WIDTH") / 2, 3.5),
    stone: roll(m("WARN", "src/combat/hung_load.gd"), m("BALLAST_RADIUS"), 4),
  }),
  "src/combat/warden_mind.gd strike_ground": ({ m }) => ({
    bolt: roll(m("MARK_S"), m("MARK_M"), 3),
  }),
  "src/combat/pit_ore_fall.gd _land": ({ m }) => ({
    ore: roll(m("WARN"), m("RADIUS"), 3.5),
  }),
  "src/combat/caisson_rig.gd drop": ({ m }) => ({
    roof: roll(m("WARN"), m("DANGER"), 2.1),
  }),
  "src/combat/caisson_rig.gd _erupt": ({ m }) => ({
    jet: roll(m("WARN"), m("DANGER"), 2.1),
  }),
  "src/combat/warden_dam.gd step": () => ({
    water: other("leave the lane, or ride it", "three lamps count it down for 2 s or longer"),
  }),
  "src/combat/warden_dam.gd _pressure": ({ m }) => ({
    vent: roll(
      m("WARNING", "src/combat/dam_vent.gd"),
      m("RADIUS", "src/combat/dam_vent.gd"),
      m("HEIGHT", "src/combat/dam_vent.gd"),
    ),
  }),
  "src/combat/warden_glaze.gd _blow": ({ m }) => {
    const fan = (turns, halfDeg) => {
      const reach = m("FAN_M", GLAZE);
      const spot = reach / (1 + Math.sin((halfDeg * Math.PI) / 180));
      return roll(
        turns + m("breath", GLAZE) + spot / m("FAN_MPS", GLAZE),
        fromWedge(reach, halfDeg, 0),
        m("FAN_UP_M"),
      );
    };
    return {
      // quirk: the fire takes its time to get to the worst spot, which lies far out. From the middle of the yard it is half a circle.
      fan: fan(m("turn", GLAZE), 45),
      "fan from the middle": fan(m("TURN_MIDDLE_S", GLAZE), 90),
      "second line": roll(m("CROSS_WARN_S", GLAZE), m("LANE_HALF_M", GLAZE), 6),
      tail: roll(m("TAIL_WARN_S", GLAZE), m("TAIL_M", GLAZE) - m("WHEEL_M", GLAZE) - 1, 3),
      roll: roll(m("curl", GLAZE), m("LANE_HALF_M", GLAZE), 6),
      landing: roll(m("thrown", GLAZE), m("LANDS_M", GLAZE), 3),
    };
  },
  "src/combat/warden_flume.gd step": () => ({
    line: other("keep off the line", "the line frays before it parts"),
  }),
  "src/combat/warden_flume.gd _water": ({ m }) => ({
    boil: roll(
      m("WARN", "src/combat/flume_pressure.gd"),
      m("RADIUS", "src/combat/flume_pressure.gd"),
      2.5,
    ),
  }),
  "src/boss/boss.gd _step_crane": ({ m, all }) => ({
    // quirk: the ball is in the middle of what the boom sweeps, and the boom starts at one end of it.
    crane: roll(
      aimed(m, m("CRANE_WARN", BOSS)) + m("CRANE_SWEEP", BOSS) / 2,
      half(all("CRANE_BAND", BOSS)),
      m("CRANE_REACH", BOSS),
    ),
  }),
  "src/boss/boss.gd _crate_hit": ({ m }) => ({
    crate: roll(
      aimed(m, m("WARN", "src/boss/crate_toss.gd")),
      m("RADIUS", "src/boss/crate_toss.gd"),
      3.4,
    ),
  }),
  "src/boss/boss.gd _slag_hit": ({ m, all }) => {
    const pours = aimed(m, m("SLAG_WARN", BOSS));
    const reach = m("SLAG_REACH", BOSS);
    return {
      "called-out ring": roll(m("CUED_WARN", BOSS), half(all("FURNACE_CLOSE_BAND", BOSS)), reach),
      // quirk: _slag_band begins it 3 m inside of RING_B, and the bank's mark ends 3 m under the rim.
      "outer ring": roll(pours, half([all("RING_B", ARENA)[0] - 3, m("FLOOR_R", ARENA)]), reach),
      bank: roll(
        pours,
        half([m("FLOOR_R", ARENA) - m("BANK_RUNOFF", WORKS), m("BANK_R", ARENA) - 3]),
        reach,
      ),
    };
  },
  "src/boss/boss.gd _charge_hit": ({ m, all }) => ({
    charge: roll(m("CUED_WARN", BOSS), all("HULL", "src/boss/requisition.gd")[0] / 2 + 1, 3.5),
  }),
  "src/boss/boss.gd _step_rush": ({ m }) => ({
    rush: roll(aimed(m, m("RUSH_WARN", BOSS)), m("RUSH_HALF_WIDTH", BOSS), m("RUSH_REACH", BOSS)),
  }),
  "src/boss/waking.gd _catch": ({ m }) => ({
    bite: roll(m("BITE_WARN", WAKING), m("BITE_REACH", WAKING), 3.5),
    teeth: roll(m("TEETH_WARN", WAKING), m("LANE_HALF", WAKING), 3.5),
    slab: roll(m("SLAB_WARN", WAKING), m("BITE_REACH", WAKING), 3.5),
    climb: roll(m("CLIMB_WARN", WAKING), m("CLIMB_REACH", WAKING), 3.5),
  }),
  "src/boss/waking.gd _cue": ({ m }) => ({
    // quirk: waking_floors.gd brush_hits lets a ball pass two metres up.
    broom: jump(m("BROOM_LEAD", WAKING), 3, "the arm itself, low over the floor"),
  }),
  "src/boss/mind.gd _step_attacks": ({ m, all }) => {
    // quirk: counted in beats of its fastest phase. The big hand follows the ball for the first of its counts.
    const count = (m("BEATS_PER_COUNT", COUNT) * 60) / Math.max(...all("TRACK_BPM", COUNT));
    const hand = m("HAND_HALF", MIND);
    const big = m("WIDER", "src/boss/big_blow.gd");
    return {
      hand: roll((m("BANG") - m("MARK")) * count, hand, 3.5),
      "big hand": roll((m("BANG") - m("BIG_MARK") - 1) * count, hand * big, 3.5),
      slap: roll((m("SLAP_LANDS") - m("BANG")) * count, m("SLAP_HALF", MIND), 3.5),
      clap: roll(m("CLAP_COUNTS") * count, m("CLAP_REACH", MIND) - m("TOWER_R") - 1, 3.5),
      "loose hand": roll(m("LOOSE_WARN"), m("SLAP_HALF", MIND), 3.5),
    };
  },
  "src/world/great_round.gd roll": () => ({
    "great ball": other("leave the road", "its shadow, hopping grit and a rumble for 2 s"),
  }),
  "src/presentation/great_boss.gd enter_arena": () => ({
    "great ball": other("leave the road", "its shadow"),
  }),
  "src/combat/combat.gd _curse_bites": () => ({
    "dark ball": other("keep out of its front", "arrows on the ground run before it"),
  }),
  "src/combat/combat.gd setup": ({ m }) => ({
    boil: roll(m("WARN", "src/combat/silt_boil.gd"), m("RADIUS", "src/combat/silt_boil.gd"), 3.5),
  }),
  "src/combat/combat.gd leader_throws": ({ m }) => ({
    throw: roll(
      m("warn", "src/combat/landing_book.gd"),
      m("BLAST_RADIUS", "src/combat/projectile.gd"),
      3.5,
    ),
  }),
  "src/combat/combat.gd _wire_redline": () => ({
    "cook off": other("use the heat", "the ball glows white"),
  }),
  "src/world/activities.gd _advance_hazards": () => ({
    fog: other("go to the lit ring", "the ring lights up first"),
  }),
  "src/world/contraptions.gd _apply_surge": ({ m }) => ({
    surge: roll(m("SURGE_WARN_S"), m("SURGE_DEFAULT_HALF_WIDTH"), m("SURGE_REACH")),
  }),
  "src/world/sluice_valves.gd _apply_wash": ({ m }) => ({
    wash: roll(m("WARN_S"), m("DEFAULT_HALF_WIDTH_M"), m("DEFAULT_REACH_M")),
  }),
  "src/world/death_leavings.gd _marked_hit": ({ m }) => ({
    wreck: roll(m("FALL_WARN_S"), m("FALL_RADIUS"), 3.5),
  }),
  "src/world/events/perch_phrase.gd _step_strike": ({ m }) => ({
    strike: roll(m("WARN"), m("RADIUS"), m("REACH")),
  }),
  "src/world/events/strike_field.gd _miss": () => ({
    "carried bolt": other("bring it to the rod", "the bolt burns down on the ball"),
  }),
  "src/world/world.gd _host_blasts": () => ({
    rockslide: other("leave the slope", "the lane fills before the rock comes"),
  }),
  "src/world/world.gd _on_neutral_player_hit": ({ m }) => ({
    "works surge": pace(
      m("SURGE_WARN_S", NEUTRAL),
      m("STALL_MAX_PER_CRUISE", NEUTRAL),
      m("SURGE_REACH", NEUTRAL),
    ),
  }),
  "src/world/world.gd _set_crews_to_work": () => ({
    "great ball": other("leave the road", "its shadow, and the signs at the road turn red"),
  }),
};

// quirk: what an elite adds to its machine. A ring that leans lies to one side of the ball and leaves the short way out open.
function tricksOf(text, size, perSize) {
  const out = {};
  for (const [, name, body] of text.matchAll(/^\t"(\w+)": \{([\s\S]*?)\},?$/gm)) {
    if (!body.includes('"warn_seconds"')) continue;
    const of = (field) => Number(new RegExp(`"${field}": ([\\d.]+)`).exec(body)?.[1] ?? NaN);
    const radius = of("radius") * (1 - (of("lean") || of("aside") || 0));
    out[name] = roll(
      of("warn_seconds") + (size - 1) * perSize,
      (Number.isNaN(radius) ? of("width") / 2 : radius) * size,
      of("reach"),
    );
  }
  // quirk: a trick that this does not know how to read is no proof.
  if (Object.keys(out).length !== [...text.matchAll(/"warn_seconds":/g)].length)
    out["a trick"] = roll(NaN, NaN, NaN);
  return out;
}

// quirk: every number that stands in the value of a constant or a row: a Vector, a list, or a table.
function numbersOf(text, name) {
  const key = name.replaceAll(".", "\\.");
  const found = text.matchAll(
    new RegExp(`^(?:const ${key}\\b[^=]*=|\\s*"${key}":|.*[{,]\\s*"${key}":)\\s*(.*)$`, "gm"),
  );
  return [...found].flatMap(([, value]) => {
    const own = /^[\w ]*[([{]/.test(value)
      ? /^[\w ]*([([{].*?[)\]}])/.exec(value)?.[1].replace(/"\w+":/g, "")
      : /^-?[\d.]+/.exec(value)?.[0];
    return [...(own ?? "").matchAll(/-?\d+(?:\.\d+)?/g)].map(Number);
  });
}

// quirk: the metres to the nearest edge from the worst spot in a wedge that points at the ball, no nearer its tip than `nearest`.
export function fromWedge(radius, halfDeg, nearest) {
  const side = Math.sin((Math.min(halfDeg, 90) * Math.PI) / 180);
  const at = Math.max(nearest, radius / (1 + side));
  return Math.min(at * side, radius - at);
}

export function ballOf(read) {
  const text = read(TUNING);
  const of = (name) => Number(new RegExp(`"${name}",.*"value": ([\\d.]+)`).exec(text)?.[1]);
  return {
    cruise: of("cruise"),
    push: of("drive_accel"),
    drag: of("rolling_resistance"),
    jump: of("jump_speed"),
    gravity: of("gravity"),
    boost: Number(/^boost_impulse = ([\d.]+)/m.exec(read(FEEL))?.[1]),
  };
}

// quirk: the seconds until the ball has rolled `metres` from `speed`, with the keys held that way.
export function rollS(ball, metres, speed = 0) {
  let v = speed;
  let at = 0;
  let t = 0;
  while (at < metres && t < 10) {
    v += (ball.push * Math.min(1, Math.max(0, 1 - v / ball.cruise)) - ball.drag) * STEP_S;
    at += Math.max(0, v) * STEP_S;
    t += STEP_S;
  }
  return t;
}

// quirk: a jump rises above `reach` after `up` seconds and stays there for `over`. Its middle stands a metre up at rest. Never, for what reaches too high.
export function jumpS(ball, reach) {
  const left = ball.jump ** 2 - 2 * ball.gravity * (reach - 1);
  if (left <= 0) return { up: Infinity, over: 0 };
  const top = Math.sqrt(left);
  return {
    up: (ball.jump - top) / ball.gravity,
    over: (2 * top) / ball.gravity,
  };
}

// quirk: how long each answer takes, with the time to react. From rest: the worst case. At speed an aimed mark lies where the ball will be, so turning out of it takes as long as from rest, and a boost leaves it ahead.
export function clock(ball, row) {
  if (row.pace !== undefined) {
    let v = 0;
    let t = 0;
    while (v < row.pace * ball.cruise) {
      v += (ball.push * (1 - v / ball.cruise) - ball.drag) * STEP_S;
      t += STEP_S;
    }
    return {
      roll: REACT_S + t,
      boost: REACT_S,
      jump: REACT_S + jumpS(ball, row.reach).up,
    };
  }
  const up = REACT_S + jumpS(ball, row.reach).up;
  if (row.out === undefined) return { roll: Infinity, boost: Infinity, jump: up };
  return {
    roll: REACT_S + rollS(ball, row.out),
    boost: REACT_S + rollS(ball, row.out, ball.boost),
    jump: up,
  };
}

export function dodges(read, secondsOf, harm, rows = DODGES) {
  const ball = ballOf(read);
  const list = [];
  const findings = [];
  const add = (key, message) => findings.push({ key, message });
  for (const [key, row] of Object.entries(harm))
    if ((row.by === "mark" || row.by === "sign") && !rows[key])
      add(key, "has no row in DODGES of scripts/dodge-clock.mjs. Say how the player gets away");
  for (const [key, attacks] of Object.entries(rows)) {
    if (!harm[key]) {
      add(key, "has a row in DODGES of scripts/dodge-clock.mjs, but hurts the ball no more");
      continue;
    }
    const file = key.split(" ")[0];
    const m = (name, from = file) => secondsOf(read(from), name);
    const all = (name, from = file) => numbersOf(read(from), name);
    // quirk: a kind that is named here has its own size. The rest share one.
    const size = (kind) =>
      kind === null
        ? 1
        : Number(
            new RegExp(`"${kind}": \\{.*"lead_size": ([\\d.]+)`).exec(read(ROSTER))?.[1] ??
              (kind === undefined ? m("LEAD_SIZE", MUSTER) : NaN),
          );
    const growth = m("MARK_GROWTH", "src/combat/enemy.gd");
    const lead = (kind) => 1 + (size(kind) - 1) * growth;
    const body = (radius, kind) => radius * size(kind) + 1;
    const tricks = (grows, perSize) => tricksOf(read(AFFIXES), grows("plated_brute"), perSize);
    for (const [name, row] of Object.entries(attacks({ m, all, ball, lead, body, tricks }))) {
      const times = row.warn === undefined ? null : clock(ball, row);
      list.push({ key, name, ...row, times });
      if (!row.answer || (row.answer !== "roll" && !row.shown))
        add(key, `${name}: nothing shows the answer "${row.answer}"`);
      if (!times) continue;
      // quirk: a size that is not to be found is no proof.
      if (![row.warn, row.reach, row.out ?? 0, row.pace ?? 0].every(Number.isFinite)) {
        add(key, `${name}: a number of its row in scripts/dodge-clock.mjs is not to be found`);
        continue;
      }
      const needs = row.answer === "jump" ? times.jump : times.roll;
      if (!(needs <= row.warn))
        add(
          key,
          `${name} strikes ${row.warn.toFixed(2)} s after its last aim. To ${row.answer} out of it takes ${needs.toFixed(2)} s with ${REACT_S} s to react (scripts/dodge-clock.mjs). Make the mark smaller or aim earlier`,
        );
    }
  }
  return { list, findings };
}

const shown = (t) => (Number.isFinite(t) ? t.toFixed(2) : "never");

export function dodgeTable(list) {
  const lines = ["  from last aim   roll  boost   jump   answer"];
  for (const { key, name, warn, times, answer, shown: by } of list)
    lines.push(
      `${times ? warn.toFixed(2).padStart(13) : "".padStart(13)} ${[times?.roll, times?.boost, times?.jump].map((t) => (times ? shown(t) : "").padStart(6)).join(" ")}   ${answer} (${by ?? "the arrow"})  ${key.split(" ")[0].split("/").at(-1)} ${name}`,
    );
  return lines.join("\n");
}
