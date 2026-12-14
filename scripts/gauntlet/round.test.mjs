import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";

import { barPacks, decide, judgeBrief, nextRound, parseVerdict, pickBar } from "./round.mjs";

test("bar clips rotate by round so one shot cannot be tuned to", () => {
  const packs = ["/r/r1", "/r/r2", "/r/r3"];
  assert.deepEqual(
    [1, 2, 3, 4].map((n) => pickBar(packs, n)),
    ["/r/r1", "/r/r2", "/r/r3", "/r/r1"],
  );
  assert.throws(() => pickBar([], 1), /no bar packs/);
});

test("only finished bar packs count and rounds number upward", () => {
  const root = mkdtempSync(path.join(os.tmpdir(), "gauntlet-round-"));
  try {
    for (const d of ["r1", "r2", "_work"])
      mkdirSync(path.join(root, "refs", "roll", d), { recursive: true });
    writeFileSync(path.join(root, "refs", "roll", "r1", "strip.png"), "x");
    assert.deepEqual(barPacks("roll", root), [path.join(root, "refs", "roll", "r1")]);
    assert.equal(nextRound("roll", root), 1);
    mkdirSync(path.join(root, "rounds", "roll", "1"), { recursive: true });
    mkdirSync(path.join(root, "rounds", "roll", "2"), { recursive: true });
    assert.equal(nextRound("roll", root), 3);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("a verdict is read from the judge's last JSON and needs X or Y picks", () => {
  const v = parseVerdict(
    'Done.\n{"pack1":{"pick":"x","confidence":0.7,"gap":"g1"},"pack2":{"pick":"Y","gap":"g2"}}',
  );
  assert.equal(v.pack1.pick, "X");
  assert.throws(() => parseVerdict('{"pack1":{"pick":"tie"},"pack2":{"pick":"X"}}'), /pack1.pick/);
  assert.throws(() => parseVerdict("no json here"), /no JSON/);
});

test("unsealed picks decide ship and the bar result separately", () => {
  const keys = mkdtempSync(path.join(os.tmpdir(), "gauntlet-keys-"));
  try {
    writeFileSync(
      path.join(keys, "pack1.json"),
      JSON.stringify({ X: "b", Y: "a", a: "/new", b: "/bar" }),
    );
    writeFileSync(
      path.join(keys, "pack2.json"),
      JSON.stringify({ X: "a", Y: "b", a: "/new", b: "/old" }),
    );
    const meta = { lane: "roll", round: 1, keys };
    const won = decide({
      meta,
      verdict: { pack1: { pick: "X", gap: "bar is crisper" }, pack2: { pick: "X", gap: "" } },
    });
    assert.deepEqual([won.bar_pick, won.delta_pick, won.ship], ["bar", "new", true]);
    const lost = decide({ meta, verdict: { pack1: { pick: "Y" }, pack2: { pick: "Y" } } });
    assert.deepEqual([lost.bar_pick, lost.delta_pick, lost.ship], ["ours", "old", false]);
  } finally {
    rmSync(keys, { recursive: true, force: true });
  }
});

test("the judge brief names only the packs and the lane criteria", () => {
  const brief = judgeBrief({ lane: { judge: "sense of speed" }, roundDir: "/g/rounds/roll/4" });
  assert.ok(brief.includes("/g/rounds/roll/4/judge/pack1"));
  assert.ok(brief.includes("sense of speed"));
  assert.ok(
    !/keys|ours|bar|baseline|branch name/i.test(
      brief.replace("Do not look at git history, branches", ""),
    ),
  );
});
