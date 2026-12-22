export const SMALLEST = 0.7;
export const BIGGEST = 1.3;
const LITTER_FILE = "src/presentation/park_props.gd";
export const PARK_FOLDER = "src/world/park/props";

const lineAt = (text, at) => text.slice(0, Math.max(at, 0)).split("\n").length;
const local = (resource) => resource.replace("res://", "");

function litterScales(read) {
  const text = read(LITTER_FILE);
  return ["MIN", "MAX"].map((end) => {
    const found = new RegExp(`LITTER_SCALE_${end}\\s*:?=\\s*([\\d.]+)`).exec(text);
    return found ? Number(found[1]) : 1;
  });
}

function stretched(rel, text) {
  return [...text.matchAll(/"scale"\s*:\s*(-?[\d.]+)/g)]
    .filter((match) => Number(match[1]) < SMALLEST || Number(match[1]) > BIGGEST)
    .map((match) => ({
      rule: "L48",
      rel,
      line: lineAt(text, match.index),
      message: `places a prop at ${match[1]} times the size it was built, so its surface detail no longer fits it. Keep the scale between ${SMALLEST} and ${BIGGEST}, or build the model at the size you want`,
    }));
}

function placedScales(parks, litter) {
  const scales = new Map();
  const add = (kit, kind, variant, ...values) => {
    const key = `${kit} ${kind} ${variant}`;
    scales.set(key, [...(scales.get(key) ?? []), ...values]);
  };
  for (const { data } of parks) {
    for (const template of Object.values(data.templates ?? {}))
      for (const prop of template.props ?? []) add(data.kit, prop.kind, prop.v, prop.scale ?? 1);
    for (const entry of data.litter?.kinds ?? []) add(data.kit, entry.kind, "*", ...litter);
  }
  return scales;
}

function misSized(kit, kitRel, text, scales, sizes) {
  const out = [];
  for (const [kind, row] of Object.entries(JSON.parse(text).kinds)) {
    const real = sizes[kind];
    if (!real) {
      out.push({
        rule: "L48",
        rel: kitRel,
        line: lineAt(text, text.indexOf(`"${kind}"`)),
        unconditional: true,
        message: `builds "${kind}" with no real size to hold it to, which is how a whole park of giant toys got made. Measure or look up the real thing and add it to scripts/prop-real-sizes.json`,
      });
      continue;
    }
    const [low, high, thing] = real;
    for (const [name, variant] of Object.entries(row.variants)) {
      const placed = ["*", name].flatMap((v) => scales.get(`${kit} ${kind} ${v}`) ?? []);
      const used = placed.length ? placed : [1];
      const tallest = variant.height * Math.max(...used);
      const shortest = variant.height * Math.min(...used);
      const over = tallest > high * BIGGEST;
      if (!over && shortest >= low * SMALLEST) continue;
      out.push({
        rule: "L48",
        rel: local(variant.lod[0]),
        line: 1,
        message: `"${kind}" ${name} stands ${(over ? tallest : shortest).toFixed(2)} m in the world, but a real one (${thing}) is ${low} to ${high} m, so it reads as a ${over ? "giant" : "miniature"} toy. Build it at its real size`,
      });
    }
  }
  return out;
}

export function lintPropSizes(parkRels, read, sizes) {
  const parks = parkRels.map((rel) => {
    const text = read(rel);
    return { rel, text, data: JSON.parse(text) };
  });
  if (!parks.length) return [];
  const scales = placedScales(parks, litterScales(read));
  const kits = [...new Set(parks.map((park) => park.data.kit))];
  return [
    ...parks.flatMap((park) => stretched(park.rel, park.text)),
    ...kits.flatMap((kit) => misSized(kit, local(kit), read(local(kit)), scales, sizes)),
  ];
}
