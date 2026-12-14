import assert from "node:assert/strict";
import { mkdtempSync, rmSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";

import { appendEvent, laneSummary, readLedger, renderPage } from "./page.mjs";

test("events append in order and an event without lane or kind is refused", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "gauntlet-page-"));
  try {
    const file = path.join(dir, "ledger.json");
    appendEvent(
      file,
      { lane: "roll", kind: "round", delta_pick: "new", bar_pick: "bar" },
      new Date("2026-12-13T10:00:00Z"),
    );
    appendEvent(
      file,
      { lane: "roll", kind: "ship", summary: "dust", sha_main: "abc" },
      new Date("2026-12-13T10:05:00Z"),
    );
    assert.throws(() => appendEvent(file, { kind: "round" }), /lane and kind/);
    const ledger = readLedger(file);
    assert.deepEqual(
      ledger.events.map((e) => e.kind),
      ["round", "ship"],
    );
    assert.equal(ledger.events[0].t, "2026-12-13T10:00:00.000Z");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a lane summary counts rounds, ships and bar wins", () => {
  const events = [
    { lane: "roll", kind: "round", bar_pick: "bar" },
    { lane: "roll", kind: "round", bar_pick: "ours" },
    { lane: "roll", kind: "ship" },
    { lane: "ui", kind: "round", bar_pick: "ours" },
  ];
  const s = laneSummary(events, "roll");
  assert.deepEqual([s.rounds, s.ships, s.barWins, s.status], [2, 1, 1, "looping"]);
});

test("the page escapes text the agents wrote", () => {
  const html = renderPage({
    lanes: [{ key: "roll", name: "Roll <b>", bar: "Bar & co" }],
    ledger: {
      events: [
        {
          t: "2026-12-13T10:00:00Z",
          lane: "roll",
          kind: "ship",
          summary: "<script>x</script>",
          sha_main: "abc",
        },
      ],
    },
    refsRoot: "/nope",
    baseRoot: "/nope",
    now: new Date("2026-12-13T10:00:00Z"),
  });
  assert.ok(html.includes("Roll &lt;b&gt;"));
  assert.ok(html.includes("Bar &amp; co"));
  assert.ok(!html.includes("<script>x</script>"));
});
