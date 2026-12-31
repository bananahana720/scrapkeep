import { spawn } from "node:child_process";
import {
  existsSync,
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
import { gitMetadata } from "./lib/git.mjs";

const HERE = path.dirname(fileURLToPath(import.meta.url));
export const REPO_ROOT = path.resolve(HERE, "..");
export const DEFAULT_PROJECT = path.join(REPO_ROOT, "sketches/core-loop");
export const SECTIONS = ["spatial", "behavioral", "moss"];
// quirk: each part plays in a game of its own, side by side, so none comes near the time limit.
const PARTS = { behavioral: ["abilities", "encounters"] };

export const MINIMUM_DOMAIN_COUNTS = {
  spatial: {
    spaces_checked: 11,
    actors_checked: {
      pilots: 7,
      enemies: 39,
      wardens: 6,
      bosses: 3,
      actives: 8,
    },
  },
  behavioral: {
    pilot_abilities: 42,
    actives: 8,
    micro_mutations: 35,
    grapple_mutations: 7,
    pair_bonds: 9,
    contracts: 6,
    meta_options: 4,
    elite_affixes: 12,
    wardens: 6,
    bosses: 3,
  },
  moss: {
    preservation_checks: 3,
    files_scanned: 1,
  },
};

const GODOT_FATAL_ERROR_RE =
  /SCRIPT ERROR:|Parse Error:|Failed to load script|Could not parse script|Compile Error:/i;

const DEFAULT_SYSTEMS = ["heat", "overtime", "posts", "approach", "set_director", "jury_rig"];
const PRESERVED = [
  "workshop_treepick_and_companion",
  "moss_bubble_radio",
  "legacy_save_deserialization",
];
const FORBIDDEN = ["runtime_mechanics", "ui_controls", "tuning_and_cli"];

const MOSS_PATTERNS = [
  {
    key: "bay_runtime",
    regex:
      /\bMossBay\b|\bbay\.(?:inside|dock|undock|docked)|\bbay_(?:entered|left)\.(?:connect|emit)/,
  },
  {
    key: "shop_tabs",
    regex: /\b(?:open_counter|close_counter|shop_tabs?|shop_counter|shopkeeper)\b/i,
  },
  { key: "bay_gd", regex: /\bbay\.gd\b/ },
  { key: "shop_counter", regex: /\bShopCounter\b|shop_counter\.gd/ },
  { key: "talk_button", regex: /\bTalkButton\b/ },
  { key: "moss_scale", regex: /\bmoss[-_]scale\b/ },
  { key: "moss_closed", regex: /Moss[ _-]+Closed/i },
  { key: "moss_jukebox", regex: /\bmoss_jukebox\b|\bjukebox\b/i },
  { key: "moss_stall_barge", regex: /\bcamp_moss_stall\b|\bmoss_stall\b|\bmoss_hover_barge\b/ },
  { key: "moss_spares_set", regex: /Moss's Spares|\bMOSS\b\s*:=|\bmaker.*["']moss["']/ },
  { key: "work_orders", regex: /\bwork_orders?\b|\bwo_[a-z]+_\d\b/i },
  { key: "moss_string", regex: /\bMoss\b/ },
];

// quirk: the probe counts its own game time, so a slow machine fails no section; the clock only ends a game that stands still
const STALL_CLOCK_S = 240;
const CLOCK_LINE = "game clock";
const OVER_LIMIT = 3;

export function parseArgs(argv = process.argv.slice(2)) {
  const opts = {
    out: "",
    only: "",
    json: false,
    allowFailures: false,
    plant: process.env.ALPHA_GATE_PLANT || "",
    project: DEFAULT_PROJECT,
    limitS: 600,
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
    } else if (a === "--limit" && argv[i + 1]) {
      opts.limitS = Number(argv[++i]) || opts.limitS;
    } else if (a.startsWith("--limit=")) {
      opts.limitS = Number(a.slice("--limit=".length)) || opts.limitS;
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

export function ensureProjectImported(projectDir = DEFAULT_PROJECT) {
  const dotGodot = path.join(projectDir, ".godot");
  const uidCache = path.join(dotGodot, "uid_cache.bin");
  if (!existsSync(dotGodot) || !existsSync(uidCache)) {
    throw new Error(
      `Godot project at ${projectDir} is not imported (missing .godot/uid_cache.bin). Run 'node scripts/import-stamp.mjs import' first.`,
    );
  }
  const st = statSync(uidCache);
  if (!st.isFile() || st.size <= 0) {
    throw new Error(
      `Godot import cache at ${uidCache} is empty or invalid. Run 'node scripts/import-stamp.mjs import' first.`,
    );
  }
}

export function assertCleanGodotOutput(section, stdout = "", stderr = "") {
  const combined = `${stderr}\n${stdout}`;
  const fatalLines = combined
    .split("\n")
    .map((l) => l.trim())
    .filter((l) => l.length > 0 && GODOT_FATAL_ERROR_RE.test(l));
  if (fatalLines.length > 0) {
    throw new Error(
      `Godot ${section} probe emitted ${fatalLines.length} script/parse error(s):\n${fatalLines.slice(0, 12).join("\n")}`,
    );
  }
}

export function validateProbeSections(sections, requestedSections = SECTIONS) {
  const errors = [];
  if (!sections || typeof sections !== "object" || Array.isArray(sections)) {
    throw new Error("Probe output sections payload is missing or invalid");
  }
  for (const name of requestedSections) {
    const sec = sections[name];
    if (!sec || typeof sec !== "object" || Array.isArray(sec)) {
      errors.push(`section '${name}' is missing or empty`);
      continue;
    }
    if (name === "spatial") {
      const min = MINIMUM_DOMAIN_COUNTS.spatial;
      const spaces = Array.isArray(sec.spaces_checked) ? sec.spaces_checked.length : 0;
      if (spaces < min.spaces_checked) {
        errors.push(`spatial.spaces_checked=${spaces} < required ${min.spaces_checked}`);
      }
      const actors = sec.actors_checked || {};
      for (const [k, req] of Object.entries(min.actors_checked)) {
        const got = Number(actors[k] ?? 0);
        if (got < req) {
          errors.push(`spatial.actors_checked.${k}=${got} < required ${req}`);
        }
      }
    } else if (name === "behavioral") {
      const min = MINIMUM_DOMAIN_COUNTS.behavioral;
      for (const key of DEFAULT_SYSTEMS) {
        if (typeof sec.default_systems?.[key] !== "boolean")
          errors.push(`behavioral.default_systems.${key} missing`);
      }
      for (const [k, req] of Object.entries(min)) {
        const got = Array.isArray(sec[k]) ? sec[k].length : 0;
        if (got < req) {
          errors.push(`behavioral.${k}=${got} < required ${req}`);
        }
      }
    } else if (name === "moss") {
      const min = MINIMUM_DOMAIN_COUNTS.moss;
      if (typeof sec.hybrid_economy_wired?.ok !== "boolean")
        errors.push("moss.hybrid_economy_wired missing");
      const checks =
        sec.preservation_checks && typeof sec.preservation_checks === "object"
          ? Object.keys(sec.preservation_checks).length
          : 0;
      if (checks < min.preservation_checks) {
        errors.push(`moss.preservation_checks=${checks} < required ${min.preservation_checks}`);
      }
      const scanned = Number(sec.reference_census?.files_scanned ?? 0);
      if (scanned < min.files_scanned) {
        errors.push(
          `moss.reference_census.files_scanned=${scanned} < required ${min.files_scanned}`,
        );
      }
    }
  }
  if (errors.length > 0) {
    throw new Error(
      `Alpha completeness probe failed domain minimum checks:\n- ${errors.join("\n- ")}`,
    );
  }
}

function classifyMossCategory(file, tokens, line) {
  if (tokens.includes("moss_scale")) return "tuning_and_cli";
  if (tokens.includes("bay_gd") || tokens.includes("bay_runtime")) return "runtime_mechanics";
  if (
    /\bmoss_hover_barge\b/.test(line) &&
    file.startsWith("src/") &&
    !["src/presentation/recipe_props.gd", "src/presentation/title_intro_player.gd"].includes(file)
  ) {
    return "runtime_mechanics";
  }
  if (
    tokens.some((key) => ["shop_counter", "talk_button", "shop_tabs", "moss_closed"].includes(key))
  ) {
    return "ui_controls";
  }
  if (
    file.includes("work_order") ||
    file.includes("maker_sets.gd") ||
    tokens.includes("work_orders") ||
    tokens.includes("moss_spares_set")
  )
    return "work_orders_and_sets";
  return "lore_and_strings";
}

function walkFiles(dirPath, exts, out = []) {
  let entries;
  try {
    entries = readdirSync(dirPath);
  } catch (err) {
    if (err?.code === "ENOENT") return out;
    throw err;
  }
  entries.sort();
  for (const name of entries) {
    if (name.startsWith(".") || name === "node_modules") continue;
    const full = path.join(dirPath, name);
    let st;
    try {
      st = statSync(full);
    } catch (err) {
      if (err?.code === "ENOENT") continue;
      throw err;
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
  let filesScanned = 0;
  for (const file of files) {
    const rel = path.relative(projectDir, file).replaceAll("\\", "/");
    let text;
    try {
      text = readFileSync(file, "utf8");
    } catch (err) {
      if (err?.code === "ENOENT") continue;
      throw err;
    }
    filesScanned += 1;
    const lines = text.split("\n");
    for (let idx = 0; idx < lines.length; idx += 1) {
      const line = lines[idx];
      const matched = [];
      if (idx === 0 && rel === "src/world/bay.gd") matched.push("bay_gd");
      if (idx === 0 && rel === "src/ui/shop_counter.gd") matched.push("shop_counter");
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
    files_scanned: filesScanned,
    counts,
    by_token: byToken,
    categories,
  };
}

export function runGodotSection({
  godot,
  projectDir,
  section,
  part = "",
  plant,
  limitS,
  stallS = STALL_CLOCK_S,
}) {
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
      `--part=${part}`,
      `--out=${outFile}`,
      `--limit=${limitS}`,
    ];
    if (plant) {
      args.push(`--plant=${plant}`);
    }
    const child = spawn(godot, args, { env, stdio: ["ignore", "pipe", "pipe"] });
    let stdout = "";
    let stderr = "";
    let stalled = false;
    const stop = () => {
      stalled = true;
      child.kill("SIGKILL");
    };
    let timer = setTimeout(stop, stallS * 1000);

    child.stdout.on("data", (chunk) => {
      const text = chunk.toString("utf8");
      stdout += text;
      if (!stalled && text.includes(CLOCK_LINE)) {
        clearTimeout(timer);
        timer = setTimeout(stop, stallS * 1000);
      }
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
        if (stalled) {
          reject(new Error(`Godot ${section} probe: game clock stood still for ${stallS} s`));
          return;
        }
        if (code === OVER_LIMIT) {
          reject(new Error(`Godot ${section} probe ran over its limit of ${limitS} game seconds`));
          return;
        }
        assertCleanGodotOutput(section, stdout, stderr);
        if (code !== 0) {
          reject(
            new Error(`Godot ${section} probe exited with code ${code}\n${stderr.slice(-1500)}`),
          );
          return;
        }
        if (!existsSync(outFile)) {
          reject(
            new Error(
              `Godot ${section} probe exited 0 but produced no output file\n${stderr.slice(-1000)}`,
            ),
          );
          return;
        }
        const parsed = JSON.parse(readFileSync(outFile, "utf8"));
        const secData = parsed?.sections?.[section];
        if (!secData || typeof secData !== "object" || Array.isArray(secData)) {
          reject(
            new Error(`Godot ${section} probe output is missing valid sections.${section} payload`),
          );
          return;
        }
        resolve({
          section,
          elapsed_ms: parsed.elapsed_ms ?? 0,
          data: secData,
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

export function summarizeReport(sections, { requestedSections } = {}) {
  const summary = {
    passing: true,
    failure_count: 0,
    failures_by_section: {},
    schema_errors: [],
  };

  if (!sections || typeof sections !== "object" || Object.keys(sections).length === 0) {
    summary.schema_errors.push("report sections object is empty");
    summary.failure_count = 1;
    summary.passing = false;
    return summary;
  }

  if (Array.isArray(requestedSections)) {
    for (const req of requestedSections) {
      if (!sections[req] || typeof sections[req] !== "object") {
        summary.schema_errors.push(`requested section '${req}' is missing`);
        summary.failures_by_section[req] = 1;
        summary.failure_count += 1;
      }
    }
  }

  if (sections.spatial) {
    const s = sections.spatial;
    const spacesChecked = Array.isArray(s.spaces_checked) ? s.spaces_checked.length : 0;
    const actorsChecked =
      s.actors_checked && typeof s.actors_checked === "object" ? s.actors_checked : {};
    let schemaFails = 0;
    if (spacesChecked === 0) {
      summary.schema_errors.push("spatial.spaces_checked is empty");
      schemaFails += 1;
    }
    if (Object.keys(actorsChecked).length === 0) {
      summary.schema_errors.push("spatial.actors_checked is empty");
      schemaFails += 1;
    }
    const counts = {
      spaces_checked: spacesChecked,
      actors_checked: actorsChecked,
      park_props_checked: s.park_props_checked || {},
      primitive_fallbacks: (s.primitive_fallbacks || []).length,
      greybox_rows: (s.greybox_rows || []).length,
      empty_recipes: (s.empty_recipes || []).length,
      anchor_field_markers: (s.anchor_field_markers || []).length,
      floating_props: (s.floating_props || []).length,
      detached_rig_pieces: (s.detached_rig_pieces || []).length,
      cross_world_leaks: (s.cross_world_leaks || []).length,
      sites_issues: (s.sites_issues || []).length,
      world_fx_issues: (s.world_fx_issues || []).length,
    };
    const fails =
      schemaFails +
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
    const defaults = DEFAULT_SYSTEMS.filter((key) => b.default_systems?.[key] !== true);
    const countFails = (rows) => (rows || []).filter((r) => r.verdict !== "pass").length;
    const domainTotals =
      (b.pilot_abilities || []).length +
      (b.actives || []).length +
      (b.micro_mutations || []).length +
      (b.grapple_mutations || []).length +
      (b.pair_bonds || []).length +
      (b.contracts || []).length +
      (b.meta_options || []).length +
      (b.elite_affixes || []).length +
      (b.wardens || []).length +
      (b.bosses || []).length;
    let schemaFails = 0;
    if (domainTotals === 0) {
      summary.schema_errors.push("behavioral section contains zero trials");
      schemaFails += 1;
    }
    const microBySource = {};
    for (const r of b.micro_mutations || []) {
      const src = r.source || "unknown";
      if (!microBySource[src]) microBySource[src] = {};
      microBySource[src][r.verdict] = (microBySource[src][r.verdict] || 0) + 1;
    }
    const metaTotal = (b.meta_options || []).length;
    const metaPassed = (b.meta_options || []).filter((r) => r.profile_toggle_ok).length;
    const metaFails = metaTotal - metaPassed;
    const noInputFalsePasses = Number(b.no_input_baseline?.false_passes ?? 0);
    const counts = {
      no_input_baseline: b.no_input_baseline || null,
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
        total: metaTotal,
        passed: metaPassed,
      },
      elite_affixes: {
        total: (b.elite_affixes || []).length,
        verdicts: tallyVerdicts(b.elite_affixes),
        director_default_tier: b.elite_affixes_director_default_tier || null,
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
      defaults.length +
      schemaFails +
      noInputFalsePasses +
      metaFails +
      countFails(b.pilot_abilities) +
      countFails(b.actives) +
      countFails(b.micro_mutations) +
      countFails(b.grapple_mutations) +
      countFails(b.pair_bonds) +
      countFails(b.contracts) +
      countFails(b.elite_affixes) +
      countFails(b.wardens) +
      countFails(b.bosses);
    summary.behavioral = {
      ...counts,
      default_systems: b.default_systems,
      disabled_systems: defaults,
    };
    summary.failures_by_section.behavioral = fails;
    summary.failure_count += fails;
  }

  if (sections.moss) {
    const m = sections.moss;
    const pres =
      m.preservation_checks && typeof m.preservation_checks === "object"
        ? m.preservation_checks
        : {};
    const presList = Object.entries(pres);
    const presFails = presList.filter(([, v]) => !v?.ok).length;
    const allPreservedFlag = m.all_preserved === true;
    const missingChecks = PRESERVED.filter((key) => !Object.hasOwn(pres, key)).length;
    if (missingChecks > 0) {
      summary.schema_errors.push("moss.preservation_checks incomplete");
    }
    const preservationFailed = Math.max(presFails + missingChecks, allPreservedFlag ? 0 : 1);
    const forbidden = FORBIDDEN.reduce(
      (sum, key) => sum + (m.reference_census?.counts?.[key] ?? 1),
      0,
    );
    const wired = m.hybrid_economy_wired?.ok === true;
    const mossFails = preservationFailed + forbidden + Number(!wired);
    const refTotal = m.reference_census?.total_references ?? 0;
    summary.moss = {
      passing: mossFails === 0,
      all_preserved: preservationFailed === 0,
      hybrid_economy_wired: wired,
      forbidden_references: forbidden,
      preservation_passed: presList.length - presFails,
      preservation_failed: preservationFailed,
      reference_total: refTotal,
      reference_counts: m.reference_census?.counts || {},
      reference_files: m.reference_census?.files_count ?? 0,
      files_scanned: m.reference_census?.files_scanned ?? 0,
    };
    summary.failures_by_section.moss = mossFails;
    summary.failure_count += mossFails;
  }

  summary.passing = summary.failure_count === 0 && summary.schema_errors.length === 0;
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

  if (s.schema_errors?.length) {
    lines.push("## Schema & Integrity Errors");
    lines.push("");
    for (const err of s.schema_errors) {
      lines.push(`- ${err}`);
    }
    lines.push("");
  }

  if (s.spatial) {
    const sp = s.spatial;
    lines.push("## 1. Spatial & Blockout Probes");
    lines.push("");
    lines.push(
      `Checked **${sp.spaces_checked}** spaces and actors: pilots=${sp.actors_checked.pilots ?? 0}, enemies=${sp.actors_checked.enemies ?? 0}, wardens=${sp.actors_checked.wardens ?? 0}, bosses=${sp.actors_checked.bosses ?? 0}, actives=${sp.actors_checked.actives ?? 0}, companion_configs=${sp.actors_checked.companion_configs ?? 0}.`,
    );
    const propsTotal = Object.values(sp.park_props_checked || {}).reduce(
      (acc, v) => acc + Number(v || 0),
      0,
    );
    if (propsTotal > 0) {
      lines.push(
        `Scanned **${propsTotal}** placed park prop instances across ${Object.keys(sp.park_props_checked || {}).length} parks (separate from **${sp.anchor_field_markers ?? 0}** structural anchor_field markers).`,
      );
    }
    lines.push("");
    lines.push("| Category | Findings |");
    lines.push("| :--- | ---: |");
    lines.push(
      `| Primitive fallbacks (Box/Cyl/Sphere/Prism/Capsule/CSG + MultiMesh) | ${sp.primitive_fallbacks} |`,
    );
    lines.push(`| Greybox rows & runtime fallbacks | ${sp.greybox_rows} |`);
    lines.push(`| Unallowlisted empty recipes (excluding anchor_field) | ${sp.empty_recipes} |`);
    lines.push(`| Ungrounded / floating props (Jolt downward raycast) | ${sp.floating_props} |`);
    lines.push(`| Detached actor rig pieces | ${sp.detached_rig_pieces} |`);
    lines.push(`| Cross-world W1 asset & enemy leaks in W2/W3 | ${sp.cross_world_leaks} |`);
    lines.push(`| Unresolved sites.json placeholders (Q-P25) | ${sp.sites_issues} |`);
    lines.push(`| Missing/empty world_fx.json & haul_wear.json | ${sp.world_fx_issues} |`);
    lines.push("");
  }

  if (s.behavioral) {
    const b = s.behavioral;
    lines.push(
      `- Default systems: ${b.disabled_systems.length ? "failed " + b.disabled_systems.join(", ") : "PASS"}`,
    );
    const fmt = (obj) =>
      Object.entries(obj || {})
        .map(([k, v]) => `${k}=${v}`)
        .join(", ");
    lines.push("## 2. Behavioral Differential Probes");
    lines.push("");
    if (b.no_input_baseline) {
      lines.push(
        `- No-input baseline control: **${b.no_input_baseline.false_passes} false passes** across ${b.no_input_baseline.slots_tested} slots`,
      );
      lines.push("");
    }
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
      `| Elite affixes (Brute + non-Brute) | ${b.elite_affixes.total} | ${fmt(b.elite_affixes.verdicts)} |`,
    );
    lines.push(
      `| Wardens (counterattacks + ${b.wardens.with_objective_diamond} concrete diamond meshes) | ${b.wardens.total} | ${fmt(b.wardens.verdicts)} |`,
    );
    lines.push(
      `| Bosses (${b.bosses.inherits_stub_boss} stub_boss, ${b.bosses.phase_min_clamped} PHASE_MIN_SECONDS clamped) | ${b.bosses.total} | ${fmt(b.bosses.verdicts)} |`,
    );
    lines.push("");
    if (b.elite_affixes.director_default_tier) {
      const dt = b.elite_affixes.director_default_tier;
      lines.push(
        `- Director default-tier elite affix spawning: Stage 1 (t=0) affixed=${dt.stage1_t0_affixed ? "yes" : "no"}, World 2 (Stage 3) affixed=${dt.world2_stage3_affixed ? "yes" : "no"}`,
      );
      lines.push("");
    }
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
    lines.push("## 3. Moss excision and station economy");
    lines.push(
      `- Forbidden references: ${m.forbidden_references}. Station economy: ${m.hybrid_economy_wired ? "PASS" : "FAIL"}`,
    );
    lines.push("");
    lines.push(
      `- Preservation checks: **${m.all_preserved ? "ALL PASS" : "FAIL"}** (${m.preservation_passed} passed, ${m.preservation_failed} failed)`,
    );
    lines.push(
      `- Live Moss references remaining: **${m.reference_total}** across **${m.reference_files}** files (${m.files_scanned} files scanned)`,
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
  ensureProjectImported(opts.project);
  const revision = gitMetadata(opts.project);
  const godot = requireGodotBinary();
  const targetSections = opts.only ? [opts.only] : SECTIONS;

  const probeResults = await Promise.all(
    targetSections.flatMap((section) =>
      (PARTS[section] ?? [""]).map((part) =>
        runGodotSection({
          godot,
          projectDir: opts.project,
          section,
          part,
          plant: opts.plant,
          limitS: opts.limitS,
        }),
      ),
    ),
  );

  const sections = {};
  const probeMeta = {};
  for (const res of probeResults) {
    sections[res.section] = { ...sections[res.section], ...res.data };
    probeMeta[res.section] = {
      elapsed_ms: Math.max(probeMeta[res.section]?.elapsed_ms ?? 0, res.elapsed_ms),
      stderr_errors: [...(probeMeta[res.section]?.stderr_errors ?? []), ...res.stderr_lines],
    };
  }

  if (sections.moss) {
    sections.moss.reference_census = scanMossReferences(opts.project);
  }

  validateProbeSections(sections, targetSections);

  const report = {
    ...revision,
    schema: 1,
    profile: "default",
    generated_at: new Date().toISOString(),
    only: opts.only || "",
    plant: opts.plant || "",
    elapsed_ms: Date.now() - started,
    probe_meta: probeMeta,
    summary: summarizeReport(sections, { requestedSections: targetSections }),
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
