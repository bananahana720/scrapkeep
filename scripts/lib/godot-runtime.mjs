import { closeSync, existsSync, mkdirSync, openSync, readSync, symlinkSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { scratchHomeEnv, userDataEnv } from "../godot-home.mjs";

export { scratchHomeEnv, userDataEnv };

export const RECORDED_LINUX_GODOT = path.join(
  os.homedir(),
  ".local/share/godot/4.7.2/Godot_v4.7.2-stable_linux.x86_64",
);
export const CLOUD_LINUX_GODOT = "/opt/scrapkeep-toolchain/Godot_v4.7.2-stable_linux.x86_64";

export function macAppGodot(home = os.homedir()) {
  return path.join(home, "Applications/Godot_4.7.2.app/Contents/MacOS/Godot");
}

export function configuredGodotBin(env = process.env) {
  return env?.GODOT_BIN || null;
}

export function resolveGodotBinary({
  env = process.env,
  platform = process.platform,
  home = os.homedir(),
  exists = existsSync,
  fallback = RECORDED_LINUX_GODOT,
} = {}) {
  const explicit = configuredGodotBin(env);
  if (explicit) return explicit;
  const macCandidate = macAppGodot(home);
  const candidates =
    platform === "darwin"
      ? [macCandidate, CLOUD_LINUX_GODOT, RECORDED_LINUX_GODOT]
      : [CLOUD_LINUX_GODOT, RECORDED_LINUX_GODOT, macCandidate];
  return candidates.find((candidate) => exists(candidate)) ?? fallback;
}

export function requireGodotBinary({
  env = process.env,
  exists = existsSync,
  explicitOnly = false,
  errorMessage = null,
  ...rest
} = {}) {
  const binary = explicitOnly
    ? configuredGodotBin(env)
    : resolveGodotBinary({ env, exists, ...rest });
  if (!binary || !exists(binary)) {
    throw new Error(
      errorMessage ??
        (binary
          ? `Godot binary not found at ${binary}; set GODOT_BIN`
          : "set GODOT_BIN to the Godot 4.7.2 editor"),
    );
  }
  return binary;
}

// quirk: On machines where agents work GODOT_BIN names scripts/engine-starter/godot, whose second line names the engine.
export function engineBehind(binary) {
  let file;
  try {
    file = openSync(binary, "r");
    const start = Buffer.alloc(4096);
    const text = start.toString("utf8", 0, readSync(file, start, 0, start.length, 0));
    return /^#!\/bin\/sh\nengine='([^'\n]+)'\n/.exec(text)?.[1] ?? binary;
  } catch {
    return binary;
  } finally {
    if (file !== undefined) closeSync(file);
  }
}

// quirk: Headless tests and the load check run on the engine from scripts/test-engine/build.sh where it is installed, on
// quirk: GitHub only the affected tests (SCRAPKEEP_TEST_GODOT in ci.yml). Builds before 2 January need the variable. It
// quirk: starts the game in less time and reports the same. Deleting that file, or SCRAPKEEP_TEST_GODOT=stock, goes back.
// quirk: Imports, exports and drawn runs stay on the stock engine, and so does any GODOT_BIN that is not a stock install.
export function testGodot(
  stock,
  { env = process.env, exists = existsSync, home = os.homedir() } = {},
) {
  const installs = ["/usr/bin/godot", RECORDED_LINUX_GODOT, CLOUD_LINUX_GODOT, macAppGodot(home)];
  const named = env.SCRAPKEEP_TEST_GODOT;
  const engine = engineBehind(stock);
  const installed = path.join(home, ".cache/scrapkeep-engine/godot-tests");
  const fast = named ?? (installs.includes(engine) && exists(installed) && installed);
  return fast && fast !== "stock"
    ? { binary: fast, env: { SCRAPKEEP_KEEP_PARSERS: "2" } }
    : { binary: stock, env: {} };
}

export function withGodotBin(godot, baseEnv = process.env) {
  return { ...baseEnv, GODOT_BIN: godot };
}

export function withoutGodotBin(baseEnv = process.env) {
  const { GODOT_BIN: _dropped, ...rest } = baseEnv;
  return rest;
}

export function configuredXdgDataHome(env = process.env) {
  return env?.XDG_DATA_HOME || null;
}

export function xdgDataHome(env = process.env, home = os.homedir()) {
  return configuredXdgDataHome(env) || path.join(home, ".local/share");
}

export function withXdgDataHome(dataHome, baseEnv = {}) {
  return { ...baseEnv, XDG_DATA_HOME: dataHome };
}

export function isolatedHomeAndDataEnv(homeDir, baseEnv = {}) {
  return { ...baseEnv, HOME: homeDir, XDG_DATA_HOME: homeDir };
}

export function isolatedXdgStateEnv(baseEnv, stateDir, platform = process.platform) {
  return {
    ...baseEnv,
    ...userDataEnv(path.join(stateDir, "data"), platform, {}),
    XDG_CONFIG_HOME: path.join(stateDir, "config"),
    XDG_CACHE_HOME: path.join(stateDir, "cache"),
  };
}

export function buildGodotStateEnv(
  stateDir,
  { baseEnv = {}, platform = process.platform, subdirs = ["data", "config", "cache"] } = {},
) {
  return {
    ...baseEnv,
    ...userDataEnv(path.join(stateDir, "data"), platform),
    ...(subdirs.includes("config") ? { XDG_CONFIG_HOME: path.join(stateDir, "config") } : {}),
    ...(subdirs.includes("cache") ? { XDG_CACHE_HOME: path.join(stateDir, "cache") } : {}),
  };
}

export function strayStateDirs(env, worktree, home = env.HOME ?? "") {
  const allowed = path.join(worktree, "artifacts", "local") + path.sep;
  return [
    ["XDG_DATA_HOME", ".local/share"],
    ["XDG_CONFIG_HOME", ".config"],
    ["XDG_CACHE_HOME", ".cache"],
  ]
    .filter(([key, usual]) => {
      const value = env[key];
      if (!value) return false;
      const dir = path.resolve(value);
      return dir !== path.join(home, usual) && !dir.startsWith(allowed);
    })
    .map(([key]) => ({ key, value: env[key] }));
}

export function ensureGodotStateDirs(env) {
  for (const key of ["XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"]) {
    if (env?.[key]) mkdirSync(env[key], { recursive: true });
  }
}

export function linkGodotExportTemplates(
  dataDir,
  {
    env = process.env,
    home = os.homedir(),
    platform = process.platform,
    exists = existsSync,
    forceLinuxSymlink = false,
  } = {},
) {
  const realData = xdgDataHome(env, home);
  const realTemplates = path.join(realData, "godot/export_templates");
  if (forceLinuxSymlink || exists(realTemplates)) {
    const godotData = path.join(dataDir, "godot");
    mkdirSync(godotData, { recursive: true });
    const dst = path.join(godotData, "export_templates");
    if (!exists(dst)) symlinkSync(realTemplates, dst);
  }
  if (platform === "darwin") {
    const macRealTemplates = path.join(home, "Library/Application Support/Godot/export_templates");
    if (exists(macRealTemplates)) {
      const macGodotDir = path.join(dataDir, "Library/Application Support/Godot");
      mkdirSync(macGodotDir, { recursive: true });
      const macDst = path.join(macGodotDir, "export_templates");
      if (!exists(macDst)) symlinkSync(macRealTemplates, macDst);
    }
  }
}

export function godotStateEnv(
  stateDir,
  {
    baseEnv = {},
    platform = process.platform,
    env = process.env,
    home = os.homedir(),
    exists = existsSync,
    linkTemplates = false,
    forceLinuxSymlink = false,
    subdirs = ["data", "config", "cache"],
  } = {},
) {
  for (const sub of subdirs) {
    mkdirSync(path.join(stateDir, sub), { recursive: true });
  }
  const dataDir = path.join(stateDir, "data");
  if (linkTemplates) {
    linkGodotExportTemplates(dataDir, { env, home, platform, exists, forceLinuxSymlink });
  }
  return buildGodotStateEnv(stateDir, { baseEnv, platform, subdirs });
}

export function freshXdgProfileEnv(homeDir) {
  const env = { HOME: homeDir };
  for (const [key, rel] of [
    ["XDG_CONFIG_HOME", ".config"],
    ["XDG_DATA_HOME", ".local/share"],
    ["XDG_CACHE_HOME", ".cache"],
    ["XDG_STATE_HOME", ".local/state"],
  ]) {
    env[key] = path.join(homeDir, rel);
    mkdirSync(env[key], { recursive: true });
  }
  return env;
}
