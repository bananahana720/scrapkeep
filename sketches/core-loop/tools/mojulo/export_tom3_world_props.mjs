#!/usr/bin/env node
/**
 * Mint and export the 4 Wave-3 Forge Track 4 Mojulo workbench recipes as lit GLBs.
 * Usage: node sketches/core-loop/tools/mojulo/export_tom3_world_props.mjs [out_dir]
 */
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(HERE, "..", "..", "..", "..");
const OUT_DIR = path.resolve(process.argv[2] || path.join(REPO_ROOT, "artifacts", "local", "tom3_mojulo_raw"));

const RECIPES = [
  "w1_sluice_gauge_tower",
  "w2_dig_bore_thumper",
  "w3_highdraft_wind_pylon",
  "ally_clamp_shackle",
];

fs.mkdirSync(OUT_DIR, { recursive: true });

function runMojulo(tool, jsonArg) {
  const env = {
    ...process.env,
    MOJULO_MCP_TOOL_TIMEOUT_MS: "600000",
  };
  const out = execFileSync(
    "nice",
    ["-n", "10", "npx", "-y", "mojulo@3.0.0", "call", tool, "--json", jsonArg],
    { encoding: "utf8", env, stdio: ["ignore", "pipe", "pipe"] }
  );
  const idx = out.indexOf("{");
  if (idx < 0) throw new Error(`No JSON in mojulo ${tool} output:\n${out}`);
  return out.slice(idx);
}

for (const name of RECIPES) {
  const recipePath = path.join(HERE, `${name}.json`);
  console.log(`[mojulo] minting ${name} from ${recipePath}`);
  const mintRaw = runMojulo("mint_solid", `@${recipePath}`);
  const refMatch = mintRaw.match(/"ref"\s*:\s*"([^"]+)"/);
  if (!refMatch) {
    throw new Error(`Could not find ref in mint_solid output for ${name}:\n${mintRaw.slice(0, 800)}`);
  }
  const ref = refMatch[1];
  console.log(`[mojulo] ${name} -> ref=${ref}`);

  const exportArgs = JSON.stringify({ ref, format: "glb", lit: true, write: true });
  const expRaw = runMojulo("export_model", exportArgs);
  const exp = JSON.parse(expRaw);
  const srcPath = exp.path || exp.result?.path;
  if (!srcPath || !fs.existsSync(srcPath)) {
    throw new Error(`export_model did not produce a GLB path for ${name}:\n${expRaw.slice(0, 800)}`);
  }
  const dstPath = path.join(OUT_DIR, `${name}.glb`);
  fs.copyFileSync(srcPath, dstPath);
  const sizeKb = (fs.statSync(dstPath).size / 1024).toFixed(1);
  console.log(`[mojulo] exported ${dstPath} (${sizeKb} KB)`);
}
