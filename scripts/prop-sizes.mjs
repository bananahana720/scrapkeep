export const SMALLEST = 0.7;
export const BIGGEST = 1.3;
const LITTER_FILE = "src/presentation/park_props.gd";
export const PARK_FOLDER = "src/world/park/props";
const RECORD = "scripts/prop-size-offenders.json";
const ROUNDING = 0.005;

const lineAt = (text, at) => text.slice(0, Math.max(at, 0)).split("\n").length;
const local = (resource) => resource.replace("res://", "");
const round = (value) => Math.round(value * 100) / 100;
const badness = (factor) => Math.abs(Math.log(factor));

function litterScales(read) {
  const text = read(LITTER_FILE);
  return ["MIN", "MAX"].map((end) => {
    const found = new RegExp(`LITTER_SCALE_${end}\\s*:?=\\s*([\\d.]+)`).exec(text);
    return found ? Number(found[1]) : 1;
  });
}

function stretched({ rel, text, data }) {
  const lines = [...text.matchAll(/"scale"\s*:/g)].map((match) => lineAt(text, match.index));
  const out = [];
  let written = 0;
  for (const [template, { props = [] }] of Object.entries(data.templates ?? {}))
    for (const prop of props) {
      if (prop.scale === undefined) continue;
      const line = lines[written++];
      if (prop.scale >= SMALLEST && prop.scale <= BIGGEST) continue;
      out.push({
        key: `${data.map}/${template}/${prop.kind}/${prop.v}`,
        rel,
        line,
        factor: prop.scale,
        park: data.map,
        kind: prop.kind,
        template,
        message: `places "${prop.kind}" at ${prop.scale} times the size it was built, so its surface detail no longer fits it. Keep the scale between ${SMALLEST} and ${BIGGEST}, or build the model at the size you want`,
      });
    }
  return out;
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

function misSized(kit, text, scales, sizes) {
  const out = [];
  const folder = local(kit).split("/").at(-2);
  for (const [kind, row] of Object.entries(JSON.parse(text).kinds)) {
    const real = sizes[kind];
    if (!real) {
      out.push({
        rel: local(kit),
        line: lineAt(text, text.indexOf(`"${kind}"`)),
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
      const height = over ? tallest : shortest;
      out.push({
        key: `${folder}/${kind}/${name}`,
        rel: local(variant.lod[0]),
        line: 1,
        factor: round(height / (over ? high : low)),
        height: round(height),
        real: [low, high],
        park: `park_${folder}`,
        kind,
        variant: name,
        message: `"${kind}" ${name} stands ${height.toFixed(2)} m in the world, but a real one (${thing}) is ${low} to ${high} m, so it reads as a ${over ? "giant" : "miniature"} toy. Build it at its real size`,
      });
    }
  }
  return out;
}

export function sizeOffences(parkRels, read, sizes) {
  const parks = parkRels.map((rel) => {
    const text = read(rel);
    return { rel, text, data: JSON.parse(text) };
  });
  if (!parks.length) return [];
  const scales = placedScales(parks, litterScales(read));
  const kits = [...new Set(parks.map((park) => park.data.kit))];
  return [
    ...parks.flatMap(stretched),
    ...kits.flatMap((kit) => misSized(kit, read(local(kit)), scales, sizes)),
  ];
}

export function byKey(offences) {
  const out = new Map();
  for (const item of offences.filter((entry) => entry.key)) {
    if (!out.has(item.key)) out.set(item.key, []);
    out.get(item.key).push(item);
  }
  for (const items of out.values()) items.sort((a, b) => badness(b.factor) - badness(a.factor));
  return out;
}

function againstRecord(offences, record) {
  const found = byKey(offences);
  const out = offences.filter((item) => !item.key);
  for (const [key, items] of found) {
    const known = record[key] ?? [];
    const worse = items.filter(
      (item, i) => known[i] === undefined || badness(item.factor) > badness(known[i]) + ROUNDING,
    );
    const now = items.map((item) => item.factor);
    if (worse.length)
      out.push(
        ...worse.map((item) => ({
          ...item,
          message: known.length
            ? `${item.message}. It got worse: ${now.join(", ")} times now, ${known.join(", ")} in ${RECORD}`
            : item.message,
        })),
      );
    else if (
      now.length < known.length ||
      now.some((factor, i) => badness(factor) < badness(known[i]) - ROUNDING)
    )
      out.push({
        ...items[0],
        message: `"${key}" got better: write [${now.join(", ")}] for it in ${RECORD}, so it cannot slip back`,
      });
  }
  for (const key of Object.keys(record))
    if (!found.has(key))
      out.push({
        rel: PARK_FOLDER,
        line: 1,
        message: `"${key}" no longer offends: remove it from ${RECORD}`,
      });
  return out;
}

export function lintPropSizes(parkRels, read, sizes, record = {}) {
  return againstRecord(sizeOffences(parkRels, read, sizes), record).map(
    ({ rel, line, message }) => ({ rule: "L48", rel, line, message, unconditional: true }),
  );
}
