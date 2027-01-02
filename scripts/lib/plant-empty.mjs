import path from "node:path";

// quirk: The cheapest planted fault: a function the change adds does nothing. A check that is worth its name turns red.

const BLANK = {
  void: "",
  bool: " false",
  int: " 0",
  float: " 0.0",
  String: ' ""',
  StringName: ' &""',
  Array: " []",
  Dictionary: " {}",
};
const BUILT =
  /^(?:Vector[234]i?|Color|Rect2i?|Basis|Quaternion|Transform[23]D|Projection|Plane|AABB|Callable|Signal|RID|NodePath|Packed\w+Array)$/;
const HEAD_GD = /^(?:static )?func (\w+)\(.*\)(?: -> (.+?))?:[ \t]*(?:#.*)?$/gm;
const HEAD_JS =
  /^(?:export )?(?:async )?function (\w+)(?:<[^>\n]+>)?\([\s\S]*?\)(?:: [^\n]+)? \{$/gm;

const isGd = (file) => file.endsWith(".gd");
const heads = (file, text) =>
  isGd(file) || file.endsWith(".mjs") || file.endsWith(".ts")
    ? [...text.matchAll(isGd(file) ? HEAD_GD : HEAD_JS)].map((match) => ({
        name: match[1],
        gives: match[2] ?? "void",
        end: match.index + match[0].length,
      }))
    : [];

export function blankOf(gives) {
  const bare = gives.replace(/\[.*\]$/, "");
  if (bare in BLANK) return BLANK[bare];
  return BUILT.test(bare) ? ` ${bare}()` : " null";
}

// quirk: The functions that the change adds. The ones the test calls by name come first.
export function addedFunctions(files, source) {
  const bare = source.replace(/^\s*(?:#|\/\/).*$/gm, "");
  return files
    .flatMap(({ file, old, now }) => {
      // quirk: two scripts can have a function of the same name; only one that the test loads counts as called.
      const isLoaded = bare.includes(path.posix.basename(file));
      const before = new Set(heads(file, old).map(({ name }) => name));
      return heads(file, now)
        .filter(({ name }) => !before.has(name))
        .map(({ name }) => ({
          file,
          name,
          isNamed: isLoaded && new RegExp(`\\.${name}\\b|\\b${name}\\(`).test(bare),
        }));
    })
    .toSorted((a, b) => Number(b.isNamed) - Number(a.isNamed));
}

export function emptied(file, text, name) {
  const head = heads(file, text).find((row) => row.name === name);
  if (!head) return text;
  // quirk: a bare return makes the rest unreachable, which Godot may refuse to load.
  const stop = isGd(file) ? `\n\tif true:\n\t\treturn${blankOf(head.gives)}` : "\n  return;";
  return text.slice(0, head.end) + stop + text.slice(head.end);
}

// quirk: A script that no longer loads says nothing about the check.
const noticed = (run) =>
  !run.ok && !run.timedOut && !/Parse Error|SyntaxError|Failed to load/.test(run.output ?? "");

// quirk: "deaf" means that each one it calls by name was tried and none was noticed, "none" that there was nothing to ask.
export async function plantEmpty(
  name,
  functions,
  { runOne, plant, log, most = 3, limitMs = Infinity },
) {
  let unnoticed = 0;
  const until = Date.now() + limitMs;
  for (const fault of functions.slice(0, most)) {
    if (Date.now() > until) break;
    const putBack = plant(fault);
    let run;
    try {
      run = await runOne(name);
    } finally {
      putBack();
    }
    if (noticed(run)) {
      log(`  ${name} turns red when ${fault.name}() does nothing`);
      return "red";
    }
    if (!run.ok) continue;
    log(`  ${name} stays green when ${fault.name}() does nothing`);
    if (fault.isNamed) unnoticed++;
  }
  const named = functions.filter((fault) => fault.isNamed).length;
  return named > 0 && unnoticed === named ? "deaf" : "none";
}
