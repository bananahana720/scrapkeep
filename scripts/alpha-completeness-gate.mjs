import { spawn } from "node:child_process";
import {
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  rmSync,
  statSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { godotStateEnv, requireGodotBinary } from "./lib/godot-runtime.mjs";

const HERE = path.dirname(fileURLToPath(import.meta.url));
export const REPO_ROOT = path.resolve(HERE, "..");
export const DEFAULT_PROJECT = path.join(REPO_ROOT, "sketches/core-loop");
export const SECTIONS = ["spatial", "behavioral", "moss"];

const MOSS_PATTERNS = [
  { key: "bay_gd", regex: /\bbay\.gd\b/ },
  { key: "shop_gd", regex: /\bshop\.gd\b/ },
  { key: "shop_counter", regex: /\bShopCounter\b|shop_counter\.gd/ },
  { key: "talk_button", regex: /\bTalkButton\b/ },
  { key: "moss_scale", regex: /\bmoss_scale\b/ },
  { key: "moss_closed", regex: /Moss\s+Closed/i },
  { key: "moss_jukebox", regex: /\bmoss_jukebox\b|\bjukebox\b/i },
  { key: "moss_stall_barge", regex: /\bcamp_moss_stall\b|\bmoss_stall\b|\bmoss_hover_barge\b/ },
  { key: "moss_spares_set", regex: /Moss's Spares|\bMOSS\b\s*:=|\bmaker.*["']moss["']/ },
  { key: "work_orders", regex: /\bwork_orders?\b|\bwo_[a-z]+_\d\b/i },
  { key: "moss_string", regex: /\bMoss\b/ },
];

export function parseArgs(argv = process.argv.slice(2)) {
  const opts = {
    out: "",
    only: "",
    json: false,
    allowFailures: false,
    plant: process.env.ALPHA_GATE_PLANT || "",
    project: DEFAULT_PROJECT,
    timeoutSec: 240,
  };
  for (let i = 0; i < argv.length; i += 1) {
    const a = argv[i];
    if (a === "--out" && argv[i + 1]) {
      opts.out = argv[++i];
    } else if (a.startsWith("--out=")) {
      opts.out = a.slice("--out=".length);
    } else if (a === "--only" && argv[i + 1]) {
      opts.only = argv[++i];
    } else if (a.startsWith("--only=")) {
      opts.only = a.slice("--only=".length);
    } else if (a === "--plant" && argv[i + 1]) {
      opts.plant = argv[++i];
    } else if (a.startsWith("--plant=")) {
      opts.plant = a.slice("--plant=".length);
    } else if (a === "--project" && argv[i + 1]) {
      opts.project = path.resolve(argv[++i]);
    } else if (a.startsWith("--project=")) {
      opts.project = path.resolve(a.slice("--project=".length));
    } else if (a === "--timeout" && argv[i + 1]) {
      opts.timeoutSec = Number(argv[++i]) || 240;
    } else if (a === "--json") {
      opts.json = true;
    } else if (a === "--allow-failures") {
      opts.allowFailures = true;
    } else {
      throw new Error(`unknown option: ${a}`);
    }
  }
  if (opts.only && !SECTIONS.includes(opts.only)) {
    throw new Error(`invalid --only value "${opts.only}" (expected one of ${SECTIONS.join(", ")})`);
  }
  return opts;
}

function classifyMossCategory(relPath, matchedKeys, lineText) {
  const p = relPath.replaceAll("\\", "/");
  if (
    p.includes("tuning.gd") ||
    p.includes("challenge_dials.gd") ||
    (p.includes("cli") && /--[a-z-]+/.test(lineText))
  ) {
    return "tuning_and_cli";
  }
  if (
    p.includes("work_order") ||
    p.includes("maker_sets.gd") ||
    matchedKeys.includes("work_orders") ||
    matchedKeys.includes("moss_spares_set")
  ) {
    return "work_orders_and_sets";
  }
  if (
    p.includes("src/ui/") ||
    matchedKeys.includes("shop_counter") ||
    matchedKeys.includes("talk_button") ||
    matchedKeys.includes("moss_closed")
  ) {
    if (
      p.includes("moss_bubble.gd") ||
      p.includes("lore") ||
      p.includes("story") ||
      p.includes("codex")
    ) {
      return "lore_and_strings";
    }
    return "ui_controls";
  }
  if (
    p.includes("lore") ||
    p.includes("story") ||
    p.includes("codex") ||
    p.includes("quip") ||
    p.includes("prologue") ||
    p.includes("title_intros") ||
    p.includes("run_moments") ||
    p.includes("flourish") ||
    p.includes("death_tips")
  ) {
    return "lore_and_strings";
  }
  if (
    p.includes("bay.gd") ||
    p.includes("shop.gd") ||
    p.includes("camp_hub.gd") ||
    p.includes("camp_") ||
    matchedKeys.includes("bay_gd") ||
    matchedKeys.includes("shop_gd") ||
    matchedKeys.includes("moss_scale") ||
    matchedKeys.includes("moss_stall_barge") ||
    matchedKeys.includes("moss_jukebox")
  ) {
    return "runtime_mechanics";
  }
  return "lore_and_strings";
}

function walkFiles(dirPath, exts, out = []) {
  let entries;
  try {
    entries = readdirSync(dirPath);
  } catch {
    return out;
  }
  entries.sort();
  for (const name of entries) {
    if (name.startsWith(".") || name === "node_modules") continue;
    const full = path.join(dirPath, name);
    let st;
    try {
      st = statSync(full);
    } catch {
      continue;
    }
    if (st.isDirectory()) {
      walkFiles(full, exts, out);
    } else if (exts.some((ext) => name.endsWith(ext))) {
      out.push(full);
    }
  }
  return out;
}

export function scanMossReferences(projectDir = DEFAULT_PROJECT) {
  const categories = {
    runtime_mechanics: [],
    ui_controls: [],
    lore_and_strings: [],
    work_orders_and_sets: [],
    tuning_and_cli: [],
  };
  const scanRoots = [path.join(projectDir, "src"), path.join(projectDir, "assets")];
  const files = [];
  for (const root of scanRoots) {
    walkFiles(root, [".gd", ".json"], files);
  }
  const filesTouched = new Set();
  const byToken = {};
  for (const file of files) {
    const rel = path.relative(projectDir, file).replaceAll("\\", "/");
    let text;
    try {
      text = readFileSync(file, "utf8");
    } catch {
      continue;
    }
    const lines = text.split("\n");
    for (let idx = 0; idx < lines.length; idx += 1) {
      const line = lines[idx];
      const matched = [];
      for (const pat of MOSS_PATTERNS) {
        if (pat.regex.test(line)) {
          matched.push(pat.key);
        }
      }
      if (matched.length === 0) continue;
      filesTouched.add(rel);
      for (const k of matched) {
        byToken[k] = (byToken[k] || 0) + 1;
      }
      const cat = classifyMossCategory(rel, matched, line);
      categories[cat].push({
        file: rel,
        line: idx + 1,
        tokens: matched,
        snippet: line.trim().slice(0, 140),
      });
    }
  }
  const counts = {};
  let total = 0;
  for (const [k, list] of Object.entries(categories)) {
    counts[k] = list.length;
    total += list.length;
  }
  return {
    total_references: total,
    files_count: filesTouched.size,
    counts,
    by_token: byToken,
    categories,
  };
}

function runGodotSection({ godot, projectDir, section, plant, timeoutSec }) {
  return new Promise((resolve, reject) => {
    const stateDir = mkdtempSync(path.join(os.tmpdir(), `scrapkeep-alpha-gate-${section}-`));
    const outFile = path.join(stateDir, `${section}.json`);
    const env = godotStateEnv(stateDir, { baseEnv: process.env });
    const args = [
      "--headless",
      "--fixed-fps",
      "60",
      "--audio-driver",
      "Dummy",
      "--path",
      projectDir,
      "--script",
      "res://tools/alpha_completeness_probe.gd",
      "--",
      `--only=${section}`,
      `--out=${outFile}`,
    ];
    if (plant) {
      args.push(`--plant=${plant}`);
    }
    const child = spawn(godot, args, { env, stdio: ["ignore", "pipe", "pipe"] });
    let stdout = "";
    let stderr = "";
    let timedOut = false;
    const timer = setTimeout(
      () => {
        timedOut = true;
        child.kill("SIGKILL");
      },
      Math.max(10, timeoutSec) * 1000,
    );

    child.stdout.on("data", (chunk) => {
      stdout += chunk.toString("utf8");
    });
    child.stderr.on("data", (chunk) => {
      stderr += chunk.toString("utf8");
    });
    child.on("error", (err) => {
      clearTimeout(timer);
      rmSync(stateDir, { recursive: true, force: true });
      reject(err);
    });
    child.on("close", (code) => {
      clearTimeout(timer);
      try {
        if (timedOut) {
          reject(new Error(`Godot ${section} probe timed out after ${timeoutSec}s`));
          return;
        }
        if (code !== 0) {
          reject(
            new Error(`Godot ${section} probe exited with code ${code}\n${stderr.slice(-1500)}`),
          );
          return;
        }
        const parsed = JSON.parse(readFileSync(outFile, "utf8"));
        resolve({
          section,
          elapsed_ms: parsed.elapsed_ms ?? 0,
          data: parsed.sections?.[section] ?? {},
          stderr_lines: stderr
            .split("\n")
            .filter((l) => l.includes("SCRIPT ERROR") || l.includes("ERROR:"))
            .slice(0, 20),
          stdout_tail: stdout.split("\n").filter(Boolean).slice(-5),
        });
      } catch (err) {
        reject(
          new Error(
            `Failed reading ${section} probe output: ${err.message}\n${stderr.slice(-1000)}`,
          ),
        );
      } finally {
        rmSync(stateDir, { recursive: true, force: true });
      }
    });
  });
}

function tallyVerdicts(rows) {
  const counts = {};
  for (const r of rows || []) {
    const v = r?.verdict || "unknown";
    counts[v] = (counts[v] || 0) + 1;
  }
  return counts;
}

export function summarizeReport(sections) {
  const summary = {
    passing: true,
    failure_count: 0,
    failures_by_section: {},
  };

  if (sections.spatial) {
    const s = sections.spatial;
    const counts = {
      spaces_checked: (s.spaces_checked || []).length,
      actors_checked: s.actors_checked || {},
      primitive_fallbacks: (s.primitive_fallbacks || []).length,
      greybox_rows: (s.greybox_rows || []).length,
      empty_recipes: (s.empty_recipes || []).length,
      floating_props: (s.floating_props || []).length,
      detached_rig_pieces: (s.detached_rig_pieces || []).length,
      cross_world_leaks: (s.cross_world_leaks || []).length,
      sites_issues: (s.sites_issues || []).length,
      world_fx_issues: (s.world_fx_issues || []).length,
    };
    const fails =
      counts.primitive_fallbacks +
      counts.greybox_rows +
      counts.empty_recipes +
      counts.floating_props +
      counts.detached_rig_pieces +
      counts.cross_world_leaks +
      counts.sites_issues +
      counts.world_fx_issues;
    summary.spatial = counts;
    summary.failures_by_section.spatial = fails;
    summary.failure_count += fails;
  }

  if (sections.behavioral) {
    const b = sections.behavioral;
    const countFails = (rows) => (rows || []).filter((r) => r.verdict !== "pass").length;
    const microBySource = {};
    for (const r of b.micro_mutations || []) {
      const src = r.source || "unknown";
      if (!microBySource[src]) microBySource[src] = {};
      microBySource[src][r.verdict] = (microBySource[src][r.verdict] || 0) + 1;
    }
    const counts = {
      pilot_abilities: {
        total: (b.pilot_abilities || []).length,
        verdicts: tallyVerdicts(b.pilot_abilities),
      },
      actives: { total: (b.actives || []).length, verdicts: tallyVerdicts(b.actives) },
      micro_mutations: {
        total: (b.micro_mutations || []).length,
        verdicts: tallyVerdicts(b.micro_mutations),
        by_source: microBySource,
      },
      grapple_mutations: {
        total: (b.grapple_mutations || []).length,
        verdicts: tallyVerdicts(b.grapple_mutations),
      },
      pair_bonds: { total: (b.pair_bonds || []).length, verdicts: tallyVerdicts(b.pair_bonds) },
      contracts: { total: (b.contracts || []).length, verdicts: tallyVerdicts(b.contracts) },
      meta_options: {
        total: (b.meta_options || []).length,
        passed: (b.meta_options || []).filter((r) => r.profile_toggle_ok).length,
      },
      elite_affixes: {
        total: (b.elite_affixes || []).length,
        verdicts: tallyVerdicts(b.elite_affixes),
      },
      wardens: {
        total: (b.wardens || []).length,
        verdicts: tallyVerdicts(b.wardens),
        with_objective_diamond: (b.wardens || []).filter((w) => w.has_objective_diamond).length,
      },
      bosses: {
        total: (b.bosses || []).length,
        verdicts: tallyVerdicts(b.bosses),
        inherits_stub_boss: (b.bosses || []).filter((x) => x.inherits_stub_boss).length,
        phase_min_clamped: (b.bosses || []).filter((x) => x.early_phase_clamp?.clamped_under_3s)
          .length,
      },
    };
    const fails =
      countFails(b.pilot_abilities) +
      countFails(b.actives) +
      countFails(b.micro_mutations) +
      countFails(b.grapple_mutations) +
      countFails(b.pair_bonds) +
      countFails(b.contracts) +
      countFails(b.elite_affixes) +
      countFails(b.wardens) +
      countFails(b.bosses);
    summary.behavioral = counts;
    summary.failures_by_section.behavioral = fails;
    summary.failure_count += fails;
  }

  if (sections.moss) {
    const m = sections.moss;
    const pres = m.preservation_checks || {};
    const presList = Object.entries(pres);
    const presFails = presList.filter(([, v]) => !v?.ok).length;
    const refTotal = m.reference_census?.total_references ?? 0;
    summary.moss = {
      all_preserved: Boolean(m.all_preserved) && presFails === 0,
      preservation_passed: presList.length - presFails,
      preservation_failed: presFails,
      reference_total: refTotal,
      reference_counts: m.reference_census?.counts || {},
      reference_files: m.reference_census?.files_count ?? 0,
    };
    summary.failures_by_section.moss = presFails;
    summary.failure_count += presFails;
  }

  summary.passing = summary.failure_count === 0;
  return summary;
}

export function renderMarkdown(report) {
  const lines = [];
  const s = report.summary;
  lines.push("# Alpha Completeness Gate Report");
  lines.push("");
  lines.push(`- Profile: \`${report.profile}\` (no CLI gameplay overrides)`);
  lines.push(
    `- Overall: **${s.passing ? "PASS" : "FAIL"}** (${s.failure_count} completeness failures)`,
  );
  if (report.plant) lines.push(`- Planted fault: \`${report.plant}\``);
  if (report.only) lines.push(`- Filter: \`--only ${report.only}\``);
  lines.push(`- Elapsed: ${report.elapsed_ms} ms`);
  lines.push("");

  if (s.spatial) {
    const sp = s.spatial;
    lines.push("## 1. Spatial & Blockout Probes");
    lines.push("");
    lines.push(
      `Checked **${sp.spaces_checked}** spaces and actors: pilots=${sp.actors_checked.pilots ?? 0}, enemies=${sp.actors_checked.enemies ?? 0}, wardens=${sp.actors_checked.wardens ?? 0}, bosses=${sp.actors_checked.bosses ?? 0}, actives=${sp.actors_checked.actives ?? 0}, companion_configs=${sp.actors_checked.companion_configs ?? 0}.`,
    );
    lines.push("");
    lines.push("| Category | Findings |");
    lines.push("| :--- | ---: |");
    lines.push(
      `| Primitive fallbacks (Box/Cyl/Sphere/Prism/Capsule/CSG) | ${sp.primitive_fallbacks} |`,
    );
    lines.push(`| Greybox rows & runtime fallbacks | ${sp.greybox_rows} |`);
    lines.push(`| Unallowlisted empty recipes | ${sp.empty_recipes} |`);
    lines.push(`| Ungrounded / floating props (Jolt downward raycast) | ${sp.floating_props} |`);
    lines.push(`| Detached actor rig pieces | ${sp.detached_rig_pieces} |`);
    lines.push(`| Cross-world W1 asset & enemy leaks in W2/W3 | ${sp.cross_world_leaks} |`);
    lines.push(`| Unresolved sites.json placeholders (Q-P25) | ${sp.sites_issues} |`);
    lines.push(`| Missing/empty world_fx.json & haul_wear.json | ${sp.world_fx_issues} |`);
    lines.push("");
  }

  if (s.behavioral) {
    const b = s.behavioral;
    const fmt = (obj) =>
      Object.entries(obj || {})
        .map(([k, v]) => `${k}=${v}`)
        .join(", ");
    lines.push("## 2. Behavioral Differential Probes");
    lines.push("");
    lines.push("| Domain | Total | Verdicts |");
    lines.push("| :--- | ---: | :--- |");
    lines.push(
      `| Pilot abilities (7x6) | ${b.pilot_abilities.total} | ${fmt(b.pilot_abilities.verdicts)} |`,
    );
    lines.push(`| Actives | ${b.actives.total} | ${fmt(b.actives.verdicts)} |`);
    lines.push(
      `| Micro-mutations | ${b.micro_mutations.total} | ${fmt(b.micro_mutations.verdicts)} |`,
    );
    lines.push(
      `| Grapple mutations | ${b.grapple_mutations.total} | ${fmt(b.grapple_mutations.verdicts)} |`,
    );
    lines.push(`| Pair bonds | ${b.pair_bonds.total} | ${fmt(b.pair_bonds.verdicts)} |`);
    lines.push(`| Override contracts | ${b.contracts.total} | ${fmt(b.contracts.verdicts)} |`);
    lines.push(
      `| Elite affixes (Brute + non-Brute, default tier) | ${b.elite_affixes.total} | ${fmt(b.elite_affixes.verdicts)} |`,
    );
    lines.push(
      `| Wardens (counterattacks + ${b.wardens.with_objective_diamond} concrete diamond meshes) | ${b.wardens.total} | ${fmt(b.wardens.verdicts)} |`,
    );
    lines.push(
      `| Bosses (${b.bosses.inherits_stub_boss} stub_boss, ${b.bosses.phase_min_clamped} PHASE_MIN_SECONDS clamped) | ${b.bosses.total} | ${fmt(b.bosses.verdicts)} |`,
    );
    lines.push("");
    lines.push("### Micro-Mutations Breakdown by Source");
    lines.push("");
    lines.push("| Source | Verdicts |");
    lines.push("| :--- | :--- |");
    for (const [src, verdicts] of Object.entries(b.micro_mutations.by_source || {})) {
      lines.push(`| ${src} | ${fmt(verdicts)} |`);
    }
    lines.push("");
    if (report.sections?.behavioral?.bosses?.length) {
      lines.push("### Boss Audit");
      lines.push("");
      lines.push("| Boss | Verdict | Stub Base | Clamped <3s | Issues |");
      lines.push("| :--- | :--- | :--- | :--- | :--- |");
      for (const boss of report.sections.behavioral.bosses) {
        lines.push(
          `| ${boss.id} | ${boss.verdict} | ${boss.inherits_stub_boss ? "YES" : "no"} | ${boss.early_phase_clamp?.clamped_under_3s ? "YES" : "no"} | ${(boss.issues || []).join(", ") || "none"} |`,
        );
      }
      lines.push("");
    }
  }

  if (s.moss) {
    const m = s.moss;
    lines.push("## 3. Moss Excision Readiness Probe");
    lines.push("");
    lines.push(
      `- Preservation checks: **${m.all_preserved ? "ALL PASS" : "FAIL"}** (${m.preservation_passed} passed, ${m.preservation_failed} failed)`,
    );
    lines.push(
      `- Live Moss references remaining: **${m.reference_total}** across **${m.reference_files}** files`,
    );
    lines.push("");
    lines.push("| Reference Category | Count |");
    lines.push("| :--- | ---: |");
    for (const [cat, cnt] of Object.entries(m.reference_counts || {})) {
      lines.push(`| ${cat} | ${cnt} |`);
    }
    lines.push("");
  }

  return `${lines.join("\n")}\n`;
}

export async function runGate(opts) {
  const started = Date.now();
  const godot = requireGodotBinary();
  const targetSections = opts.only ? [opts.only] : SECTIONS;

  const probeResults = await Promise.all(
    targetSections.map((section) =>
      runGodotSection({
        godot,
        projectDir: opts.project,
        section,
        plant: opts.plant,
        timeoutSec: opts.timeoutSec,
      }),
    ),
  );

  const sections = {};
  const probeMeta = {};
  for (const res of probeResults) {
    sections[res.section] = res.data;
    probeMeta[res.section] = {
      elapsed_ms: res.elapsed_ms,
      stderr_errors: res.stderr_lines,
    };
  }

  if (sections.moss) {
    sections.moss.reference_census = scanMossReferences(opts.project);
  }

  const report = {
    schema: 1,
    profile: "default",
    generated_at: new Date().toISOString(),
    only: opts.only || "",
    plant: opts.plant || "",
    elapsed_ms: Date.now() - started,
    probe_meta: probeMeta,
    summary: summarizeReport(sections),
    sections,
  };

  if (opts.out) {
    const outDir = path.resolve(opts.out);
    mkdirSync(outDir, { recursive: true });
    writeFileSync(path.join(outDir, "report.json"), `${JSON.stringify(report, null, 2)}\n`, "utf8");
    writeFileSync(path.join(outDir, "report.md"), renderMarkdown(report), "utf8");
  }

  return report;
}

async function main() {
  const opts = parseArgs(process.argv.slice(2));
  const report = await runGate(opts);
  if (opts.json) {
    process.stdout.write(`${JSON.stringify(report.summary, null, 2)}\n`);
  } else {
    process.stdout.write(renderMarkdown(report));
  }
  const ok = report.summary.passing || opts.allowFailures;
  process.exit(ok ? 0 : 1);
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main().catch((err) => {
    process.stderr.write(`alpha-completeness-gate: ${err?.message || err}\n`);
    process.exit(2);
  });
}
