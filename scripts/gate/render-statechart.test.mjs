import assert from "node:assert/strict";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";

import { REPO_ROOT } from "../lib/cli.mjs";
import {
  ECONOMY_REWIND_MODEL,
  MD_REL,
  SVG_REL,
  renderAll,
  renderMermaid,
  syncStatecharts,
} from "./render-statechart.mjs";

test("renderAll produces deterministic Mermaid markdown and well-formed SVG covering every state and invariant", () => {
  const first = renderAll();
  const second = renderAll();
  assert.deepEqual(first, second);

  const mermaid = renderMermaid();
  assert.match(mermaid, /^stateDiagram-v2\n/);
  for (const st of ECONOMY_REWIND_MODEL.states) {
    assert.ok(mermaid.includes(`as ${st.id}`), `mermaid includes state ${st.id}`);
    assert.ok(first.svg.includes(`id="state-${st.id}"`), `svg includes state ${st.id}`);
  }
  for (const tr of ECONOMY_REWIND_MODEL.transitions) {
    assert.ok(mermaid.includes(`${tr.from} --> ${tr.to}:`), `mermaid includes ${tr.id}`);
    assert.ok(first.svg.includes(`id="edge-${tr.id}"`), `svg includes edge ${tr.id}`);
  }
  for (const inv of ECONOMY_REWIND_MODEL.invariants) {
    assert.ok(first.markdown.includes(`\`${inv.name}\``), `markdown names ${inv.name}`);
    assert.ok(first.svg.includes(inv.name), `svg names ${inv.name}`);
  }
  assert.match(first.svg, /^<svg xmlns="http:\/\/www\.w3\.org\/2000\/svg"/);
  assert.match(first.svg, /<\/svg>\n$/);
});

test("syncStatecharts writes cleanly, passes --check when fresh, and fails --check on drift", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-statechart-"));
  try {
    const missing = syncStatecharts({ root: tmp, check: true });
    assert.equal(missing.ok, false);
    assert.deepEqual(missing.stale, [MD_REL, SVG_REL]);

    const wrote = syncStatecharts({ root: tmp, check: false });
    assert.equal(wrote.ok, true);
    assert.deepEqual(wrote.written, [MD_REL, SVG_REL]);

    const fresh = syncStatecharts({ root: tmp, check: true });
    assert.equal(fresh.ok, true);
    assert.deepEqual(fresh.stale, []);

    writeFileSync(path.join(tmp, SVG_REL), "<svg>drifted</svg>\n", "utf8");
    const drifted = syncStatecharts({ root: tmp, check: true });
    assert.equal(drifted.ok, false);
    assert.deepEqual(drifted.stale, [SVG_REL]);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("committed economy-rewind statecharts in the repo match render-statechart.mjs", () => {
  const check = syncStatecharts({ root: REPO_ROOT, check: true });
  assert.equal(check.ok, true, `stale statecharts: ${check.stale.join(", ")}`);
});
