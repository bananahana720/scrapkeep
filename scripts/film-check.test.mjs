import assert from "node:assert/strict";
import { test } from "node:test";
import { fresh, HIGH, pops, repeats, WIDE } from "./lib/film-pops.mjs";

const RATE = 30;

function film(count, paint) {
  return Array.from({ length: count }, (_, i) => {
    const grey = new Uint8Array(WIDE * HIGH);
    for (let y = 0; y < HIGH; y++)
      for (let x = 0; x < WIDE; x++) grey[y * WIDE + x] = paint(i, x, y);
    return { n: i, at: i / RATE, grey };
  });
}

const inside = (x, y, left, top, size) =>
  x >= left && x < left + size && y >= top && y < top + size;
const ground = (i, x, y) => 90 + 30 * Math.sin((x + y + i * 0.5) / 9);
const found = (paint, count = 40) => pops(fresh(film(count, paint)));

test("a piece that rolls along and one that fades out are calm", () => {
  const rolls = (i, x, y) => (inside(x, y, 20 + i, 40, 20) ? 200 : ground(i, x, y));
  const fades = (i, x, y) => {
    const left = Math.max(0, 1 - i / 25);
    const under = ground(i, x, y);
    return inside(x, y, 60, 40, 20) ? under + (200 - under) * left : under;
  };
  assert.deepEqual(found(rolls), []);
  assert.deepEqual(found(fades), []);
});

test("a piece that vanishes from one picture to the next is found, with its place", () => {
  const [pop, ...rest] = found((i, x, y) =>
    i < 20 && inside(x, y, 60, 40, 20) ? 200 : ground(i, x, y),
  );
  assert.deepEqual(rest, []);
  assert.equal(pop.kind, "pop");
  assert.equal(pop.at, 20 / RATE);
  assert.deepEqual(pop.box, [60 / WIDE, 40 / HIGH, 80 / WIDE, 60 / HIGH]);
});

test("a thing that is there for one picture is a blink", () => {
  const all = found((i, x, y) => (i === 20 && inside(x, y, 60, 40, 20) ? 200 : ground(i, x, y)));
  assert.ok(all.some((p) => p.kind === "blink" && p.at === 20 / RATE));
});

test("a view that turns fast is calm as a whole", () => {
  assert.deepEqual(
    found((i, x, y) => 120 + 60 * Math.sin((x + i * 7) / 11) + 30 * Math.sin(y / 7)),
    [],
  );
});

test("pictures drawn six times count once, so a vanished piece is still one pop", () => {
  const all = found((i, x, y) => {
    const drawn = Math.floor(i / 6);
    return drawn < 8 && inside(x, y, 60, 40, 20) ? 200 : ground(drawn, x, y);
  }, 96);
  assert.equal(all.length, 1);
  assert.equal(all[0].at, 48 / RATE);
});

test("a flame that plays the same second again says how long it is, a wandering one does not", () => {
  const flame = (turn) => (i, x, y) => 120 + 80 * Math.sin(x / 9 + turn(i)) * Math.sin(y / 9);
  assert.ok(
    Math.abs(
      repeats(
        film(
          75,
          flame((i) => (i / RATE) * 2 * Math.PI),
        ),
      ) - 1,
    ) < 0.05,
  );
  assert.equal(
    repeats(
      film(
        75,
        (i, x, y) => 120 + 60 * Math.sin(x / 9 + i * i * 0.004) + 40 * Math.sin(y / 7 - i * 0.05),
      ),
    ),
    null,
  );
});
