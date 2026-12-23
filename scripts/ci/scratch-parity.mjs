import { spawn } from "node:child_process";
import { mkdtempSync, readFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { DEFAULT_PROJECT, mergeSectionParts, SECTION_PARTS } from "../alpha-completeness-gate.mjs";
import { godotStateEnv } from "../lib/godot-runtime.mjs";

const PLANT = "behav_placebo_flash,behav_dead_mutation,behav_boss_stub,behav_boss_phase_clamp";
const probe = (part) =>
  new Promise((resolve, reject) => {
    const dir = mkdtempSync(path.join(os.tmpdir(), "parity-"));
    const out = path.join(dir, "out.json");
    const args = [
      "--headless",
      "--fixed-fps",
      "60",
      "--audio-driver",
      "Dummy",
      "--path",
      DEFAULT_PROJECT,
    ];
    args.push("--script", "res://tools/alpha_completeness_probe.gd", "--", "--only=behavioral");
    args.push(`--out=${out}`, `--plant=${PLANT}`, ...(part ? [`--part=${part}`] : []));
    const child = spawn(process.env.GODOT_BIN, args, {
      env: godotStateEnv(dir, { baseEnv: process.env }),
      stdio: "ignore",
    });
    child.on("error", reject);
    child.on("close", (code) => {
      if (code !== 0) return reject(new Error(`${part || "whole"} exited ${code}`));
      const { elapsed_ms, sections } = JSON.parse(readFileSync(out, "utf8"));
      console.log(`${part || "whole"}: ${elapsed_ms} ms`);
      resolve({
        section: "behavioral",
        part,
        elapsed_ms,
        stderr_lines: [],
        data: sections.behavioral,
      });
    });
  });
const [whole, ...parts] = await Promise.all(["", ...SECTION_PARTS.behavioral].map(probe));
const a = whole.data;
const b = mergeSectionParts(parts).get("behavioral").data;
const flat = (v, at = "", out = new Map()) => {
  if (v && typeof v === "object") {
    if (Array.isArray(v)) out.set(`${at}.length`, v.length);
    for (const [k, x] of Object.entries(v)) flat(x, `${at}.${k}`, out);
  } else out.set(at, v);
  return out;
};
const [fa, fb] = [flat(a), flat(b)];
const diff = [...new Set([...fa.keys(), ...fb.keys()])].filter((k) => fa.get(k) !== fb.get(k));
const key = /verdict|\.length|_id$|\.id$|passes|tested|default_systems|clamped|inherits/;
const hard = diff.filter((k) => key.test(k));
console.log(
  `${fa.size} values, ${diff.length} differ, ${hard.length} of them verdicts, ids or counts`,
);
for (const k of [...hard, ...diff.filter((x) => !hard.includes(x))].slice(0, 80))
  console.log(`DIFF ${k}: whole ${JSON.stringify(fa.get(k))} parts ${JSON.stringify(fb.get(k))}`);
process.exit(hard.length ? 1 : 0);
