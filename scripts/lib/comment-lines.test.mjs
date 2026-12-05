import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { KINDS, MACHINE_PREFIXES, codeOf, judgedKind, readComments } from "./comment-lines.mjs";
import { REPO_ROOT, git } from "./git.mjs";
import { batchable, isSolo } from "./godot-test-runner.mjs";

function texts(source, kind) {
  const judged = readComments(source, kind);
  assert.equal(judged.refused, null, `refused: ${judged.refused}`);
  return judged.comments.map((comment) => comment.text);
}

function only(source, kind) {
  const { comments, refused } = readComments(source, kind);
  assert.equal(refused, null, `refused: ${refused}`);
  assert.equal(comments.length, 1, JSON.stringify(comments));
  return comments[0];
}

function readerProblem(row, root = REPO_ROOT) {
  let source;
  try {
    source = readFileSync(path.join(root, row.reader), "utf8");
  } catch (error) {
    return `${row.reader} cannot be read (${error.code})`;
  }
  if (source === "") return `${row.reader} is empty`;
  const declaration = {
    ".mjs": `function ${row.fn}(`,
    ".gd": `func ${row.fn}(`,
    ".json": `"${row.fn}":`,
  }[path.extname(row.reader)];
  if (!declaration) return `${row.reader} is no kind of reader this check knows`;
  if (!source.includes(declaration)) return `${row.reader} no longer holds ${row.fn}`;
  if (!source.includes(row.needle)) return `${row.reader} no longer reads ${row.prefix}`;
  return null;
}

test("every machine-read prefix still has its reader in the tree", () => {
  assert.ok(MACHINE_PREFIXES.length > 0);
  for (const row of MACHINE_PREFIXES) assert.equal(readerProblem(row), null, row.prefix);
});

test("the reader check fails on a missing reader file, a missing function and a missing needle", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-comment-readers-"));
  try {
    writeFileSync(path.join(dir, "reader.mjs"), "export function look(text) {\n  return 1;\n}\n");
    writeFileSync(path.join(dir, "empty.gd"), "");
    const row = { prefix: "# x:", reader: "reader.mjs", fn: "look", needle: '"# x:"' };
    assert.match(readerProblem({ ...row, reader: "gone.mjs" }, dir), /cannot be read \(ENOENT\)/);
    assert.match(readerProblem({ ...row, reader: "empty.gd" }, dir), /is empty/);
    assert.match(readerProblem({ ...row, fn: "other" }, dir), /no longer holds other/);
    assert.match(readerProblem(row, dir), /no longer reads # x:/);
    assert.match(readerProblem({ ...row, reader: "." }, dir), /cannot be read/);
    assert.equal(readerProblem({ ...row, needle: "return 1" }, dir), null);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("every machine prefix reads as machine in each kind it names, with its reader", () => {
  const samples = {
    "#!": "#!/usr/bin/env node\nconst a = 1;\n",
    "# smoke:": "# smoke: solo\nextends SceneTree\n",
    "# lint:": "var s := randi() # lint: session seed\n",
    "# fast-lane sources:": "# fast-lane sources: res://src/game.gd\n",
    "# --- P-C": "\t# --- P-C Sable entries ---\n",
    "# --- end": "\t# --- end Sable ---\n",
    "// oxlint-disable": "// oxlint-disable-next-line some/rule -- reason\nf();\n",
  };
  for (const row of MACHINE_PREFIXES) {
    assert.ok(samples[row.prefix], `a sample for ${row.prefix}`);
    for (const kind of row.kinds) {
      const comment = only(samples[row.prefix], kind);
      assert.equal(comment.class, "machine", `${row.prefix} in ${kind}`);
      assert.equal(comment.reader, row);
    }
  }
});

test("a shebang counts only on the first line, and a lookalike prefix is other", () => {
  assert.deepEqual(texts("const a = 1;\n#!/usr/bin/env node\n", ".mjs"), []);
  assert.equal(only("# smokey: no\n", ".gd").class, "other");
  assert.equal(only("# --- a banner ---\n", ".gd").class, "other");
  assert.equal(only("// smoke: solo\n", ".mjs").class, "other");
  assert.equal(only("# oxlint-disable x\n", ".gd").class, "other");
});

test("GDScript strings of every form are text, not comments", () => {
  const source = [
    'var a := "double # not"',
    "var b := 'single # not'",
    'var c := """triple',
    "# still text",
    '"""',
    "var d := '''triple",
    "# text",
    "'''",
    'var e := r"raw # not \\" still raw # not"',
    'var f := &"name # not"',
    'var g := ^"node/path#not"',
    'var h := "escaped \\" # not"',
    "var i := 'it\\'s # not'",
    'var colour := Color("#ff0000")',
    'var j := $"Some#Node"',
    "",
  ].join("\n");
  assert.deepEqual(texts(source, ".gd"), []);
});

test("GDScript trailing comments, comments in a multi-line array and a # in a string before a comment", () => {
  const source = [
    "extends Node",
    "",
    "var x := 1 # trailing note",
    "var rows := [",
    "\t1, # first",
    "\t# inside the array",
    '\t"#2",',
    "]",
    'var s := "#a" # after a string with a hash',
    "\t# indented whole line",
    "",
  ].join("\n");
  const { comments, refused } = readComments(source, ".gd");
  assert.equal(refused, null);
  assert.deepEqual(
    comments.map((c) => [c.line, c.column, c.place, c.class, c.text]),
    [
      [3, 11, "trailing", "other", "# trailing note"],
      [5, 4, "trailing", "other", "# first"],
      [6, 1, "whole-line", "other", "# inside the array"],
      [9, 14, "trailing", "other", "# after a string with a hash"],
      [10, 1, "whole-line", "other", "# indented whole line"],
    ],
  );
  const first = comments[0];
  assert.equal(source.slice(first.start, first.end), "# trailing note");
});

test("a tagged quirk and the whole lines directly beneath it are quirk; an empty tag is other", () => {
  const source = [
    "# quirk: Godot 4.7.2 crashes when a Light3D frees with its stage,",
    "# so the stage keeps it.",
    "func f():",
    "\t# quirk: headless MultiMesh reads come back void",
    "\tpass # quirk: trailing notes say so too",
    "\t# not a continuation, the line above is trailing",
    "",
    "# a gap breaks the note",
    "# quirk:",
    "",
  ].join("\n");
  const { comments } = readComments(source, ".gd");
  assert.deepEqual(
    comments.map((c) => [c.line, c.class]),
    [
      [1, "quirk"],
      [2, "quirk"],
      [4, "quirk"],
      [5, "quirk"],
      [6, "other"],
      [8, "other"],
      [9, "other"],
    ],
  );
  assert.equal(only("// quirk: Metal drops the sampler\n", ".gdshader").class, "quirk");
  assert.equal(only("// quirk: codesign refuses a data file\n", ".mjs").class, "quirk");
  assert.equal(only("# quirk: tags are per language\n", ".gd").class, "quirk");
  assert.equal(only("x(); // quirk:no space\n", ".mjs").class, "other");
});

test("a quirk note ends with its sentence: the line after one that ends in . ! or ? is not its continuation", () => {
  const source = [
    "# quirk: Godot 4.7.2 frees the light with its stage.",
    "# This line is narration under the note.",
    "# quirk: Metal drops the sampler when",
    "# the pass reuses it,",
    "# so each pass binds its own!",
    "# narration after the sentence ended",
    "\t# quirk: does a headless read come back void?",
    "\t# narration again",
    "",
  ].join("\n");
  assert.deepEqual(
    readComments(source, ".gd").comments.map((c) => [c.line, c.class]),
    [
      [1, "quirk"],
      [2, "other"],
      [3, "quirk"],
      [4, "quirk"],
      [5, "quirk"],
      [6, "other"],
      [7, "quirk"],
      [8, "other"],
    ],
  );
  const js = [
    "// quirk: codesign refuses a data file in",
    "// Contents/MacOS.",
    "// narration",
    "",
  ];
  assert.deepEqual(
    readComments(js.join("\n"), ".mjs").comments.map((c) => c.class),
    ["quirk", "quirk", "other"],
  );
});

test("a # smoke: header counts only where the runner reads it: column 0 of the first five lines", () => {
  for (let line = 1; line <= 7; line++) {
    const lines = [
      "extends SceneTree",
      "var a := 1",
      "var b := 2",
      "var c := 3",
      "var d := 4",
      "var e := 5",
    ];
    lines.splice(line - 1, 0, "# smoke: solo");
    const source = `${lines.join("\n")}\n`;
    const marker = readComments(source, ".gd").comments.find((c) => c.text === "# smoke: solo");
    assert.equal(marker.line, line);
    assert.equal(marker.class, line <= 5 ? "machine" : "other", `line ${line}`);
    assert.equal(isSolo(source), marker.class === "machine", `the runner on line ${line}`);
  }
  for (const source of [
    "\t# smoke: solo\nextends SceneTree\n",
    "extends SceneTree # smoke: solo\n",
  ]) {
    assert.equal(only(source, ".gd").class, "other", JSON.stringify(source));
    assert.equal(isSolo(source), false, JSON.stringify(source));
  }
  const underQuirk = "# quirk: Godot reads the header first\n# smoke: solo\nextends SceneTree\n";
  const marker = readComments(underQuirk, ".gd").comments.find((c) => c.text === "# smoke: solo");
  assert.equal(marker.class, "machine");
  assert.equal(isSolo(codeOf(underQuirk, ".gd")), true);
  assert.equal(batchable(underQuirk, "x"), false);
});

test("// lint: is other in every kind, since no tool reads it", () => {
  for (const kind of [".mjs", ".gdshader", ".gdshaderinc"]) {
    assert.equal(only("x = 1; // lint: keep\n", kind).class, "other", kind);
    assert.equal(only("// lint: keep\n", kind).class, "other", kind);
  }
  assert.equal(MACHINE_PREFIXES.filter((row) => row.prefix.includes("lint:")).length, 1);
});

test("a shader include is judged as a shader", () => {
  const source = [
    '#include "res://assets/shaders/mark.gdshaderinc"',
    "float f() { return 1.0; } // trailing",
    "/* a block */",
    "// quirk: Vulkan clamps it",
    "",
  ].join("\n");
  assert.deepEqual(
    readComments(source, ".gdshaderinc").comments.map((c) => [c.text, c.class]),
    [
      ["// trailing", "other"],
      ["/* a block */", "other"],
      ["// quirk: Vulkan clamps it", "quirk"],
    ],
  );
  assert.equal(judgedKind("assets/shaders/mark.gdshaderinc"), ".gdshaderinc");
  assert.match(readComments("/* open", ".gdshaderinc").refused, /unclosed \/\* comment/);
});

test("no .js file sits under sketches/, so the judge needs no .js kind", () => {
  const tracked = git(["ls-files", "-z", "sketches"]).split("\0").filter(Boolean);
  assert.ok(tracked.length > 1000, `${tracked.length} tracked files under sketches/`);
  assert.ok(tracked.some((file) => file.endsWith(".mjs")));
  assert.deepEqual(
    tracked.filter((file) => /\.(?:js|cjs|jsx|ts)$/i.test(file)),
    [],
  );
});

test("a quirk continuation needs the next line at the same column", () => {
  const source = ["\t# quirk: a note", "# not under it", "\t# quirk: b", "\t\t# deeper", ""].join(
    "\n",
  );
  assert.deepEqual(
    readComments(source, ".gd").comments.map((c) => c.class),
    ["quirk", "other", "quirk", "other"],
  );
});

test("JavaScript strings, templates and block comments", () => {
  const source = [
    'const a = "http://not";',
    "const b = 'it\\'s // not';",
    "const c = `a ${'// not'} b ${`inner ${x /* in */} // not`} // not`;",
    "/* block",
    "   spans */ const d = 1; // tail",
    "const e = { f: `${{ g: 1 }.g}` }; // after braces",
    "class H { #private = 1; } // after a private field",
    'const i = "line \\',
    'continued // not";',
    "",
  ].join("\n");
  assert.deepEqual(texts(source, ".mjs"), [
    "/* in */",
    "/* block\n   spans */",
    "// tail",
    "// after braces",
    "// after a private field",
  ]);
  const block = readComments(source, ".mjs").comments[1];
  assert.deepEqual([block.line, block.endLine, block.place], [4, 5, "inline"]);
});

test("a regular expression that holds // is a regex where the token before it cannot end a value", () => {
  const source = [
    "const url = /https?:\\/\\/x/;",
    "const cls = /[//]/g;",
    "function f(s) {",
    "  if (s) /\\/\\//.test(s); // after a condition",
    "  return /a\\/\\/b/.test(s);",
    "}",
    "const half = total / 2 / 3; // division",
    "const arr = [a][0] / b; // division after ]",
    "i++ / 2; // division after ++",
    "",
  ].join("\n");
  assert.deepEqual(texts(source, ".mjs"), [
    "// after a condition",
    "// division",
    "// division after ]",
    "// division after ++",
  ]);
});

test("shader comments, strings in an include and preprocessor lines", () => {
  const source = [
    "shader_type spatial;",
    '#include "res://assets/shaders/mark.gdshaderinc"',
    "#define STRIPES",
    "uniform float a = 1.0; // trailing",
    "/* a block */",
    "",
  ].join("\n");
  assert.deepEqual(texts(source, ".gdshader"), ["// trailing", "/* a block */"]);
});

test("the judge refuses a file it cannot read safely and says why", () => {
  const cases = [
    ['var a := "open\n', ".gd", /unclosed string from line 1/],
    ['var a := """open\n# x\n', ".gd", /unclosed string/],
    ["var a := 'it\\\ncontinues'\n", ".gd", /backslash ends the line/],
    ["const a = `open ${b\n", ".mjs", /unclosed template literal|unclosed \$\{/],
    ["const a = `x ${ {} \n", ".mjs", /unclosed/],
    ["/* open\n", ".mjs", /unclosed \/\* comment/],
    ["const r = /open\n", ".mjs", /unclosed regular expression on line 1/],
    ['const s = "open\n', ".mjs", /unclosed string/],
    ["/* open", ".gdshader", /unclosed \/\* comment/],
    ['#include "open\n', ".gdshader", /unclosed string/],
    ["# a\r\n", ".gd", /carriage return/],
    ["", ".gd", /empty/],
  ];
  for (const [source, kind, reason] of cases) {
    const judged = readComments(source, kind);
    assert.match(judged.refused ?? "", reason, JSON.stringify(source));
    assert.deepEqual(judged.comments, []);
  }
});

test("the judge throws on a kind it does not know or text that is not a string", () => {
  assert.deepEqual(KINDS, [".gd", ".gdshader", ".gdshaderinc", ".mjs"]);
  assert.throws(() => readComments("# x\n", ".py"), /no judge for \.py/);
  assert.throws(() => readComments(undefined, ".gd"), /text must be a string/);
});

test("codeOf keeps code and machine-read lines in place and blanks every other comment", () => {
  const source = [
    "# smoke: solo",
    "extends SceneTree",
    "# fast-lane sources: res://src/a.gd",
    "# narration naming res://src/b.gd",
    'var s := "# kept, a string" # trailing res://src/c.gd',
    "# quirk: Godot 4.7.2 drops it",
    "var seed := randi() # lint: session seed",
    "",
  ].join("\n");
  assert.equal(
    codeOf(source, ".gd"),
    [
      "# smoke: solo",
      "extends SceneTree",
      "# fast-lane sources: res://src/a.gd",
      "",
      'var s := "# kept, a string" ',
      "",
      "var seed := randi() # lint: session seed",
      "",
    ].join("\n"),
  );
  assert.equal(codeOf("a(/* x */b); /* two\n lines */ c();\n", ".mjs"), "a( b);  \n  c();\n");
  assert.equal(codeOf("", ".gd"), "");
  assert.equal(codeOf("var a := 1\n", ".gd"), "var a := 1\n");
});

test("codeOf fails on a file the judge refuses, a kind it does not know or text that is not a string", () => {
  assert.throws(
    () => codeOf('var a := "open\n', ".gd", "tests/x_test.gd"),
    /cannot judge the comments of tests\/x_test\.gd: an unclosed string from line 1/,
  );
  assert.throws(
    () => codeOf("# a\r\n", ".gd"),
    /cannot judge the comments of the text: .*carriage/,
  );
  assert.throws(() => codeOf("# x\n", ".py"), /no judge for \.py/);
  assert.throws(() => codeOf("", ".py"), /no judge for \.py/);
  assert.throws(() => codeOf(undefined, ".gd"), /text must be a string/);
});

test("judgedKind names the kind the judge reads and skips addons and other kinds", () => {
  assert.equal(judgedKind("src/a.gd"), ".gd");
  assert.equal(judgedKind("assets/x.GDSHADER"), ".gdshader");
  assert.equal(judgedKind("scripts/a.mjs"), ".mjs");
  assert.equal(judgedKind("main.tscn"), null);
  assert.equal(judgedKind("Makefile"), null);
  assert.equal(judgedKind("addons/terrain_3d/menu/baker.gd"), null);
  assert.equal(judgedKind("sketches\\core-loop\\addons\\x\\y.gd"), null);
  assert.equal(judgedKind("src/addons_kit.gd"), ".gd");
  assert.throws(() => judgedKind(""), /non-empty string/);
  assert.throws(() => judgedKind(undefined), /non-empty string/);
});

test("every comment left in the scripts is one the judge keeps", () => {
  const files = git(["ls-files", "-z", "scripts"])
    .split("\0")
    .filter((file) => file.endsWith(".mjs"));
  assert.ok(files.length > 100, `${files.length} tracked .mjs files under scripts/`);
  const lost = [];
  let kept = 0;
  for (const file of files) {
    const { comments, refused } = readComments(
      readFileSync(path.join(REPO_ROOT, file), "utf8"),
      ".mjs",
    );
    if (refused) lost.push(`${file}: refused (${refused})`);
    for (const comment of comments)
      if (comment.class === "other") lost.push(`${file}:${comment.line}: ${comment.text}`);
      else kept += 1;
  }
  assert.ok(kept > 0, "no kept comment found under scripts/");
  assert.deepEqual(lost, []);
});

test("the judge reads its own regex-heavy source and finds no comment in it", () => {
  const source = readFileSync(path.join(REPO_ROOT, "scripts/lib/comment-lines.mjs"), "utf8");
  assert.deepEqual(readComments(source, ".mjs"), { comments: [], refused: null });
});
