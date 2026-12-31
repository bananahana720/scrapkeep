import path from "node:path";

const GAME = "sketches/core-loop/";
const PICTURE =
  /^assets\/.+\.(?:gdshader|gdshaderinc|glb|png|jpg|webp|svg|exr|hdr|tres|tscn|res|bin|heights|ttf|otf)(?:\.import)?$/;
const SETTINGS = /^(?:main\.tscn|project\.godot)$/;
const SHADER = /^src\/.+\.(?:gdshader|gdshaderinc|tscn|heights)$/;
const DRAWS = /^src\/(?:presentation|ui)\/.+\.gd$/;
const HEARD = /(?:^|[/_])(?:audio|sfx|music|sound|synth|foley|mix|harmony|voice)/;
const COLOURS =
  /\bColor8?\(|set_shader_parameter|\b(?:albedo|emission|modulate|light_energy|light_color)/;
const NOTHING = /^nothing to see, \S+/;
const ROLE_AND_WHAT = /^[^,:]{3,40}[,:]\s*\S+(?:\s+\S+){2,}/;

// quirk: a baked map is a look, because the player sees another place; a bake that changes nothing to see says so in a "Not-looked:" line.
export function isLook(file) {
  const inside = file.startsWith(GAME) ? file.slice(GAME.length) : "";
  if (PICTURE.test(inside) || SHADER.test(inside) || SETTINGS.test(inside)) return true;
  return DRAWS.test(inside) && !HEARD.test(inside);
}

// quirk: code anywhere in the game sets colours, so there the changed lines decide, not the folder.
export function setsColours(old, now) {
  const [before, after] = [old, now].map((text) => new Set(text.split("\n")));
  return [...before.symmetricDifference(after)].some((line) => COLOURS.test(line));
}

export function lookLines({ text, files }) {
  return [...text.matchAll(/^(Not-l|L)ooked: *(\S.*)$/gm)].map(([, kind, say]) => {
    const isSeen = kind === "L";
    const isFull = isSeen ? ROLE_AND_WHAT.test(say) : /\S\s+\S/.test(say);
    return { isSeen, isFull, isNothing: !isSeen && NOTHING.test(say), say: say.trim(), files };
  });
}

function speaksFor({ say, files }, file) {
  if (files.includes(file)) return true;
  return say
    .split(/[\s,;:"'`()]+/)
    .map((word) => word.replace(GAME, "").replace(/\/+$/, ""))
    .some(
      (word) =>
        word === path.posix.basename(file) ||
        (word.startsWith("src/") || word.startsWith("assets/") || word === "src"
          ? `${file}/`.startsWith(`${GAME}${word}/`)
          : false),
    );
}

// quirk: commits come newest first; a line speaks only for what was there when it was written, not for a later change.
export function lineFor(file, commits) {
  const last = commits.findIndex(({ files }) => files.includes(file));
  const upTo = last < 0 ? commits : commits.slice(0, last + 1);
  const lines = upTo.flatMap(lookLines).filter((line) => speaksFor(line, file));
  return lines.find(({ isFull }) => isFull) ?? lines[0] ?? null;
}

const few = (files) => {
  const names = files.slice(0, 4).map((file) => path.posix.basename(file));
  return names.join(", ") + (files.length > 4 ? ` and ${files.length - 4} more` : "");
};

const grouped = (rows) => {
  const by = new Map();
  for (const { file, line } of rows) by.set(line.say, [...(by.get(line.say) ?? []), file]);
  return [...by].map(([say, files]) => `${few(files)}: ${say}`);
};

export function judgeLooks(files, commits, bareCode) {
  const isSeenChange = ({ file, old, now }) => {
    if (!/\.(?:gd|gdshader|gdshaderinc)$/.test(file)) return isLook(file);
    const [before, after] = [bareCode(file, old), bareCode(file, now)];
    if (before === after) return false;
    return isLook(file) || (file.startsWith(`${GAME}src/`) && setsColours(before, after));
  };
  const rows = files
    .filter(isSeenChange)
    .map(({ file }) => ({ file, line: lineFor(file, commits) }));
  const full = rows.filter(({ line }) => line?.isFull);
  const bare = rows.filter(({ line }) => !line?.isFull);
  const nothing = full.filter(({ line }) => line.isNothing);
  const notSeen = full.filter(({ line }) => !line.isSeen && !line.isNothing);
  const says = [
    ...grouped(full.filter(({ line }) => line.isSeen)).map(
      (say) => `says it was looked at: ${say}`,
    ),
    ...grouped(nothing).map((say) => `says there is nothing to see: ${say}`),
    ...grouped(notSeen).map((say) => `not checked by eye: ${say}`),
  ];
  if (bare.length === 0) return { ok: true, says, notSeen: notSeen.length };
  const names = few(bare.map(({ file }) => file));
  const half = bare.find(({ line }) => line);
  const why = half
    ? `"${half.line.say}" does not say who looked and at what`
    : "no commit message says who looked at it since its last change";
  says.push(
    `looked fail: ${names} can change what the player sees, and ${why}. Look at it, then write in a commit message:
  Looked: <role>, <what, and which moments>      Looked: fresh reviewer, lamp.gd before, during and after the flash
  Not-looked: <why>                               Not-looked: this machine cannot draw it
  Not-looked: nothing to see, <why>               Not-looked: nothing to see, only a type
A line speaks for the files of its own commit and for the files or folders it names, as they were then.
These messages are public: a role, never a name or a machine, and nothing of the story.`,
  );
  return { ok: false, says, notSeen: notSeen.length };
}
