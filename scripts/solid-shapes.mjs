import { createHash } from "node:crypto";
import { existsSync, readdirSync, readFileSync } from "node:fs";
import path from "node:path";
import { gitOptional } from "./lib/git.mjs";

const PARKS = "src/world/park";
const RECIPES = `${PARKS}/park_recipes.gd`;
const TABLE = `${PARKS}/anchors/anchor_fit.json`;
const MODELS = "assets/models/park";
const ISLE_ROCK = `${MODELS}/landmark_sky_island.glb`;
const ISLE_TEST = "tests/isle_tip_solid_test.gd";
const ISLE_PARTNERS = [`${MODELS}/landmark_sky_island_tip.glb`, ISLE_TEST];

const quoted = (text) => [...(text ?? "").matchAll(/"([^"]+)"/g)].map((found) => found[1]);
const constant = (text, name, close) =>
  new RegExp(`^const ${name} := [[{]([\\s\\S]*?)${close}`, "m").exec(text)?.[1];

export function anchorKits(recipes) {
  const overrides = {};
  const block = constant(recipes, "ANCHOR_VISUAL_OVERRIDES", "\\n\\}") ?? "";
  for (const [, kit, list] of block.matchAll(/"(\w+)":\s*\[([^\]]*)\]/g))
    overrides[kit] = quoted(list).map((file) => file.replace("res://", ""));
  const hulls = /^static func anchor_hulls\(.*?(?=^(?:static )?func |(?![\s\S]))/ms.exec(recipes);
  return {
    kits: quoted(constant(recipes, "ANCHOR_KITS", "\\]")),
    variants: quoted(constant(recipes, "ANCHOR_VARIANTS", "\\]")),
    overrides,
    hullsFromDrawn: Boolean(hulls?.[0].includes("_anchor_visual_path(")),
  };
}

function posts(sketchDir, kits) {
  const found = new Map();
  const files = readdirSync(path.join(sketchDir, PARKS))
    .filter((name) => /^park_(?!test\.).*\.json$/.test(name))
    .sort();
  for (const name of files) {
    const text = readFileSync(path.join(sketchDir, PARKS, name), "utf8");
    const walk = (node) => {
      if (!node || typeof node !== "object") return;
      if (kits.includes(node.recipe) && Array.isArray(node.size)) {
        const key = `${node.recipe} ${node.size[1]}`;
        if (!found.has(key)) {
          const at = text.split("\n").findIndex((line) => line.includes(`"id": "${node.id}"`));
          found.set(key, {
            kit: node.recipe,
            size: node.size[1],
            ids: [],
            file: `${PARKS}/${name}`,
            line: at + 1 || 1,
          });
        }
        found.get(key).ids.push(node.id);
      }
      Object.values(node).forEach(walk);
    };
    walk(JSON.parse(text));
  }
  return [...found.values()];
}

export function anchorFindings(sketchDir) {
  const at = (rel) => path.join(sketchDir, rel);
  if (!existsSync(at(TABLE)) || !existsSync(at(RECIPES))) return [];
  const table = JSON.parse(readFileSync(at(TABLE), "utf8"));
  const { kits, variants, overrides, hullsFromDrawn } = anchorKits(
    readFileSync(at(RECIPES), "utf8"),
  );
  const rows = posts(sketchDir, kits);
  const used = new Set(rows.map((row) => row.kit));
  const found = [];
  const say = (file, message, line = 1) => found.push({ file, line, message });
  const rebuild =
    "rebuild the table (tools/blender/park/anchor_fit.py says how) and run tests/park_anchors_test.gd";
  for (const kit of kits) {
    variants.forEach((variant, index) => {
      const key = `${kit}_${variant}`;
      const own = `${MODELS}/${key}.glb`;
      const drawn = overrides[kit]?.[index % overrides[kit].length] ?? own;
      const solid = hullsFromDrawn ? drawn : own;
      if (used.has(kit) && drawn !== solid)
        say(
          drawn,
          `park posts draw this model, but their solid is made from ${own} (${RECIPES} ANCHOR_VISUAL_OVERRIDES)`,
        );
      const measured = table.glbs?.[key];
      if (!measured) {
        if (used.has(kit)) say(drawn, `drawn, but has no row in ${TABLE}: ${rebuild}`);
        return;
      }
      const now =
        existsSync(at(solid)) &&
        createHash("sha256")
          .update(readFileSync(at(solid)))
          .digest("hex");
      if (now !== measured)
        say(
          solid,
          `the solid shape in ${TABLE} was measured from another version of this model: ${rebuild}`,
        );
    });
  }
  for (const { kit, size, ids, file, line } of rows) {
    const fitted = variants.every((variant) =>
      (table.fits?.[`${kit}_${variant}`] ?? []).some((fit) => Math.abs(fit.size - size) < 1e-6),
    );
    const seen = (table.measured?.[kit] ?? []).some((value) => Math.abs(value - size) < 1e-6);
    if (!fitted && !seen)
      say(
        file,
        `${ids.length} ${kit} post(s) of height ${size} (${ids.slice(0, 3).join(", ")}) have no row in ${TABLE} and it was not measured at that height: ${rebuild}`,
        line,
      );
  }
  return found;
}

export function isleFindings(sketchDir) {
  const git = (...args) => gitOptional(args, { cwd: sketchDir }) ?? "";
  if (!existsSync(path.join(sketchDir, ISLE_TEST)) || !git("ls-files", "--", ISLE_ROCK)) return [];
  const dirty = (files) => Boolean(git("status", "--porcelain", "--", ...files));
  let alone;
  if (dirty([ISLE_ROCK])) alone = !dirty(ISLE_PARTNERS);
  else {
    const last = git("log", "-1", "--format=%H", "--", ISLE_ROCK);
    alone =
      Boolean(last) &&
      !git("log", "-1", "--format=%H", `${last}^!`, "--", ...ISLE_PARTNERS) &&
      !git("log", "-1", "--format=%H", `${last}..HEAD`, "--", ...ISLE_PARTNERS);
  }
  if (!alone) return [];
  return [
    {
      file: ISLE_ROCK,
      line: 1,
      message: `the Hanging Isle's rock changed without ${ISLE_PARTNERS.join(" or ")}: run that test and make the tip fit the rock`,
    },
  ];
}

export const solidShapeFindings = (sketchDir) => [
  ...anchorFindings(sketchDir),
  ...isleFindings(sketchDir),
];
