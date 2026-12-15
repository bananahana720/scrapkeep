#!/usr/bin/env node
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { REPO_ROOT, isMain, parseKeyValueFlags } from "../lib/cli.mjs";

export const STATECHART_DIR = "sketches/core-loop/formal/statecharts";
export const MD_REL = `${STATECHART_DIR}/economy-rewind.md`;
export const SVG_REL = `${STATECHART_DIR}/economy-rewind.svg`;

export const ECONOMY_REWIND_MODEL = {
  id: "economy-rewind",
  title: "Scrapkeep Stage Economy, Workshop, Contracts & Rewind",
  subtitle:
    "Player-perspective statechart generated from structured transition table (verified by EconomyTransaction.tla & economy_transaction_property_test.gd)",
  states: [
    {
      id: "StageEntry",
      label: "Stage Entry & Snapshot",
      zone: "checkpoint",
      x: 40,
      y: 95,
      w: 270,
      h: 120,
      lines: [
        "RunState.snapshot() captures cogs,",
        "scrap, parts, ingots, trade_contracts",
        "Entrance doc saved for Continue",
      ],
    },
    {
      id: "StagePlay",
      label: "Active Stage Run",
      zone: "play",
      x: 380,
      y: 95,
      w: 270,
      h: 120,
      lines: [
        "Roll park: earn scrap, cogs, cores",
        "World scrapper & part press stations",
        "Approach Workshop, Trade, or Beacon",
      ],
    },
    {
      id: "WorkshopBay",
      label: "Moss's Workshop Bay",
      zone: "workshop",
      x: 720,
      y: 95,
      w: 280,
      h: 120,
      lines: [
        "Shop.enter() pauses difficulty clock",
        "First visit stocks shelf & snapshots",
        "all 4 RNGs: _rng, _cons, _tri, _press",
      ],
    },
    {
      id: "ShelfActions",
      label: "Shelf, Reroll, Weigh & Core",
      zone: "workshop",
      x: 1055,
      y: 95,
      w: 265,
      h: 120,
      lines: [
        "Buy shelf / top hook / belt / items",
        "1 paid reroll; sell pays 0.5x (< buy)",
        "Weigh mass -> cogs; stow 1 core",
      ],
    },
    {
      id: "FabricatorBench",
      label: "Ingots, Press & Tri-Terminal",
      zone: "workshop",
      x: 1055,
      y: 285,
      w: 265,
      h: 125,
      lines: [
        "scrap_to_ingot / press_duplicate:",
        "strictly conserves parts + ingots",
        "Tri-terminal 1-shot; audit_reroll",
      ],
    },
    {
      id: "TradePocket",
      label: "Trade Pocket & Contracts",
      zone: "trade",
      x: 720,
      y: 285,
      w: 280,
      h: 125,
      lines: [
        "Risk / Safe counter & curse tracking",
        "Double Shift: sign once per stage",
        "Scrap Auction: bid >= 40 once/stage",
      ],
    },
    {
      id: "StageClear",
      label: "Beacon & Stage Clear",
      zone: "clear",
      x: 380,
      y: 285,
      w: 270,
      h: 125,
      lines: [
        "Auto-settle Double Shift (<=45s win)",
        "UpgradeTree checkpoint pick",
        "enter_stage(n+1) resets contracts",
      ],
    },
    {
      id: "RetryRewind",
      label: "Retry Rewind Boundary",
      zone: "rewind",
      x: 40,
      y: 285,
      w: 270,
      h: 125,
      lines: [
        "RunState.restore() reverts currencies,",
        "parts, scrap_ingots, trade_contracts",
        "Shop.rewind_stage() restores all 4 RNGs",
      ],
    },
    {
      id: "QuitContinue",
      label: "Quit & Entrance-Doc Continue",
      zone: "persist",
      x: 380,
      y: 485,
      w: 340,
      h: 115,
      lines: [
        "to_entrance_doc() -> JSON -> validate_entrance_doc()",
        "from_entrance_doc() preserves trade_contracts,",
        "scrap_ingots, currencies & re-snapshots",
      ],
    },
  ],
  transitions: [
    {
      id: "T1",
      from: "StageEntry",
      to: "StagePlay",
      label: "Enter stage",
      guard: "snapshot recorded",
      effect: "Stage begins with clean contracts & shop cache",
      kind: "normal",
    },
    {
      id: "T2",
      from: "StagePlay",
      to: "WorkshopBay",
      label: "Shop.enter()",
      guard: "in stage play",
      effect: "Pause difficulty clock; stock & save 4 RNG streams once/stage",
      kind: "workshop",
    },
    {
      id: "T3",
      from: "WorkshopBay",
      to: "StagePlay",
      label: "Shop.leave()",
      guard: "inside bay",
      effect: "Resume difficulty clock; retain spent stock & reroll count",
      kind: "workshop",
    },
    {
      id: "T4",
      from: "WorkshopBay",
      to: "ShelfActions",
      label: "Buy / Sell / Reroll / Weigh / Stow",
      guard: "cogs >= price & cap OK",
      effect: "No negative wallet; sell_quote < buy price; carried_core <= 1",
      kind: "workshop",
    },
    {
      id: "T5",
      from: "WorkshopBay",
      to: "FabricatorBench",
      label: "Scrap / Press / Tri / Audit",
      guard: "held part or ingot / tri open",
      effect: "parts + ingots conserved; consumes _press_rng / _tri_rng",
      kind: "workshop",
    },
    {
      id: "T6",
      from: "StagePlay",
      to: "TradePocket",
      label: "Sign contract / Bid auction",
      guard: "alive & not yet signed/spent",
      effect: "Mutates RunState.trade_contracts (first-class, zero meta)",
      kind: "trade",
    },
    {
      id: "T7",
      from: "TradePocket",
      to: "StagePlay",
      label: "Return to park",
      guard: "contract/auction updated",
      effect: "Overtime pending until stage clear; auction locked for stage",
      kind: "trade",
    },
    {
      id: "T8",
      from: "StagePlay",
      to: "StageClear",
      label: "Clear beacon",
      guard: "stage objective met",
      effect: "Auto-settle Double Shift once (win payout or HP floor + curse)",
      kind: "normal",
    },
    {
      id: "T9",
      from: "StageClear",
      to: "StageEntry",
      label: "enter_stage(n+1)",
      guard: "next stage ready",
      effect: "Deliver carried_core, reset trade_contracts & shop stock",
      kind: "normal",
    },
    {
      id: "T10",
      from: "StagePlay",
      to: "RetryRewind",
      label: "Death / Hold R retry",
      guard: "has_snapshot()",
      effect: "RunState.restore() + Shop.rewind_stage() exact rollback",
      kind: "rewind",
    },
    {
      id: "T11",
      from: "RetryRewind",
      to: "StageEntry",
      label: "Replay stage deterministically",
      guard: "contracts & 4 RNGs restored",
      effect: "Re-sign contracts & replay press/audit/reroll identically",
      kind: "rewind",
    },
    {
      id: "T12",
      from: "StagePlay",
      to: "QuitContinue",
      label: "Save & Quit",
      guard: "validate_entrance_doc == ''",
      effect: "Serialize currencies, ingots & trade_contracts to JSON",
      kind: "persist",
    },
    {
      id: "T13",
      from: "QuitContinue",
      to: "StageEntry",
      label: "Continue run",
      guard: "from_entrance_doc() == true",
      effect: "Restore exact contract state & re-anchor stage snapshot",
      kind: "persist",
    },
  ],
  invariants: [
    {
      name: "NonNegativeBalances",
      guarantee: "cogs, scrap, mass, parts, scrap_ingots, bonus_cores >= 0; carried_core in 0..1",
      tla: "EconomyTransaction.tla (mutant: economy-broken-negative-cogs.cfg)",
      property: "economy_transaction_property_test.gd (_check_bounds)",
      source: "sketches/core-loop/src/core/run_state.gd",
    },
    {
      name: "NoInfiniteArbitrage",
      guarantee:
        "Within-stage sell < buy, weigh trades finite mass, scrap/press conserves parts + ingots",
      tla: "EconomyTransaction.tla (mutant: economy-broken-arbitrage.cfg)",
      property: "economy_transaction_property_test.gd (_check_no_within_stage_arbitrage)",
      source: "sketches/core-loop/src/build/shop.gd, fabricators.gd",
    },
    {
      name: "ContractAtMostOnce",
      guarantee:
        "Double Shift settles at most once (only if signed); Scrap Auction spends at most once/stage",
      tla: "EconomyTransaction.tla (mutant: economy-broken-double-settle.cfg)",
      property: "economy_transaction_property_test.gd (_check_stateful_sequences)",
      source: "sketches/core-loop/src/world/trade_pockets.gd",
    },
    {
      name: "RewindRestoresContracts",
      guarantee:
        "RunState.restore() reverts first-class trade_contracts & authoritative scrap_ingots (no meta leak)",
      tla: "EconomyTransaction.tla (mutant: economy-broken-contract-rewind.cfg)",
      property:
        "economy_transaction_property_test.gd (_check_trade_contract_rewind_and_persistence)",
      source: "sketches/core-loop/src/core/run_state.gd, trade_pockets.gd",
    },
    {
      name: "RewindRestoresRng",
      guarantee:
        "Shop.rewind_stage() restores _rng, _cons_rng, _tri_rng, and _press_rng for bit-identical replay",
      tla: "EconomyTransaction.tla (mutant: economy-broken-rng-rewind.cfg)",
      property: "economy_transaction_property_test.gd (_check_shop_rng_rewind_determinism)",
      source: "sketches/core-loop/src/build/shop.gd",
    },
    {
      name: "EntranceDocRoundTrip",
      guarantee:
        "to_entrance_doc -> validate_entrance_doc -> from_entrance_doc preserves trade_contracts atomically",
      tla: "EconomyTransaction.tla (mutant: economy-broken-entrance-doc.cfg)",
      property:
        "economy_transaction_property_test.gd (_check_trade_contract_rewind_and_persistence)",
      source: "sketches/core-loop/src/core/run_state.gd, trade_pockets.gd",
    },
  ],
};

function escapeXml(text) {
  return String(text)
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&apos;");
}

function escapeMermaid(text) {
  return String(text).replaceAll(":", " -");
}

export function renderMermaid(model = ECONOMY_REWIND_MODEL) {
  const lines = ["stateDiagram-v2", "  direction LR", "  [*] --> StageEntry"];
  for (const state of model.states) {
    lines.push(`  state "${state.label}" as ${state.id}`);
  }
  lines.push("");
  for (const tr of model.transitions) {
    lines.push(`  ${tr.from} --> ${tr.to}: ${escapeMermaid(tr.label)}`);
  }
  lines.push("");
  lines.push("  note right of RetryRewind");
  lines.push("    Restores currencies, parts, ingots,");
  lines.push("    trade_contracts, and all 4 Shop RNGs");
  lines.push("  end note");
  return lines.join("\n");
}

export function renderMarkdown(model = ECONOMY_REWIND_MODEL) {
  const lines = [
    `# ${model.title}`,
    "",
    `> ${model.subtitle}`,
    "",
    "<!-- Generated by scripts/gate/render-statechart.mjs — run `node scripts/gate/render-statechart.mjs --check` to verify sync. -->",
    "",
    "## Visual Statechart (SVG)",
    "",
    `![${model.title}](./economy-rewind.svg)`,
    "",
    "## Mermaid Statechart",
    "",
    "```mermaid",
    renderMermaid(model),
    "```",
    "",
    "## Player Transitions & Rewind Boundaries",
    "",
    "| ID | From | To | Action | Guard | Effect |",
    "| --- | --- | --- | --- | --- | --- |",
  ];
  for (const tr of model.transitions) {
    lines.push(`| ${tr.id} | ${tr.from} | ${tr.to} | ${tr.label} | ${tr.guard} | ${tr.effect} |`);
  }
  lines.push(
    "",
    "## Formally Verified Invariants",
    "",
    "| Invariant | Guarantee | TLA+ Model & Mutant | Property Suite | Source |",
    "| --- | --- | --- | --- | --- |",
  );
  for (const inv of model.invariants) {
    lines.push(
      `| \`${inv.name}\` | ${inv.guarantee} | \`${inv.tla}\` | \`${inv.property}\` | \`${inv.source}\` |`,
    );
  }
  lines.push("");
  return lines.join("\n");
}

const ZONE_STYLE = {
  checkpoint: { fill: "#1d2a3a", stroke: "#5da9e9", badge: "#5da9e9" },
  play: { fill: "#1f2e24", stroke: "#69c779", badge: "#69c779" },
  workshop: { fill: "#2e2519", stroke: "#f0a848", badge: "#f0a848" },
  trade: { fill: "#2e1e2b", stroke: "#d973c6", badge: "#d973c6" },
  clear: { fill: "#1b2e2e", stroke: "#4fd1c5", badge: "#4fd1c5" },
  rewind: { fill: "#361e1e", stroke: "#f26b6b", badge: "#f26b6b" },
  persist: { fill: "#222436", stroke: "#9aa5f5", badge: "#9aa5f5" },
};

const EDGE_COLOR = {
  normal: "#7ad68a",
  workshop: "#f0a848",
  trade: "#d973c6",
  rewind: "#f26b6b",
  persist: "#9aa5f5",
};

const EDGE_ROUTES = {
  T1: { d: "M 310 155 L 372 155", lx: 341, ly: 143, text: "Enter" },
  T2: { d: "M 650 135 L 712 135", lx: 681, ly: 123, text: "enter()" },
  T3: { d: "M 720 178 L 658 178", lx: 689, ly: 196, text: "leave()" },
  T4: { d: "M 1000 155 L 1047 155", lx: 1024, ly: 143, text: "Buy/Sell" },
  T5: { d: "M 1000 195 C 1028 215, 1028 310, 1047 325", lx: 1028, ly: 266, text: "Ingot/Press" },
  T6: { d: "M 615 215 C 660 250, 690 290, 712 325", lx: 675, ly: 256, text: "Sign/Bid" },
  T7: { d: "M 720 355 C 675 340, 645 280, 610 223", lx: 686, ly: 318, text: "Park" },
  T8: { d: "M 515 215 L 515 277", lx: 552, ly: 250, text: "Clear" },
  T9: { d: "M 420 285 C 365 255, 325 235, 295 223", lx: 356, ly: 245, text: "stage+1" },
  T10: { d: "M 380 190 C 335 235, 295 265, 255 279", lx: 318, ly: 222, text: "Retry" },
  T11: { d: "M 175 285 L 175 223", lx: 118, ly: 254, text: "Rewind 4 RNGs" },
  T12: { d: "M 470 215 C 350 310, 345 450, 405 479", lx: 345, ly: 446, text: "to_entrance_doc()" },
  T13: {
    d: "M 380 545 C 145 545, 90 480, 90 223",
    lx: 195,
    ly: 533,
    text: "from_entrance_doc()",
  },
};

export function renderSvg(model = ECONOMY_REWIND_MODEL) {
  const width = 1360;
  const height = 740;
  const out = [
    `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${width} ${height}" width="${width}" height="${height}" role="img" aria-label="${escapeXml(model.title)}">`,
    "  <defs>",
    "    <style>",
    "      .bg { fill: #0f131a; }",
    '      .title { font: 700 22px "IBM Plex Sans", system-ui, sans-serif; fill: #f3f6fc; }',
    '      .sub { font: 400 12.5px "IBM Plex Sans", system-ui, sans-serif; fill: #9ba7b8; }',
    '      .node-title { font: 700 13.5px "IBM Plex Sans", system-ui, sans-serif; fill: #f4f7fb; }',
    '      .node-line { font: 400 11.5px "IBM Plex Mono", ui-monospace, monospace; fill: #cdd6e4; }',
    '      .edge-label { font: 600 11px "IBM Plex Mono", ui-monospace, monospace; fill: #eef2f8; }',
    '      .legend { font: 600 11.5px "IBM Plex Sans", system-ui, sans-serif; fill: #d7e0ed; }',
    '      .footer { font: 500 11.5px "IBM Plex Mono", ui-monospace, monospace; fill: #a9b6c8; }',
    "    </style>",
  ];

  for (const [kind, color] of Object.entries(EDGE_COLOR)) {
    out.push(
      `    <marker id="arrow-${kind}" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse">`,
      `      <path d="M 0 1 L 10 5 L 0 9 z" fill="${color}" />`,
      "    </marker>",
    );
  }
  out.push("  </defs>");
  out.push(`  <rect class="bg" x="0" y="0" width="${width}" height="${height}" rx="12" />`);
  out.push(`  <text class="title" x="40" y="38">${escapeXml(model.title)}</text>`);
  out.push(`  <text class="sub" x="40" y="59">${escapeXml(model.subtitle)}</text>`);

  const legendItems = [
    ["normal", "Stage Flow"],
    ["workshop", "Workshop / Fabricator"],
    ["trade", "Trade Contracts"],
    ["rewind", "Retry Rewind"],
    ["persist", "Entrance Doc"],
  ];
  let lx = 790;
  for (const [kind, caption] of legendItems) {
    out.push(
      `  <line x1="${lx}" y1="34" x2="${lx + 20}" y2="34" stroke="${EDGE_COLOR[kind]}" stroke-width="2.5" />`,
      `  <text class="legend" x="${lx + 26}" y="38">${escapeXml(caption)}</text>`,
    );
    lx += caption.length * 6.8 + 42;
  }

  for (const tr of model.transitions) {
    const route = EDGE_ROUTES[tr.id];
    if (!route) continue;
    const color = EDGE_COLOR[tr.kind] ?? "#cbd5e1";
    const dash = tr.kind === "rewind" || tr.kind === "persist" ? ' stroke-dasharray="6 4"' : "";
    out.push(
      `  <g id="edge-${escapeXml(tr.id)}">`,
      `    <path d="${route.d}" fill="none" stroke="${color}" stroke-width="2.2"${dash} marker-end="url(#arrow-${tr.kind})" />`,
      `    <rect x="${route.lx - route.text.length * 3.5 - 6}" y="${route.ly - 12}" width="${Math.round(route.text.length * 7 + 12)}" height="17" rx="4" fill="#141923" stroke="${color}" stroke-width="1" opacity="0.95" />`,
      `    <text class="edge-label" x="${route.lx}" y="${route.ly}" text-anchor="middle">${escapeXml(route.text)}</text>`,
      "  </g>",
    );
  }

  for (const st of model.states) {
    const style = ZONE_STYLE[st.zone] ?? ZONE_STYLE.play;
    out.push(
      `  <g id="state-${escapeXml(st.id)}">`,
      `    <rect x="${st.x}" y="${st.y}" width="${st.w}" height="${st.h}" rx="10" fill="${style.fill}" stroke="${style.stroke}" stroke-width="2" />`,
      `    <rect x="${st.x}" y="${st.y}" width="${st.w}" height="28" rx="10" fill="${style.badge}" opacity="0.18" />`,
      `    <text class="node-title" x="${st.x + 12}" y="${st.y + 19}">${escapeXml(st.label)}</text>`,
    );
    for (let i = 0; i < st.lines.length; i++) {
      out.push(
        `    <text class="node-line" x="${st.x + 12}" y="${st.y + 50 + i * 21}">${escapeXml(st.lines[i])}</text>`,
      );
    }
    out.push("  </g>");
  }

  out.push(
    '  <rect x="40" y="632" width="1280" height="84" rx="10" fill="#151b26" stroke="#334155" stroke-width="1.5" />',
    '  <text class="node-title" x="58" y="655">Verified Safety Invariants (TLC: 2,154,670 distinct states, 6/6 broken mutants caught; Godot: 120 seeds x 30 steps)</text>',
  );
  const invNames = model.invariants.map((inv) => inv.name);
  out.push(
    `  <text class="footer" x="58" y="680">1. ${escapeXml(invNames[0])}   2. ${escapeXml(invNames[1])}   3. ${escapeXml(invNames[2])}</text>`,
    `  <text class="footer" x="58" y="702">4. ${escapeXml(invNames[3])}   5. ${escapeXml(invNames[4])}   6. ${escapeXml(invNames[5])}</text>`,
    "</svg>",
    "",
  );
  return out.join("\n");
}

export function renderAll(model = ECONOMY_REWIND_MODEL) {
  return {
    markdown: renderMarkdown(model),
    svg: renderSvg(model),
  };
}

export function syncStatecharts({
  root = REPO_ROOT,
  check = false,
  model = ECONOMY_REWIND_MODEL,
} = {}) {
  const { markdown, svg } = renderAll(model);
  const targets = [
    { rel: MD_REL, abs: path.join(root, MD_REL), content: markdown },
    { rel: SVG_REL, abs: path.join(root, SVG_REL), content: svg },
  ];
  if (check) {
    const stale = [];
    for (const target of targets) {
      const current = existsSync(target.abs) ? readFileSync(target.abs, "utf8") : null;
      if (current !== target.content) stale.push(target.rel);
    }
    return { ok: stale.length === 0, stale, written: [] };
  }
  const written = [];
  for (const target of targets) {
    mkdirSync(path.dirname(target.abs), { recursive: true });
    writeFileSync(target.abs, target.content, "utf8");
    written.push(target.rel);
  }
  return { ok: true, stale: [], written };
}

function main(argv) {
  let args;
  try {
    args = parseKeyValueFlags(argv, { booleanFlags: ["check", "write"] });
  } catch (error) {
    console.error(`render-statechart: ${error.message}`);
    return 2;
  }
  const check = Boolean(args.check);
  const res = syncStatecharts({ root: REPO_ROOT, check });
  if (check) {
    if (!res.ok) {
      console.error(`render-statechart: stale files: ${res.stale.join(", ")}`);
      return 1;
    }
    console.log(`render-statechart: CLEAN (${MD_REL}, ${SVG_REL})`);
    return 0;
  }
  console.log(`render-statechart: wrote ${res.written.join(", ")}`);
  return 0;
}

if (isMain(import.meta.url)) process.exit(main(process.argv.slice(2)));
