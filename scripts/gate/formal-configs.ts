import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { REPO_ROOT } from "../lib/cli.ts";

export const FORMAL_CONFIGS_REL = "scripts/gate/formal-configs.json";

export interface FormalConfigVariant {
  readonly specification?: string;
  readonly overrides?: Readonly<Record<string, string | null>>;
  readonly constraint?: string;
  readonly invariants?: readonly string[];
  readonly properties?: readonly string[];
}

export interface FormalModelConfigs {
  readonly spec: string;
  readonly specification: string;
  readonly constants: Readonly<Record<string, string>>;
  readonly constraint?: string;
  readonly configs: Readonly<Record<string, FormalConfigVariant>>;
}

export type FormalConfigsCatalog = Readonly<Record<string, FormalModelConfigs>>;

export interface ResolvedFormalConfig {
  readonly modelId: string;
  readonly spec: string;
  readonly cfgName: string;
  readonly text: string;
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function isStringMap(value: unknown): value is Record<string, string> {
  if (!isRecord(value)) return false;
  return Object.values(value).every((entry) => typeof entry === "string");
}

function isOverrideMap(value: unknown): value is Record<string, string | null> {
  if (!isRecord(value)) return false;
  return Object.values(value).every((entry) => entry === null || typeof entry === "string");
}

function isStringArray(value: unknown): value is string[] {
  return Array.isArray(value) && value.every((entry) => typeof entry === "string");
}

function isOptionalString(value: unknown): boolean {
  return value === undefined || typeof value === "string";
}

function isConfigVariant(value: unknown): value is FormalConfigVariant {
  if (!isRecord(value)) return false;
  const stringsOk = isOptionalString(value.specification) && isOptionalString(value.constraint);
  const listsOk =
    (value.invariants === undefined || isStringArray(value.invariants)) &&
    (value.properties === undefined || isStringArray(value.properties));
  const overridesOk = value.overrides === undefined || isOverrideMap(value.overrides);
  return stringsOk && listsOk && overridesOk;
}

function isModelConfigs(value: unknown): value is FormalModelConfigs {
  if (!isRecord(value)) return false;
  if (typeof value.spec !== "string" || typeof value.specification !== "string") return false;
  if (!isStringMap(value.constants)) return false;
  if (!isOptionalString(value.constraint) || !isRecord(value.configs)) return false;
  return Object.values(value.configs).every(isConfigVariant);
}

export function loadFormalConfigs(root: string = REPO_ROOT): FormalConfigsCatalog {
  const abs = path.join(root, FORMAL_CONFIGS_REL);
  const parsed: unknown = JSON.parse(readFileSync(abs, "utf8"));
  if (!isRecord(parsed)) {
    throw new Error(`${FORMAL_CONFIGS_REL} must be a JSON object`);
  }
  const catalog: Record<string, FormalModelConfigs> = {};
  for (const [id, entry] of Object.entries(parsed)) {
    if (!isModelConfigs(entry)) {
      throw new Error(`${FORMAL_CONFIGS_REL}: invalid model entry "${id}"`);
    }
    catalog[id] = entry;
  }
  return catalog;
}

function renderConstantLines(
  base: Readonly<Record<string, string>>,
  overrides: Readonly<Record<string, string | null>>,
): string[] {
  const lines: string[] = [];
  for (const [key, val] of Object.entries(base)) {
    const resolved = Object.hasOwn(overrides, key) ? overrides[key] : val;
    if (resolved !== null && resolved !== undefined) lines.push(`  ${key} = ${resolved}`);
  }
  for (const [key, val] of Object.entries(overrides)) {
    if (!Object.hasOwn(base, key) && val !== null) lines.push(`  ${key} = ${val}`);
  }
  return lines;
}

export function renderFormalConfig(
  model: FormalModelConfigs,
  variant: FormalConfigVariant,
): string {
  const lines: string[] = [
    `SPECIFICATION ${variant.specification ?? model.specification}`,
    "CONSTANTS",
    ...renderConstantLines(model.constants, variant.overrides ?? {}),
  ];
  const constraint = variant.constraint ?? model.constraint;
  if (constraint) lines.push(`CONSTRAINT ${constraint}`);
  if (variant.invariants?.length) lines.push(`INVARIANTS ${variant.invariants.join(" ")}`);
  if (variant.properties?.length) lines.push(`PROPERTIES ${variant.properties.join(" ")}`);
  return `${lines.join("\n")}\n`;
}

export function resolveFormalConfig(
  cfgName: string,
  catalog: FormalConfigsCatalog = loadFormalConfigs(),
): ResolvedFormalConfig | null {
  for (const [modelId, model] of Object.entries(catalog)) {
    const variant = model.configs[cfgName];
    if (variant) {
      return { modelId, spec: model.spec, cfgName, text: renderFormalConfig(model, variant) };
    }
  }
  return null;
}

export function renderFormalConfigByName(
  cfgName: string,
  catalog: FormalConfigsCatalog = loadFormalConfigs(),
): string {
  const found = resolveFormalConfig(cfgName, catalog);
  if (!found) throw new Error(`unknown formal config "${cfgName}" in ${FORMAL_CONFIGS_REL}`);
  return found.text;
}

export function listFormalConfigs(
  catalog: FormalConfigsCatalog = loadFormalConfigs(),
): ResolvedFormalConfig[] {
  const out: ResolvedFormalConfig[] = [];
  for (const [modelId, model] of Object.entries(catalog)) {
    for (const [cfgName, variant] of Object.entries(model.configs)) {
      out.push({ modelId, spec: model.spec, cfgName, text: renderFormalConfig(model, variant) });
    }
  }
  return out.toSorted((a, b) => a.cfgName.localeCompare(b.cfgName));
}

export function readOrRenderFormalConfig(
  cfgName: string,
  options: {
    readonly root?: string;
    readonly modelsDir?: string;
    readonly catalog?: FormalConfigsCatalog;
  } = {},
): string | null {
  if (options.modelsDir) {
    const onDisk = path.join(options.modelsDir, cfgName);
    if (existsSync(onDisk)) return readFileSync(onDisk, "utf8");
  }
  const root = options.root ?? REPO_ROOT;
  const catalog =
    options.catalog ??
    (existsSync(path.join(root, FORMAL_CONFIGS_REL)) ? loadFormalConfigs(root) : null);
  return catalog ? (resolveFormalConfig(cfgName, catalog)?.text ?? null) : null;
}
