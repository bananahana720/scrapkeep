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

export type ExistsFn = (target: string) => boolean;
export type EnvMap = Readonly<Record<string, string | undefined>>;

export interface ResolveGodotOptions {
  readonly env?: EnvMap;
  readonly platform?: NodeJS.Platform;
  readonly home?: string;
  readonly exists?: ExistsFn;
  readonly fallback?: string;
}

export interface RequireGodotOptions extends ResolveGodotOptions {
  readonly explicitOnly?: boolean;
  readonly errorMessage?: string | null;
}

export interface TestGodotOptions {
  readonly env?: EnvMap;
  readonly exists?: ExistsFn;
  readonly home?: string;
}

export interface TestGodotResult {
  readonly binary: string;
  readonly env: Readonly<Record<string, string>>;
}

export interface BuildStateEnvOptions {
  readonly baseEnv?: EnvMap;
  readonly platform?: NodeJS.Platform;
  readonly subdirs?: readonly string[];
}

export interface LinkTemplatesOptions {
  readonly env?: EnvMap;
  readonly home?: string;
  readonly platform?: NodeJS.Platform;
  readonly exists?: ExistsFn;
  readonly forceLinuxSymlink?: boolean;
}

export interface GodotStateEnvOptions extends BuildStateEnvOptions, LinkTemplatesOptions {
  readonly linkTemplates?: boolean;
}

export interface StrayStateEntry {
  readonly key: string;
  readonly value: string;
}

export function macAppGodot(home: string = os.homedir()): string {
  return path.join(home, "Applications/Godot_4.7.2.app/Contents/MacOS/Godot");
}

export function configuredGodotBin(env: EnvMap = process.env): string | null {
  return env.GODOT_BIN || null;
}

export function resolveGodotBinary(options: ResolveGodotOptions = {}): string {
  const env = options.env ?? process.env;
  const platform = options.platform ?? process.platform;
  const home = options.home ?? os.homedir();
  const exists = options.exists ?? existsSync;
  const fallback = options.fallback ?? RECORDED_LINUX_GODOT;
  const explicit = configuredGodotBin(env);
  if (explicit) return explicit;
  const macCandidate = macAppGodot(home);
  const candidates =
    platform === "darwin"
      ? [macCandidate, CLOUD_LINUX_GODOT, RECORDED_LINUX_GODOT]
      : [CLOUD_LINUX_GODOT, RECORDED_LINUX_GODOT, macCandidate];
  return candidates.find((candidate) => exists(candidate)) ?? fallback;
}

function missingGodotMessage(binary: string | null, custom: string | null): string {
  if (custom) return custom;
  if (binary) return `Godot binary not found at ${binary}; set GODOT_BIN`;
  return "set GODOT_BIN to the Godot 4.7.2 editor";
}

export function requireGodotBinary(options: RequireGodotOptions = {}): string {
  const env = options.env ?? process.env;
  const exists = options.exists ?? existsSync;
  const binary = options.explicitOnly
    ? configuredGodotBin(env)
    : resolveGodotBinary({ ...options, env, exists });
  if (!binary || !exists(binary)) {
    throw new Error(missingGodotMessage(binary, options.errorMessage ?? null));
  }
  return binary;
}

// quirk: On machines where agents work GODOT_BIN names scripts/engine-starter/godot, whose second line names the engine.
export function engineBehind(binary: string): string {
  let file: number | undefined;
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

// quirk: Headless tests and the load check run on the engine from scripts/test-engine/build.sh where it is installed. It
// quirk: starts the game in less time and reports the same. Deleting that file, or SCRAPKEEP_TEST_GODOT=stock, goes back.
// quirk: Imports, exports and drawn runs stay on the stock engine, and so does any GODOT_BIN that is not a stock install.
export function testGodot(stock: string, options: TestGodotOptions = {}): TestGodotResult {
  const env = options.env ?? process.env;
  const exists = options.exists ?? existsSync;
  const home = options.home ?? os.homedir();
  const installs = ["/usr/bin/godot", RECORDED_LINUX_GODOT, CLOUD_LINUX_GODOT, macAppGodot(home)];
  const named = env.SCRAPKEEP_TEST_GODOT;
  const engine = engineBehind(stock);
  const installed = path.join(home, ".cache/scrapkeep-engine/godot-tests");
  const fast = named ?? (installs.includes(engine) && exists(installed) ? installed : "");
  return fast && fast !== "stock"
    ? { binary: fast, env: { SCRAPKEEP_KEEP_PARSERS: "2" } }
    : { binary: stock, env: {} };
}

export function withGodotBin(
  godot: string,
  baseEnv: EnvMap = process.env,
): Record<string, string | undefined> {
  return { ...baseEnv, GODOT_BIN: godot };
}

export function withoutGodotBin(baseEnv: EnvMap = process.env): Record<string, string | undefined> {
  const { GODOT_BIN: _dropped, ...rest } = baseEnv;
  return rest;
}

export function configuredXdgDataHome(env: EnvMap = process.env): string | null {
  return env.XDG_DATA_HOME || null;
}

export function xdgDataHome(env: EnvMap = process.env, home: string = os.homedir()): string {
  return configuredXdgDataHome(env) || path.join(home, ".local/share");
}

export function withXdgDataHome(
  dataHome: string,
  baseEnv: EnvMap = {},
): Record<string, string | undefined> {
  return { ...baseEnv, XDG_DATA_HOME: dataHome };
}

export function isolatedHomeAndDataEnv(
  homeDir: string,
  baseEnv: EnvMap = {},
): Record<string, string | undefined> {
  return { ...baseEnv, HOME: homeDir, XDG_DATA_HOME: homeDir };
}

export function isolatedXdgStateEnv(
  baseEnv: EnvMap,
  stateDir: string,
  platform: NodeJS.Platform = process.platform,
): Record<string, string | undefined> {
  return {
    ...baseEnv,
    ...userDataEnv(path.join(stateDir, "data"), platform, {}),
    XDG_CONFIG_HOME: path.join(stateDir, "config"),
    XDG_CACHE_HOME: path.join(stateDir, "cache"),
  };
}

export function buildGodotStateEnv(
  stateDir: string,
  options: BuildStateEnvOptions = {},
): Record<string, string | undefined> {
  const baseEnv = options.baseEnv ?? {};
  const platform = options.platform ?? process.platform;
  const subdirs = options.subdirs ?? ["data", "config", "cache"];
  return {
    ...baseEnv,
    ...userDataEnv(path.join(stateDir, "data"), platform),
    ...(subdirs.includes("config") ? { XDG_CONFIG_HOME: path.join(stateDir, "config") } : {}),
    ...(subdirs.includes("cache") ? { XDG_CACHE_HOME: path.join(stateDir, "cache") } : {}),
  };
}

export function strayStateDirs(
  env: EnvMap,
  worktree: string,
  home: string = env.HOME ?? "",
): StrayStateEntry[] {
  const allowed = path.join(worktree, "artifacts", "local") + path.sep;
  const pairs: readonly (readonly [string, string])[] = [
    ["XDG_DATA_HOME", ".local/share"],
    ["XDG_CONFIG_HOME", ".config"],
    ["XDG_CACHE_HOME", ".cache"],
  ];
  const out: StrayStateEntry[] = [];
  for (const [key, usual] of pairs) {
    const value = env[key];
    if (!value) continue;
    const dir = path.resolve(value);
    if (dir !== path.join(home, usual) && !dir.startsWith(allowed)) out.push({ key, value });
  }
  return out;
}

export function ensureGodotStateDirs(env: EnvMap): void {
  for (const key of ["XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"]) {
    const dir = env[key];
    if (dir) mkdirSync(dir, { recursive: true });
  }
}

function ensureTemplateSymlink(sourceDir: string, targetParent: string, exists: ExistsFn): void {
  mkdirSync(targetParent, { recursive: true });
  const dst = path.join(targetParent, "export_templates");
  if (!exists(dst)) symlinkSync(sourceDir, dst);
}

export function linkGodotExportTemplates(
  dataDir: string,
  options: LinkTemplatesOptions = {},
): void {
  const env = options.env ?? process.env;
  const home = options.home ?? os.homedir();
  const platform = options.platform ?? process.platform;
  const exists = options.exists ?? existsSync;
  const realTemplates = path.join(xdgDataHome(env, home), "godot/export_templates");
  if (options.forceLinuxSymlink || exists(realTemplates)) {
    ensureTemplateSymlink(realTemplates, path.join(dataDir, "godot"), exists);
  }
  if (platform === "darwin") {
    const macReal = path.join(home, "Library/Application Support/Godot/export_templates");
    if (exists(macReal)) {
      ensureTemplateSymlink(
        macReal,
        path.join(dataDir, "Library/Application Support/Godot"),
        exists,
      );
    }
  }
}

function createSubdirs(stateDir: string, subdirs: readonly string[]): void {
  for (const sub of subdirs) mkdirSync(path.join(stateDir, sub), { recursive: true });
}

export function godotStateEnv(
  stateDir: string,
  options: GodotStateEnvOptions = {},
): Record<string, string | undefined> {
  const subdirs = options.subdirs ?? ["data", "config", "cache"];
  createSubdirs(stateDir, subdirs);
  if (options.linkTemplates) linkGodotExportTemplates(path.join(stateDir, "data"), options);
  return buildGodotStateEnv(stateDir, { ...options, subdirs });
}

export function freshXdgProfileEnv(homeDir: string): Record<string, string> {
  const env: Record<string, string> = { HOME: homeDir };
  const entries: readonly (readonly [string, string])[] = [
    ["XDG_CONFIG_HOME", ".config"],
    ["XDG_DATA_HOME", ".local/share"],
    ["XDG_CACHE_HOME", ".cache"],
    ["XDG_STATE_HOME", ".local/state"],
  ];
  for (const [key, rel] of entries) {
    const target = path.join(homeDir, rel);
    env[key] = target;
    mkdirSync(target, { recursive: true });
  }
  return env;
}
