const WATCH = "src/world/lens_watch.gd";
const PICTURE = "src/presentation/presentation.gd";
// quirk: tools/code_materials.gd writes this list. Nothing in play wears what it holds.
const NOT_WORN = new Set(["assets/generated/code_materials.tres"]);
const SCRIPT_GRAIN =
  /\b(?:TRANSPARENCY_ALPHA_HASH|ALPHA_CUT_HASH)\b|\b(?:transparency|alpha_cut)\s*=\s*3\b(?!\.)/;
const SHADER_GRAIN = /\bALPHA_HASH_SCALE\b/;
const RESOURCE_GRAIN = /^(?:transparency|alpha_cut) = 3$/;
const JOINS = /\bLensWatch\.join\(/;
const LOOKS = /^\t?func _process\(/m;
const AFTER = /^\t*process_priority = LensWatch\.AFTER_LENS(?: \+ \d+)?$/m;
const PARENT = /^extends "res:\/\/([^"]+)"/m;

const blank = (hit) => hit.replace(/[^\n]/g, " ");
const scriptCode = (text) => text.replace(/(^|\s)#[^\n"]*$/gm, blank);
const shaderCode = (text) => text.replace(/\/\*[\s\S]*?\*\/|\/\/[^\n]*/g, blank);

function grainLines(text, pattern) {
  return text.split("\n").flatMap((line, index) => (pattern.test(line) ? [index + 1] : []));
}

export function lintGrain({ files, read, resources }) {
  const out = [];
  const report = (rel, lines) => {
    for (const line of lines)
      out.push({
        rule: "L76",
        rel,
        line,
        message:
          "thins with alpha hash, which is random grain over whatever lies behind it, the ball first. Thin it as one piece through HoopFade (attach_held where somebody else says how much is seen), or use TRANSPARENCY_ALPHA",
        unconditional: true,
      });
  };
  for (const rel of files) {
    if (!/^(?:src|assets)\//.test(rel)) continue;
    const text = read(rel);
    if (rel.endsWith(".gd")) {
      if (/_HASH\b|transparency|alpha_cut/.test(text))
        report(rel, grainLines(scriptCode(text), SCRIPT_GRAIN));
    } else if (text.includes("ALPHA_HASH_SCALE"))
      report(rel, grainLines(shaderCode(text), SHADER_GRAIN));
  }
  for (const { rel, text } of resources) {
    if (/^(?:src|assets)\//.test(rel) && !NOT_WORN.has(rel))
      report(rel, grainLines(text, RESOURCE_GRAIN));
  }
  return out;
}

export function lintLensOrder({ files, read }) {
  const out = [];
  const report = (rel, line, message) =>
    out.push({ rule: "L77", rel, line, message, unconditional: true });
  const has = new Set(files);
  const textOf = (rel) => (has.has(rel) ? read(rel) : "");
  const lens = /^\tprocess_priority = (\d+)$/m.exec(textOf(PICTURE));
  const after = /^const AFTER_LENS := (\d+)$/m.exec(textOf(WATCH));
  if (!lens)
    report(
      PICTURE,
      1,
      "has no line `process_priority = <number>`, so nobody can say what comes after the lens has its place",
    );
  if (!after)
    report(
      WATCH,
      1,
      "has no line `const AFTER_LENS := <number>`, the priority from which the lens has its place",
    );
  if (lens && after && Number(after[1]) <= Number(lens[1]))
    report(
      WATCH,
      textOf(WATCH).slice(0, after.index).split("\n").length,
      `AFTER_LENS is ${after[1]}, but Presentation puts the lens in its place at ${lens[1]}: whatever thins before the lens would look at the place it has left. Take a higher number`,
    );
  const waits = (rel, seen = new Set()) => {
    if (seen.has(rel)) return false;
    seen.add(rel);
    const code = scriptCode(textOf(rel));
    const parent = PARENT.exec(code)?.[1];
    return AFTER.test(code) || (parent !== undefined && waits(parent, seen));
  };
  for (const rel of files) {
    if (!rel.startsWith("src/") || !rel.endsWith(".gd") || rel === WATCH) continue;
    const text = read(rel);
    if (!text.includes("LensWatch.join(")) continue;
    const code = scriptCode(text);
    if (!JOINS.test(code) || !LOOKS.test(code) || waits(rel)) continue;
    report(
      rel,
      code.slice(0, code.search(JOINS)).split("\n").length,
      "watches the lens and looks in every picture, but before the lens has its place, so a thing right before the lens stays solid. Set process_priority = LensWatch.AFTER_LENS",
    );
  }
  return out;
}
