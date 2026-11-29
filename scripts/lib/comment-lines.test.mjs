import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { KINDS, MACHINE_PREFIXES, codeOf, judgedKind, readComments } from "./comment-lines.mjs";
import { REPO_ROOT } from "./git.mjs";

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
    "// lint:": "x = 1; // lint: keep\n",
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
  assert.deepEqual(KINDS, [".gd", ".gdshader", ".mjs"]);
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

test("the judge reads its own regex-heavy source and finds no comment in it", () => {
  const source = readFileSync(path.join(REPO_ROOT, "scripts/lib/comment-lines.mjs"), "utf8");
  assert.deepEqual(readComments(source, ".mjs"), { comments: [], refused: null });
});
