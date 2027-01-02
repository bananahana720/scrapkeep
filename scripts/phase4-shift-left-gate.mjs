import { statSync, readFileSync } from "node:fs";
import { join, matchesGlob } from "node:path";
import { REPO_ROOT, isMain, parseCliArgs, writeJsonAtomic } from "./lib/cli.ts";
import { gitExec } from "./lib/git.ts";
import { formatProcessFailure, withGodotRunSync } from "./lib/godot-runner.ts";

export const contractPath = join(REPO_ROOT, "scripts/phase4-shift-left.contract.json");
const baseline = "scripts/sketch-lint.baseline.json";
const registry = "sketches/core-loop/src/core/content_registry.gd";
const read = (path) => JSON.parse(readFileSync(path, "utf8"));
const ranges = {
  "4.1A": ["SYS", 1, 6],
  "4.1B": ["UI", 1, 7],
  4.2: ["SYS", 7, 10],
  4.3: ["WORLD", 1, 6],
  4.4: ["ENC", 1, 5],
};

export function select(contract, slice) {
  const { schema, requirements, slices } = contract;
  if (schema !== "scrapkeep-phase4-shift-left-contract/1" || !Array.isArray(requirements))
    throw new Error("invalid Phase 4 contract");
  if (slice !== "all" && !Object.hasOwn(ranges, slice)) throw new Error("unknown slice");
  const keys = new Set();
  for (const [name, [group, first, last]] of Object.entries(ranges)) {
    const fence = slices[name];
    for (const field of ["owned_files", "owned_test_globs"]) {
      const paths = fence?.[field];
      const prefix = field === "owned_files" ? "src/" : "tests/";
      if (
        !Array.isArray(paths) ||
        !paths.length ||
        paths.some(
          (p) =>
            !p.startsWith("sketches/core-loop/" + prefix) || p.includes("..") || p.includes("**"),
        )
      )
        throw new Error("invalid fence for " + name);
    }
    for (let n = first; n <= last; n++) {
      const id = "P4-" + group + "-" + String(n).padStart(2, "0");
      const row = requirements.find((r) => r.id === id);
      if (
        row?.slice !== name ||
        typeof row.probe_key !== "string" ||
        !/^[a-z][a-z_0-9]+$/.test(row.probe_key) ||
        keys.has(row.probe_key)
      )
        throw new Error("missing or invalid requirement " + id);
      keys.add(row.probe_key);
    }
  }
  if (requirements.length !== keys.size) throw new Error("extra requirements");
  return requirements.filter((r) => slice === "all" || r.slice === slice);
}

export function verifyReceipt(receipt) {
  const deferred = receipt.selection?.deferred_to_full_gate;
  const clear = (value) => value === 0 || (Array.isArray(value) && !value.length);
  if (
    receipt.ok !== true ||
    !clear(receipt.flaky) ||
    !clear(receipt.deferred === undefined ? deferred : receipt.deferred) ||
    (deferred !== undefined && !clear(deferred)) ||
    ("ledger_flaky" in receipt && !clear(receipt.ledger_flaky))
  )
    throw new Error("failed, incomplete, deferred or flaky fast receipt");
}

export function checkBaseline(before, after, path = baseline) {
  if (Array.isArray(after)) {
    const allowed = Array.isArray(before) ? [...before] : [];
    for (const entry of after) {
      const index = allowed.indexOf(entry);
      if (index < 0) throw new Error("baseline increase " + path + " " + entry);
      allowed.splice(index, 1);
    }
  } else if (after && typeof after === "object") {
    for (const [key, value] of Object.entries(after))
      checkBaseline(before?.[key], value, path + "." + key);
  } else if (!Number.isSafeInteger(after) || after < 0 || after > (before ?? 0)) {
    throw new Error("baseline increase or invalid count " + path);
  }
}

export function checkBase(base, fence, cwd = REPO_ROOT) {
  if (!/^[a-f0-9]{7,40}$/i.test(base)) throw new Error("expected base SHA");
  const git = (args) => gitExec(args, { cwd, trim: false });
  const dirty = git(["status", "--porcelain", "-z", "--untracked-files=all", "--no-renames"]);
  for (const entry of dirty.split("\0")) {
    if (entry && entry.slice(3) !== ".claude/settings.json")
      throw new Error("dirty tree: " + entry);
  }
  const paths = git(["diff", "--no-renames", "--name-only", "-z", base + "..HEAD", "--"]);
  for (const path of paths.split("\0").filter(Boolean)) {
    if (path === baseline)
      checkBaseline(...[base, "HEAD"].map((ref) => JSON.parse(git(["show", ref + ":" + path]))));
    if (
      path === ".claude/settings.json" ||
      (fence &&
        path !== registry &&
        !fence.owned_files.includes(path) &&
        !fence.owned_test_globs.some((g) => matchesGlob(path, g)))
    )
      throw new Error("outside file fence: " + path);
  }
}

export function verifyReport(expected, report, red) {
  if (!Array.isArray(report.registry_errors) || report.registry_errors.length)
    throw new Error("content registry: " + JSON.stringify(report.registry_errors));
  const pending = new Map(expected.map((r) => [r.id, r.probe_key]));
  const failed = [];
  for (const { id, probe_key, passed, checks, detail } of report.results) {
    if (
      !pending.has(id) ||
      pending.get(id) !== probe_key ||
      typeof passed !== "boolean" ||
      !detail ||
      typeof detail !== "object" ||
      Array.isArray(detail) ||
      !Array.isArray(checks) ||
      !checks.length ||
      checks.some((key) => typeof detail[key] !== "boolean") ||
      passed !== checks.every((key) => detail[key])
    )
      throw new Error("unexpected or incomplete evidence: " + id);
    pending.delete(id);
    if (passed === red) failed.push(id + " " + JSON.stringify(detail));
  }
  if (pending.size) throw new Error("missing " + [...pending.keys()].join(", "));
  if (failed.length) throw new Error("unexpected results\n" + failed.join("\n"));
}

export function checkImports(root) {
  if (
    !statSync(join(root, "sketches/core-loop/.godot/imported"), {
      throwIfNoEntry: false,
    })?.isDirectory()
  )
    throw new Error("Missing Godot imports. Run node scripts/import-stamp.mjs import");
}

const LEAK_OR_ERROR_RE =
  /ERROR:|SCRIPT ERROR|ObjectDB instances? (?:leaked|(?:was|were) leaked)|(?:was|were) leaked at exit/i;

export function checkRun(run) {
  const isTyped = typeof run.ok === "boolean";
  const stdout = isTyped ? (run.kind === "spawn_error" ? "" : run.stdout) : run.stdout;
  const stderr = isTyped ? (run.kind === "spawn_error" ? "" : run.stderr) : run.stderr;
  const log = stdout + "\n" + stderr;
  const failed = isTyped ? !run.ok : Boolean(run.error) || run.status !== 0;
  if (failed || LEAK_OR_ERROR_RE.test(log)) {
    const why = isTyped ? (run.ok ? 0 : formatProcessFailure(run)) : (run.error ?? run.status);
    throw new Error("Godot probe failed " + why + "\n" + log);
  }
}

function probe(slice) {
  checkImports(REPO_ROOT);
  return withGodotRunSync({ label: "phase4-shift-left", keep: false, cleanup: "always" }, (ctx) => {
    const out = join(ctx.stateDir, "report.json");
    const run = ctx.runSync(
      [
        "--headless",
        "--path",
        join(REPO_ROOT, "sketches/core-loop"),
        "--script",
        "res://tools/phase4_experience_probe.gd",
        "--",
        "--slice=" + slice,
        "--out=" + out,
      ],
      { timeoutMs: 90000, killSignal: "SIGKILL" },
    );
    checkRun(run);
    return read(out);
  });
}

export function main(argv, run = probe) {
  const { values } = parseCliArgs(argv, {
    values: ["contract", "slice", "base", "verify-receipt", "out"],
    flags: ["expect-red"],
  });
  const { slice = "all", base, out } = values;
  const contract = read(values.contract ?? contractPath);
  const rows = select(contract, slice);
  if (base) checkBase(base, contract.slices[slice]);
  if (values["verify-receipt"]) verifyReceipt(read(values["verify-receipt"]));
  const report = run(slice);
  if (out) writeJsonAtomic(out, report);
  verifyReport(rows, report, values["expect-red"]);
  return (
    slice + " " + rows.length + "/" + rows.length + (values["expect-red"] ? " red" : " passed")
  );
}

if (isMain(import.meta.url)) {
  try {
    console.log(main(process.argv.slice(2)));
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
