import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { BALL_HARM, secondsOf } from "./ball-harm.mjs";
import { DODGES, ballOf, dodges, fromWedge, jumpS, rollS } from "./dodge-clock.mjs";

const GAME = new URL("../sketches/core-loop/", import.meta.url);
const files = new Map();
const read = (rel) => {
  if (!files.has(rel)) files.set(rel, readFileSync(new URL(rel, GAME), "utf8"));
  return files.get(rel);
};
// quirk: the real game with one line put back. A line that is no longer there fails here, so no case passes by chance.
const withOld = (rel, now, old) => {
  const text = read(rel);
  assert.match(text, now, `${rel} has no ${now}`);
  return (file) => (file === rel ? text.replace(now, old) : read(file));
};
const red = (from, harm = BALL_HARM, rows = DODGES) =>
  dodges(from, secondsOf, harm, rows).findings.map(({ key, message }) => `${key} ${message}`);

test("the real game leaves time to get away from every attack", () => {
  assert.deepEqual(red(read), []);
});

test("an old value turns its own attack red, and no other", () => {
  const warden = "src/combat/warden.gd";
  const hooker = "src/combat/hooker.gd";
  for (const [rel, now, old, attack] of [
    [
      "src/combat/warden_islands.gd",
      /^const PLUCK_WIDTH := .*$/m,
      "const PLUCK_WIDTH := 13.0",
      /_step_marks rope strikes/,
    ],
    [
      hooker,
      /^const WHIP_RADIUS := .*$/m,
      "const WHIP_RADIUS := 14.0",
      /_strike_whip whip strikes/,
    ],
    [
      hooker,
      /^const WHIP_HALF_DEG := .*$/m,
      "const WHIP_HALF_DEG := 75.0",
      /_strike_whip whip strikes/,
    ],
    [
      warden,
      /^const COUNTER_WARN_PER_M := .*$/m,
      "const COUNTER_WARN_PER_M := 0.0",
      /_step_counter counter, widest strikes/,
    ],
  ]) {
    const found = red(withOld(rel, now, old));
    assert.equal(found.length, 1, `${old}: ${found.join("\n")}`);
    assert.match(found[0], attack);
  }
});

// quirk: each of these once stood in a row as a typed number, so the game could change and the check stay green.
test("a number that the game changes reaches its row", () => {
  const roguePath = "src/combat/rogue.gd";
  const affixes = "src/combat/elite_affixes.gd";
  for (const [rel, now, old] of [
    [roguePath, /("whip": \{.*"radius": )9\.0/, "$118.0"],
    [roguePath, /"bpm": 150\.0/, '"bpm": 220.0'],
    ["src/boss/boss_rules.gd", /^const CRANE_BAND := .*$/m, "const CRANE_BAND := Vector2(3, 40)"],
    ["src/boss/boss_rules.gd", /^const CRANE_SWEEP := .*$/m, "const CRANE_SWEEP := 0.4"],
    [
      "src/boss/boss_rules.gd",
      /^const FURNACE_CLOSE_BAND := .*$/m,
      "const FURNACE_CLOSE_BAND := Vector2(5.5, 30.0)",
    ],
    // quirk: fair in the whole warning, unfair in what the aim leaves of it.
    ["src/boss/crate_toss.gd", /^const RADIUS := .*$/m, "const RADIUS := 7.5"],
    ["src/boss/boss_rules.gd", /^const SLAG_WARN := .*$/m, "const SLAG_WARN := 1.5"],
    ["src/boss/waking_floors.gd", /^const BROOM_LEAD := .*$/m, "const BROOM_LEAD := 0.4"],
    ["src/boss/requisition.gd", /^const HULL := .*$/m, "const HULL := Vector3(19.0, 5.0, 14.0)"],
    ["src/boss/mind_attacks.gd", /^const HAND_HALF := .*$/m, "const HAND_HALF := 9.0"],
    ["src/boss/mind_attacks.gd", /^const CLAP_REACH := .*$/m, "const CLAP_REACH := 14.0"],
    [
      "src/boss/mind_beat.gd",
      /^const TRACK_BPM := .*$/m,
      "const TRACK_BPM := [150.0, 160.0, 340.0]",
    ],
    ["src/combat/warden.gd", /"meltdown": 2\.0/, '"meltdown": 25.0'],
    ["src/core/challenge_dials.gd", /("warden\.counter_telegraph_by_stage": \[)0\.8/, "$10.6"],
    ["src/combat/roster.gd", /("plated_brute": \{.*)"lead_size"/, '$1"size_gone"'],
    [affixes, /"warn_seconds": 0\.8,/, '"warn_seconds": SOON,'],
    [affixes, /^\t"rail": \{/m, "\trail = {"],
  ])
    assert.notDeepEqual(red(withOld(rel, now, old)), [], `${rel} ${old}`);
});

test("a place that hurts without a row, and a row without a place, turn red", () => {
  const key = "src/combat/hooker.gd _strike_whip";
  const { [key]: _row, ...rows } = DODGES;
  assert.deepEqual(
    red(read, BALL_HARM, rows).map((one) => one.startsWith(`${key} has no row in DODGES`)),
    [true],
  );
  const { [key]: _harm, ...harm } = BALL_HARM;
  assert.deepEqual(
    red(read, harm).map((one) => one.startsWith(`${key} has a row in DODGES`)),
    [true],
  );
});

test("a constant that is gone turns red, be it a time or a size", () => {
  for (const [rel, name] of [
    ["src/combat/hooker.gd", "WHIP_WARN"],
    ["src/combat/warden_islands.gd", "PLUCK_WIDTH"],
  ]) {
    const gone = withOld(rel, new RegExp(`^const ${name} :=.*$`, "m"), "");
    assert.equal(red(gone).length, 1, name);
  }
});

// quirk: dv/dt = a - b v on level ground (ball_rules.gd drive_head and resistance), solved on paper.
function rolledM(ball, t, from) {
  const a = ball.push - ball.drag;
  const b = ball.push / ball.cruise;
  return (a / b) * t + ((from - a / b) * (1 - Math.exp(-b * t))) / b;
}

test("the time to roll out agrees with the closed form", () => {
  const ball = ballOf(read);
  for (const value of Object.values(ball)) assert.ok(value > 0);
  for (const speed of [0, ball.boost])
    for (const metres of [0.5, 1.4, 3, 5.5, 8, 12]) {
      let low = 0;
      let high = 10;
      while (high - low > 1e-6) {
        const middle = (low + high) / 2;
        if (rolledM(ball, middle, speed) < metres) low = middle;
        else high = middle;
      }
      const reckoned = rollS(ball, metres, speed);
      assert.ok(
        Math.abs(reckoned - low) < 0.03,
        `${metres} m from ${speed} m/s: ${reckoned}, not ${low}`,
      );
    }
});

test("the time in the air agrees with a jump taken in small steps", () => {
  const ball = ballOf(read);
  for (const reach of [1.5, 2, 3, 3.5, 4]) {
    const dt = 1e-4;
    let [y, v, t, up, down] = [1, ball.jump, 0, NaN, NaN];
    while (y >= 1) {
      v -= ball.gravity * dt;
      y += v * dt;
      t += dt;
      if (y > reach) {
        if (Number.isNaN(up)) up = t;
        down = t;
      }
    }
    const reckoned = jumpS(ball, reach);
    assert.ok(Math.abs(reckoned.up - up) < 0.03, `up over ${reach} m`);
    assert.ok(Math.abs(reckoned.over - (down - up)) < 0.03, `over ${reach} m`);
  }
  assert.equal(jumpS(ball, 1 + ball.jump ** 2 / (2 * ball.gravity) + 0.01).up, Infinity);
});

// quirk: metres from a point of the wedge to its rim or to the nearer of its two straight edges.
function toEdge(r, turn, radius, half) {
  const off = half - Math.abs(turn);
  return Math.min(radius - r, off < Math.PI / 2 ? r * Math.sin(off) : r);
}

test("the worst spot in a wedge is the one that sampling finds", () => {
  for (const [radius, deg, nearest] of [
    [10, 55, 2.6],
    [14, 75, 2.6],
    [12.9, 21, 2.35],
    [10, 30, 9],
    [8, 90, 1],
    [8, 120, 1],
  ]) {
    const half = (deg * Math.PI) / 180;
    let worst = 0;
    for (let i = 0; i <= 400; i++)
      for (let j = -50; j <= 50; j++) {
        const r = nearest + ((radius - nearest) * i) / 400;
        worst = Math.max(worst, toEdge(r, (half * j) / 50, radius, half));
      }
    assert.ok(Math.abs(fromWedge(radius, deg, nearest) - worst) < 0.03, `${radius} m, ${deg}`);
  }
});
