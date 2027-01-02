export const KEEPER = "src/core/picture_layers.gd";

// quirk: an instance made in the same breath is in no lamp's list yet, so its mask can be set as it is. By file, and by
// quirk: what the call names first.
export const JUST_MADE = {
  "src/combat/near_lens.gd": ["drawn"],
};

const SETS = String.raw`(?:<<|>>|\*\*|[-+*/%&|^])?=(?!=)`;
const OF_A_VIEW = new RegExp(String.raw`\.\s*layers\s*${SETS}`);
const OF_ITSELF = new RegExp(String.raw`(?:^|[;:])\s*layers\s*${SETS}`);
const SETTER = /(?<!\bfunc\s+)\bset_layer_mask(?:_value)?\b/;
const SERVER = /\binstance_set_layer_mask\b(?:\s*\(\s*([\w.]+)\s*,)?/;
const BY_NAME =
  /\b(?:set|set_deferred|set_indexed|call|call_deferred|callv)\(\s*[&^]?["'](?:layers|(?:instance_)?set_layer_mask(?:_value)?)["']/;
const FUNC = /^\s*(?:static\s+)?func\s+\w/;
const LOCAL = /\b(?:var|for)\s+layers\b/;
const MEMBER = /^(?:@\w+(?:\([^)]*\))?\s+)*(?:static\s+)?var\s+layers\b/m;

// quirk: a bare `layers` is the view's own only where neither the function nor the script has a variable of that name.
function isVariable(lines, at) {
  for (let from = at; from >= 0; from--) {
    if (LOCAL.test(lines[from])) return true;
    if (!/\bfunc\b/.test(lines[from])) continue;
    let header = lines[from].slice(lines[from].indexOf("func"));
    for (let next = from + 1; next <= at && !header.includes(")"); next++) header += lines[next];
    if (/[(,]\s*layers\b/.test(header.split(")")[0])) return true;
    if (FUNC.test(lines[from])) break;
  }
  return MEMBER.test(lines.join("\n"));
}

const WHY = "Godot then forgets to take the mesh off a lamp beside it and writes into freed memory";
const PRELOAD = `const PictureLayers := preload("res://${KEEPER}")`;

export function lintPictureLayers(rels, read, mask) {
  const out = [];
  for (const rel of rels) {
    if (!/^src\/.*\.gd$/.test(rel) || rel === KEEPER) continue;
    const text = read(rel);
    if (!/\blayers\b|set_layer_mask/.test(text)) continue;
    const raw = text.split("\n");
    const lines = mask(text).split("\n");
    const report = (at, what, instead) =>
      out.push({
        rule: "L82",
        rel,
        line: at + 1,
        message: `${what}: ${WHY}. Write ${instead}, with ${PRELOAD}`,
        unconditional: true,
      });
    lines.forEach((line, at) => {
      if (!/layers|layer_mask|\bset|\bcall/.test(line)) return;
      const server = SERVER.exec(line);
      if (server) {
        if (!JUST_MADE[rel]?.includes(server[1]))
          report(at, "sets an instance's layer mask by itself", "PictureLayers.draw(view, layers)");
      } else if (
        OF_A_VIEW.test(line) ||
        SETTER.test(line) ||
        // quirk: the mask blanks what a string says, so a name in quotes is read from the line as written.
        (BY_NAME.test(raw[at]) && /\b(?:set|call)\w*\(\s*[&^]?["']/.test(line)) ||
        (OF_ITSELF.test(line) && !isVariable(lines, at))
      )
        report(at, "changes a view's layers by itself", "PictureLayers.put(view, layers)");
    });
  }
  return out;
}
