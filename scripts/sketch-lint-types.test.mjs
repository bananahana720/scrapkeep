import assert from "node:assert/strict";
import test from "node:test";
import { L20_STRICT_TYPED_FILES, lintL20 } from "./sketch-lint-types.mjs";
import { applyBaseline, baselineFrom, syncBaseline } from "./sketch-lint.mjs";

const OTHER_PATH = "sketches/core-loop/src/combat/example.gd";
const OTHER_REL = "src/combat/example.gd";

test("L20 planted faults: untyped returns and consts are unconditional across all src files", () => {
  const source = [
    "extends RefCounted",
    "const LOOSE = 1",
    'const SCENE = preload("res://src/a.gd")',
    "func _init():",
    "\tconst LOCAL = 2",
    "static func helper(a: int):",
    "\treturn a",
    "func multi(",
    "\ta: int,",
    "\tb: float = 1.0,",
    "):",
    "\treturn a + int(b)",
    "class Inner:",
    "\tfunc inner_fn(x: String):",
    "\t\treturn x",
    '@rpc("any_peer") func net_ping(id: int):',
    "\treturn id",
  ].join("\n");

  const hits = lintL20(OTHER_PATH, OTHER_REL, source);
  const messages = hits.map((h) => `${h.line}:${h.message}`);
  assert.equal(hits.length, 8, messages.join("\n"));
  assert.ok(hits.every((h) => h.rule === "L20" && h.unconditional === true));
  assert.ok(hits.some((h) => h.line === 2 && /untyped const LOOSE/.test(h.message)));
  assert.ok(hits.some((h) => h.line === 3 && /untyped const SCENE/.test(h.message)));
  assert.ok(hits.some((h) => h.line === 4 && /untyped return type on func _init/.test(h.message)));
  assert.ok(hits.some((h) => h.line === 5 && /untyped const LOCAL/.test(h.message)));
  assert.ok(hits.some((h) => h.line === 6 && /untyped return type on func helper/.test(h.message)));
  assert.ok(hits.some((h) => h.line === 8 && /untyped return type on func multi/.test(h.message)));
  assert.ok(
    hits.some((h) => h.line === 14 && /untyped return type on func inner_fn/.test(h.message)),
  );
  assert.ok(
    hits.some((h) => h.line === 16 && /untyped return type on func net_ping/.test(h.message)),
  );
});

test("L20 planted faults: untyped vars and per-parameter checks handle all GDScript declaration forms", () => {
  const source = [
    "extends Node",
    "var assigned = 1",
    "var bare",
    "var bare_comment # todo",
    "var prop_block:",
    "\tget: return 1",
    "var prop_inline: set = _set_prop, get = _get_prop",
    "static var static_bare",
    "static var static_assigned = {}",
    "@export var exported = 5",
    '@export_enum("a:1", "b:2") var chosen = 0',
    "@onready var node = $Child",
    '@warning_ignore("unused_private_class_variable") var _muted = 1',
    "func two_bad(a, b = 2, c: int = 3) -> void:",
    "\tpass",
    'func tricky_defaults(a = {"k": 1}, b = "x:y", c = Vector3(1, 2, 3)) -> void:',
    "\tpass",
    "func multiline(",
    "\tok: Dictionary[int, bool],",
    "\tbad_one,",
    "\tbad_two = null,",
    ") -> void:",
    "\tpass",
  ].join("\n");

  const hits = lintL20(OTHER_PATH, OTHER_REL, source);
  assert.equal(hits.length, 18, hits.map((h) => `${h.line}:${h.message}`).join("\n"));
  assert.ok(hits.every((h) => h.rule === "L20" && !h.unconditional));
  assert.ok(hits.some((h) => h.line === 2 && /untyped var assigned/.test(h.message)));
  assert.ok(hits.some((h) => h.line === 3 && /untyped var bare/.test(h.message)));
  assert.ok(hits.some((h) => h.line === 4 && /untyped var bare_comment/.test(h.message)));
  assert.ok(hits.some((h) => h.line === 5 && /untyped var prop_block/.test(h.message)));
  assert.ok(hits.some((h) => h.line === 7 && /untyped var prop_inline/.test(h.message)));
  assert.ok(hits.some((h) => h.line === 8 && /untyped var static_bare/.test(h.message)));
  assert.ok(hits.some((h) => h.line === 9 && /untyped var static_assigned/.test(h.message)));
  assert.ok(hits.some((h) => h.line === 10 && /untyped var exported/.test(h.message)));
  assert.ok(hits.some((h) => h.line === 11 && /untyped var chosen/.test(h.message)));
  assert.ok(hits.some((h) => h.line === 12 && /untyped var node/.test(h.message)));
  assert.ok(hits.some((h) => h.line === 13 && /untyped var _muted/.test(h.message)));
  assert.ok(
    hits.some((h) => h.line === 14 && /untyped parameter a on func two_bad/.test(h.message)),
  );
  assert.ok(
    hits.some((h) => h.line === 14 && /untyped parameter b on func two_bad/.test(h.message)),
  );
  assert.ok(
    hits.some(
      (h) => h.line === 16 && /untyped parameter a on func tricky_defaults/.test(h.message),
    ),
  );
  assert.ok(
    hits.some(
      (h) => h.line === 16 && /untyped parameter b on func tricky_defaults/.test(h.message),
    ),
  );
  assert.ok(
    hits.some(
      (h) => h.line === 16 && /untyped parameter c on func tricky_defaults/.test(h.message),
    ),
  );
  assert.ok(
    hits.some(
      (h) => h.line === 20 && /untyped parameter bad_one on func multiline/.test(h.message),
    ),
  );
  assert.ok(
    hits.some(
      (h) => h.line === 21 && /untyped parameter bad_two on func multiline/.test(h.message),
    ),
  );
});

test("L20 strict audio files mark EVERY finding unconditional", () => {
  const source = [
    "extends RefCounted",
    "const X = 1",
    "var y = 2",
    "func f(a):",
    "\treturn a",
  ].join("\n");
  assert.equal(L20_STRICT_TYPED_FILES.size, 4);
  for (const rel of L20_STRICT_TYPED_FILES) {
    const hits = lintL20(`sketches/core-loop/${rel}`, rel, source);
    assert.equal(hits.length, 4, rel);
    assert.ok(
      hits.every((h) => h.unconditional === true),
      `every finding in ${rel} must be unconditional`,
    );
  }
});

test("L20 clean controls: zero false positives on typed syntax, complex defaults, lambdas, match bindings, and triple-quoted shaders", () => {
  const clean = [
    "extends Node3D",
    "const TYPED: int = 1",
    "const INFERRED := 2",
    'const SHADER := """',
    "shader_type spatial;",
    "const float SOFT_LOD = 4.0;",
    "var fake = 1",
    "func fake_shader(a):",
    '"""',
    "const SINGLE_TRIPLE := '''",
    "const int FOO = 3;",
    "'''",
    'var quoted_triple := "\\"\\"\\""',
    "# var commented = 1",
    "# func commented_fn(a):",
    '# """ not a triple quote',
    "var typed_val: int = 1",
    "var inferred_val := 2",
    "var variant_val: Variant = null",
    "@export_range(0.0, 10.0, 0.5) var speed: float = 1.0",
    '@export_enum("a:1", "b:2") var mode: int = 0',
    "@onready var child: Node = $Child",
    "var hp: float:",
    "\tget: return 1.0",
    "\tset(v):",
    "\t\tpass",
    "func _init(seed: int = 0) -> void:",
    "\tpass",
    "func complex_params(",
    "\tseen: Dictionary[int, bool],",
    "\tspace := Rect2(Vector2.ZERO, Vector2.INF),",
    "\tface_mask := Color(0.14, 0.24, 0.0, 1.0),",
    "\tball_pos: Vector3 = Vector3(9999.0, 0.0, 9999.0),",
    '\tlabel: String = "a:b,c=d",',
    "\tcb: Callable = func(x, y): return x + y,",
    "\t...rest: Array,",
    ") -> Variant:",
    "\tvar lambda := func(a, b):",
    "\t\treturn a + b",
    "\tfor i in range(3):",
    "\t\tmatch i:",
    "\t\t\tvar captured:",
    "\t\t\t\treturn captured",
    "\treturn lambda.call(1, 2)",
    "func backslash_ret(x: int) \\",
    "\t-> Dictionary[String, int]:",
    '\treturn {"x": x}',
  ].join("\n");

  for (const rel of [OTHER_REL, "src/presentation/music_engine.gd"]) {
    assert.deepEqual(lintL20(`sketches/core-loop/${rel}`, rel, clean), [], rel);
  }
});

test("L20 baseline integration: mixed unconditional and ratcheted findings enforce strict ratchet", () => {
  const exists = () => true;
  const twoRatcheted = ["extends RefCounted", "var a = 1", "func f(x) -> void:", "\tpass"].join(
    "\n",
  );
  const initialFindings = lintL20(OTHER_PATH, OTHER_REL, twoRatcheted);
  assert.equal(initialFindings.length, 2);
  const baseline = baselineFrom(initialFindings);
  assert.deepEqual(baseline.L20, { [OTHER_PATH]: 2 });
  assert.deepEqual(applyBaseline(initialFindings, baseline, exists), []);

  const withUntypedReturn = ["extends RefCounted", "var a = 1", "func f(x):", "\treturn x"].join(
    "\n",
  );
  const mixedFindings = lintL20(OTHER_PATH, OTHER_REL, withUntypedReturn);
  assert.equal(mixedFindings.length, 3);
  assert.deepEqual(baselineFrom(mixedFindings).L20, { [OTHER_PATH]: 2 });
  const keptMixed = applyBaseline(mixedFindings, baseline, exists);
  assert.equal(keptMixed.length, 1);
  assert.equal(keptMixed[0].unconditional, true);
  assert.match(keptMixed[0].message, /untyped return type on func f/);
  const syncedMixed = syncBaseline(mixedFindings, baseline);
  assert.equal(syncedMixed.ok, false);
  assert.equal(syncedMixed.violations.length, 1);

  const regressed = [
    "extends RefCounted",
    "var a = 1",
    "var b = 2",
    "func f(x) -> void:",
    "\tpass",
  ].join("\n");
  const regressedFindings = lintL20(OTHER_PATH, OTHER_REL, regressed);
  const keptRegressed = applyBaseline(regressedFindings, baseline, exists);
  assert.equal(keptRegressed.length, 3);
  assert.match(keptRegressed[0].message, /3 in this file, baseline 2/);
  assert.equal(syncBaseline(regressedFindings, baseline).ok, false);

  const improved = ["extends RefCounted", "var a: int = 1", "func f(x) -> void:", "\tpass"].join(
    "\n",
  );
  const improvedFindings = lintL20(OTHER_PATH, OTHER_REL, improved);
  const keptImproved = applyBaseline(improvedFindings, baseline, exists);
  assert.equal(keptImproved.length, 1);
  assert.equal(keptImproved[0].rule, "BASELINE");
  assert.match(keptImproved[0].message, /L20 fell to 1 from 2/);
  const syncedImproved = syncBaseline(improvedFindings, baseline);
  assert.equal(syncedImproved.ok, true);
  assert.equal(syncedImproved.violations.length, 0);
  assert.deepEqual(syncedImproved.baseline.L20, { [OTHER_PATH]: 1 });
});

function cachedCodeLines(text) {
  return text
    .split("\n")
    .map((raw, index) => ({ raw, number: index + 1, code: raw.trim() }))
    .filter((line) => !line.code.startsWith("#") && !line.code.startsWith("//"));
}

function lintBothModes(file, rel, text) {
  const uncached = lintL20(file, rel, text);
  const cached = lintL20(file, rel, text, cachedCodeLines(text));
  assert.deepEqual(cached, uncached, `cached vs uncached mismatch for ${rel}`);
  return uncached;
}

test("L20 F10-D1: strips inline # comments on CRLF multi-line func headers without false positives or bypasses", () => {
  const cleanCrlf =
    'extends RefCounted\r\nfunc f(\r\n\ta: int, # comment with )\r\n\tb: String = "ok",\r\n) -> Variant:\r\n\treturn a\r\n';
  const bypassParam =
    "extends RefCounted\r\nfunc f(\r\n\ta: int,\r\n\tb # : int\r\n) -> void:\r\n\tpass\r\n";
  const bypassBoth =
    "extends RefCounted\r\nfunc f(\r\n\ta: int, # (\r\n\tb\r\n):\r\n\treturn b\r\n";

  for (const rel of [OTHER_REL, "src/presentation/synth.gd"]) {
    const file = `sketches/core-loop/${rel}`;
    const strict = L20_STRICT_TYPED_FILES.has(rel);
    assert.deepEqual(lintBothModes(file, rel, cleanCrlf), [], rel);

    const pHits = lintBothModes(file, rel, bypassParam);
    assert.equal(pHits.length, 1, rel);
    assert.equal(pHits[0].line, 4);
    assert.match(pHits[0].message, /untyped parameter b on func f/);
    assert.equal(Boolean(pHits[0].unconditional), strict);

    const bHits = lintBothModes(file, rel, bypassBoth);
    assert.equal(bHits.length, 2, rel);
    assert.ok(bHits.some((h) => h.line === 4 && /untyped parameter b/.test(h.message)));
    assert.ok(
      bHits.some(
        (h) => h.line === 2 && /untyped return type on func f/.test(h.message) && h.unconditional,
      ),
    );
  }
});

test("L20 F10-D2: multi-line triple-quoted strings preserve quote parity on closing lines in LF and CRLF", () => {
  const bypassRet =
    'extends RefCounted\nfunc sneak(s: String = """\nhi\n""", x = ") -> void:"):\n\treturn x\n';
  const bypassParams =
    'extends RefCounted\nfunc sneak(s: String = """\nhi\n""", x = "a", y = "b") -> void:\n\tpass\n';
  const bypassSwallow =
    'extends RefCounted\nfunc clean(s: String = """\nhi\n""", x: String = "#") -> void:\n\tpass\nfunc after_bad():\n\treturn 1\nconst BAD_CONST = 1\nvar bad_var = 2\n';
  const cleanComma =
    'extends RefCounted\nfunc clean(s: String = """\nhi\n""", x: String = "hello, world") -> void:\n\tpass\n';
  const cleanParen =
    'extends RefCounted\nfunc clean(s: String = """\nhi\n""", x: String = "a)b") -> void:\n\tpass\n';

  for (const eol of ["\n", "\r\n"]) {
    const norm = (src) => src.replace(/\n/g, eol);
    for (const rel of [OTHER_REL, "src/presentation/harmony.gd"]) {
      const file = `sketches/core-loop/${rel}`;
      const rHits = lintBothModes(file, rel, norm(bypassRet));
      assert.equal(rHits.length, 2);
      assert.ok(rHits.some((h) => /untyped parameter x/.test(h.message)));
      assert.ok(
        rHits.some((h) => /untyped return type on func sneak/.test(h.message) && h.unconditional),
      );

      const pHits = lintBothModes(file, rel, norm(bypassParams));
      assert.equal(pHits.length, 2);
      assert.ok(pHits.some((h) => /untyped parameter x/.test(h.message)));
      assert.ok(pHits.some((h) => /untyped parameter y/.test(h.message)));

      const sHits = lintBothModes(file, rel, norm(bypassSwallow));
      assert.equal(sHits.length, 3);
      assert.ok(
        sHits.some(
          (h) => /untyped return type on func after_bad/.test(h.message) && h.unconditional,
        ),
      );
      assert.ok(sHits.some((h) => /untyped const BAD_CONST/.test(h.message) && h.unconditional));
      assert.ok(sHits.some((h) => /untyped var bad_var/.test(h.message)));

      assert.deepEqual(lintBothModes(file, rel, norm(cleanComma)), []);
      assert.deepEqual(lintBothModes(file, rel, norm(cleanParen)), []);
    }
  }
});

test("L20 F10-D3: unclosed triple-quoted strings with many backslashes run in linear time (< 50 ms)", () => {
  const inputs = [
    `const S := """${"\\".repeat(80)}\n`,
    `const S := """${"\\".repeat(2000)}\n`,
    `const S := '''${"\\''\\".repeat(500)}\n`,
  ];
  for (const src of inputs) {
    const cpu0 = process.cpuUsage();
    lintBothModes(OTHER_PATH, OTHER_REL, src);
    const elapsed = process.cpuUsage(cpu0).user / 1000;
    assert.ok(
      elapsed < 50,
      `expected linear-time scan (< 50 ms user CPU), got ${elapsed.toFixed(2)} ms`,
    );
  }
});

test("L20 F10-D4: match arms with set()/get() calls and multi-line match (...) headers produce zero false positives", () => {
  const singleLineMatch = [
    "extends Node",
    "func f(v: Variant) -> void:",
    "\tmatch v:",
    '\t\tvar bound: set("name", str(bound))',
    "\tmatch v:",
    '\t\tvar bound2: get("name")',
  ].join("\n");
  const multilineMatch = [
    "extends RefCounted",
    "func f(x: int) -> void:",
    "\tmatch (",
    "\t\tx",
    "\t):",
    "\t\tvar bound:",
    "\t\t\tpass",
  ].join("\n");

  for (const rel of [OTHER_REL, "src/presentation/sfx_bank.gd"]) {
    const file = `sketches/core-loop/${rel}`;
    assert.deepEqual(lintBothModes(file, rel, singleLineMatch), [], rel);
    assert.deepEqual(lintBothModes(file, rel, multilineMatch), [], rel);
  }

  const realFaultAfterMatch = [
    "extends RefCounted",
    "func f(x: int) -> void:",
    "\tmatch (",
    "\t\tx",
    "\t):",
    "\t\tvar bound:",
    "\t\t\tvar local_bad = bound",
    "var outer_prop:",
    "\tget: return 1",
  ].join("\n");
  const hits = lintBothModes(OTHER_PATH, OTHER_REL, realFaultAfterMatch);
  assert.equal(hits.length, 2);
  assert.ok(hits.some((h) => h.line === 7 && /untyped var local_bad/.test(h.message)));
  assert.ok(hits.some((h) => h.line === 8 && /untyped var outer_prop/.test(h.message)));
});

test("L20 F10-D5: catches backslash continuations, multi-line annotations, semicolons, and single-line suites with zero clean-control FPs", () => {
  const cases = [
    [
      "const backslash before name",
      "extends RefCounted\nconst \\\nSNEAK = 1\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "const backslash before =",
      "extends RefCounted\nconst SNEAK \\\n= 1\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "var backslash before name",
      "extends RefCounted\nvar \\\nsneak = 1\n",
      /untyped var sneak/,
      false,
    ],
    [
      "var backslash before =",
      "extends RefCounted\nvar sneak \\\n= 1\n",
      /untyped var sneak/,
      false,
    ],
    [
      "func backslash before name",
      "extends RefCounted\nfunc \\\nsneak():\n\treturn 1\n",
      /untyped return type on func sneak/,
      true,
    ],
    [
      "func backslash before (",
      "extends RefCounted\nfunc sneak \\\n(a: int):\n\treturn a\n",
      /untyped return type on func sneak/,
      true,
    ],
    [
      "static backslash before func",
      "extends RefCounted\nstatic \\\nfunc sneak():\n\treturn 1\n",
      /untyped return type on func sneak/,
      true,
    ],
    [
      "multi-line @export_enum var",
      'extends Node\n@export_enum(\n\t"a):1", # )\n\t"b:2"\n) var sneak = 0\n',
      /untyped var sneak/,
      false,
    ],
    [
      "multi-line @rpc func",
      'extends Node\n@rpc(\n\t"any_peer",\n\t"call_local"\n) func sneak(a: int):\n\treturn a\n',
      /untyped return type on func sneak/,
      true,
    ],
    [
      "semicolon var",
      "extends RefCounted\nvar a: int = 1; var sneak_v = 2\n",
      /untyped var sneak_v/,
      false,
    ],
    [
      "semicolon const",
      "extends RefCounted\nvar b: int = 1; const SNEAK_C = 2\n",
      /untyped const SNEAK_C/,
      true,
    ],
    [
      "semicolon func",
      "extends RefCounted\nvar c: int = 1; func sneak_f(): return 1\n",
      /untyped return type on func sneak_f/,
      true,
    ],
    [
      "semicolon @export var",
      "extends Node\nvar a: int = 1; @export var sneak = 2\n",
      /untyped var sneak/,
      false,
    ],
    [
      "func inline var",
      "extends RefCounted\nfunc f() -> void: var sneak_v = 1\n",
      /untyped var sneak_v/,
      false,
    ],
    [
      "func inline const",
      "extends RefCounted\nfunc g() -> void: const SNEAK_C = 1\n",
      /untyped const SNEAK_C/,
      true,
    ],
    [
      "func backslash inline var",
      "extends RefCounted\nfunc f() -> void: \\\nvar sneak_v = 1\n",
      /untyped var sneak_v/,
      false,
    ],
    [
      "if inline var",
      "extends RefCounted\nfunc h() -> void:\n\tif true: var sneak_if = 1\n",
      /untyped var sneak_if/,
      false,
    ],
    [
      "nested if inline var",
      "extends RefCounted\nfunc h() -> void:\n\tif true: if true: var sneak = 1\n",
      /untyped var sneak/,
      false,
    ],
    [
      "elif inline var",
      "extends RefCounted\nfunc h(c: bool) -> void:\n\tif c: pass\n\telif not c: var sneak = 1\n",
      /untyped var sneak/,
      false,
    ],
    [
      "else inline var",
      "extends RefCounted\nfunc h(c: bool) -> void:\n\tif c: pass\n\telse: var sneak = 1\n",
      /untyped var sneak/,
      false,
    ],
    [
      "for typed inline var",
      "extends RefCounted\nfunc h(a: Array) -> void:\n\tfor i: int in a: var sneak = i\n",
      /untyped var sneak/,
      false,
    ],
    [
      "while inline var",
      "extends RefCounted\nfunc h() -> void:\n\twhile false: var sneak = 1\n",
      /untyped var sneak/,
      false,
    ],
    [
      "class inline func",
      "extends RefCounted\nclass Inner: func sneak_m(): return 1\n",
      /untyped return type on func sneak_m/,
      true,
    ],
    [
      "class inline var",
      "extends RefCounted\nclass Inner2: var sneak_cv = 1\n",
      /untyped var sneak_cv/,
      false,
    ],
    [
      "match inline var",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t1: var sneak = 1\n",
      /untyped var sneak/,
      false,
    ],
    [
      "match var-bound inline var",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\tvar bound: var sneak2 = bound\n",
      /untyped var sneak2/,
      false,
    ],
    [
      "inline lambda var",
      "extends RefCounted\nfunc f() -> void:\n\tvar cb: Callable = func(x: int) -> void: var sneak = x\n",
      /untyped var sneak/,
      false,
    ],
    [
      "multi-line if paren closing-line inline var",
      "extends RefCounted\nfunc f(a: bool, b: bool) -> void:\n\tif (\n\t\ta\n\t\tand b\n\t): var sneak = 1\n",
      /untyped var sneak/,
      false,
    ],
    [
      "multi-line if backslash closing-line inline var",
      "extends RefCounted\nfunc f(a: bool, b: bool) -> void:\n\tif a \\\n\t\tand b: var sneak = 1\n",
      /untyped var sneak/,
      false,
    ],
    [
      "multi-line for paren closing-line inline const",
      "extends RefCounted\nfunc f(arr: Array) -> void:\n\tfor i: int in (\n\t\tarr\n\t): const SNEAK = 1\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "assigned inline lambda var",
      "extends RefCounted\nfunc f(cb: Callable) -> void:\n\tcb = func(x: int) -> void: var sneak = x\n",
      /untyped var sneak/,
      false,
    ],
    [
      "call-arg inline lambda var",
      "extends RefCounted\nfunc f(arr: Array) -> void:\n\tarr.map(func(x: int) -> void: var sneak = x)\n",
      /untyped var sneak/,
      false,
    ],
  ];

  for (const eol of ["\n", "\r\n"]) {
    for (const [label, rawSrc, pattern, uncond] of cases) {
      const src = rawSrc.replace(/\n/g, eol);
      const hits = lintBothModes(OTHER_PATH, OTHER_REL, src);
      assert.equal(hits.length, 1, `${label} (${JSON.stringify(eol)}): ${JSON.stringify(hits)}`);
      assert.match(hits[0].message, pattern, label);
      assert.equal(Boolean(hits[0].unconditional), uncond, label);

      const strictHits = lintBothModes(
        "sketches/core-loop/src/presentation/music_engine.gd",
        "src/presentation/music_engine.gd",
        src,
      );
      assert.equal(strictHits.length, 1, `strict ${label}`);
      assert.equal(strictHits[0].unconditional, true, `strict ${label}`);
    }
  }

  const cleanInline = [
    "extends Node",
    'var a: int = 1; var b: String = "ok"',
    "func f(x: int) -> int: var y: int = x + 1; return y",
    "func g(c: bool, arr: Array) -> void:",
    "\tif c: var k: int = 1; print(k)",
    "\telif not c: var m: int = 2; print(m)",
    "\telse: var n: int = 3; print(n)",
    "\tfor i: int in arr: var v: int = i; print(v)",
    "\tvar cb: Callable = func(x: int) -> int: return x + 1",
    "\tprint(cb.call(1))",
    "class Inner: var ok: int = 1; func m(a: int) -> int: return a",
    "@export_enum(",
    '\t"a:1",',
    '\t"b:2"',
    ") var typed_enum: int = 0",
    "@rpc(",
    '\t"any_peer"',
    ") func typed_rpc(id: int) -> void:",
    "\tpass",
  ].join("\n");
  for (const rel of [OTHER_REL, "src/presentation/music_engine.gd"]) {
    assert.deepEqual(lintBothModes(`sketches/core-loop/${rel}`, rel, cleanInline), [], rel);
  }
});

test("L20 F10-R2-1: zero-regex O(n) lexer handles adversarial escaped-quote ReDoS payloads in < 50 ms", () => {
  const payloads = [
    ["triple double 2500", `const S := """${'\\"\\"'.repeat(2500)}\n`],
    ["triple single 2500", `const S := '''${"\\'\\'".repeat(2500)}\n`],
    ["triple double 10000", `const S := """${'\\"'.repeat(10_000)}\n`],
    ["single-line 8000 with newline", `var s: String = "${'\\"\\"'.repeat(8000)}\n`],
    ["single-line 8000 no newline", `var s: String = "${'\\"\\"'.repeat(8000)}`],
    ["triple 50000 backslashes", `const S := """${"\\".repeat(50_000)}\n`],
    ["triple 50000 escaped quotes", `const S := """${'\\"'.repeat(50_000)}\n`],
  ];
  for (const [label, src] of payloads) {
    const cpu0 = process.cpuUsage();
    lintBothModes(OTHER_PATH, OTHER_REL, src);
    const elapsed = process.cpuUsage(cpu0).user / 1000;
    assert.ok(elapsed < 50, `${label}: expected < 50 ms user CPU, got ${elapsed.toFixed(2)} ms`);
  }
});

test("L20 F10-R2-2: regular, raw, StringName, and NodePath multi-line strings preserve quote parity and matchStack in LF and CRLF", () => {
  const cleanCases = [
    [
      "double-quoted multiline body",
      'extends RefCounted\nconst S := "line1\nconst FAKE = 1\nvar fake = 2\nfunc fake_fn(a):\nline2"\n',
    ],
    [
      "single-quoted multiline body",
      "extends RefCounted\nconst S := 'line1\nconst FAKE = 1\nvar fake = 2\nline2'\n",
    ],
    [
      "raw multiline body",
      'extends RefCounted\nconst S := r"line1\nconst FAKE = 1\nvar fake = 2\nline2"\n',
    ],
    [
      "StringName and NodePath multiline bodies",
      'extends RefCounted\nconst A := &"line1\nconst FAKE = 1\nline2"\nconst B := ^"line1\nvar fake = 2\nline2"\n',
    ],
    [
      "raw escape boundaries",
      'extends RefCounted\nconst A := r"foo\\""\nconst B := r"foo\\\\"\nconst C := r"""foo\\""""\nconst D := r"""foo\\\\"""\nconst E := """"hello\nconst FAKE = 1\n"""\nvar str_ok: String = "a\\"b"\nvar r: String = "a\\"b"\n',
    ],
    [
      "single-line triple quote with embedded double quotes",
      'extends RefCounted\nfunc ok(s: String = """a "b" ) -> void:""") -> void:\n\tpass\n',
    ],
    [
      "closing line comma and paren",
      'extends RefCounted\nfunc clean1(s: String = "hi\nthere", x: String = "hello, world") -> void:\n\tpass\nfunc clean2(s: String = "hi\nthere", x: String = "a)b") -> void:\n\tpass\n',
    ],
    [
      "match arm multiline string patterns and expressions preserve matchStack",
      'extends RefCounted\nfunc f(x: String) -> void:\n\tmatch x:\n\t\t"hello\nworld":\n\t\t\tpass\n\t\tr"raw\npattern":\n\t\t\tvar s: String = """\nline1\nline2\n""" + "tail"\n\t\t\tprint(s)\n\t\tvar bound:\n\t\t\tpass\n',
    ],
  ];

  const bypassRet =
    'extends RefCounted\nfunc sneak(s: String = "hi\nthere", x = ") -> void:"):\n\treturn x\n';
  const bypassEscNl =
    'extends RefCounted\nfunc sneak(s: String = "hi\\\nthere", x = ") -> void:"):\n\treturn x\n';
  const bypassSwallow =
    'extends RefCounted\nfunc clean(s: String = "hi\nthere", x: String = "#") -> void:\n\tpass\nfunc after_bad():\n\treturn 1\nconst BAD_CONST = 1\nvar bad_var = 2\n';
  const matchDedentFault =
    'extends RefCounted\nfunc f(x: String) -> void:\n\tmatch x:\n\t\t"hello\nworld":\n\t\t\tpass\n\tvar sneak = 1\n';
  const commentBackslash = "extends RefCounted\n# comment \\\nconst SNEAK = 1\n";

  for (const eol of ["\n", "\r\n"]) {
    const norm = (src) => src.replace(/\n/g, eol);
    for (const rel of [OTHER_REL, "src/presentation/harmony.gd"]) {
      const file = `sketches/core-loop/${rel}`;
      for (const [label, src] of cleanCases) {
        assert.deepEqual(lintBothModes(file, rel, norm(src)), [], `${label} (${rel})`);
      }

      for (const [label, src] of [
        ["multiline regular default", bypassRet],
        ["multiline escaped-newline default", bypassEscNl],
      ]) {
        const hits = lintBothModes(file, rel, norm(src));
        assert.equal(hits.length, 2, `${label} (${rel})`);
        assert.ok(hits.some((h) => /untyped parameter x/.test(h.message)));
        assert.ok(
          hits.some((h) => /untyped return type on func sneak/.test(h.message) && h.unconditional),
        );
      }

      const sHits = lintBothModes(file, rel, norm(bypassSwallow));
      assert.equal(sHits.length, 3, rel);
      assert.ok(
        sHits.some(
          (h) => /untyped return type on func after_bad/.test(h.message) && h.unconditional,
        ),
      );
      assert.ok(sHits.some((h) => /untyped const BAD_CONST/.test(h.message) && h.unconditional));
      assert.ok(sHits.some((h) => /untyped var bad_var/.test(h.message)));

      const dHits = lintBothModes(file, rel, norm(matchDedentFault));
      assert.equal(dHits.length, 1, rel);
      assert.match(dHits[0].message, /untyped var sneak/);

      const cHits = lintBothModes(file, rel, norm(commentBackslash));
      assert.equal(cHits.length, 1, rel);
      assert.equal(cHits[0].line, 3);
      assert.equal(cHits[0].unconditional, true);
      assert.match(cHits[0].message, /untyped const SNEAK/);
    }
  }
});

test("L20 F10-R2-3: unified multi-line annotations catch backslash-split and non-line-start annotations everywhere", () => {
  const cases = [
    [
      "A1 @rpc space backslash before (",
      'extends Node\n@rpc \\\n("any_peer") func sneak(a: int):\n\treturn a\n',
      3,
      /untyped return type on func sneak/,
      true,
    ],
    [
      "A1 @rpc no-space double backslash before (",
      'extends Node\n@rpc\\\n\\\n("any_peer") func sneak(a: int):\n\treturn a\n',
      4,
      /untyped return type on func sneak/,
      true,
    ],
    [
      "A1 @export_enum backslash multiline args",
      'extends Node\n@export_enum \\\n(\n\t"a:1"\n) var sneak = 0\n',
      5,
      /untyped var sneak/,
      false,
    ],
    [
      "A1 chained @export backslash @warning_ignore",
      'extends Node\n@export \\\n@warning_ignore("unused_private_class_variable") \\\nvar _sneak = 1\n',
      4,
      /untyped var _sneak/,
      false,
    ],
    [
      "A2 semicolon multiline @export_enum var",
      'extends Node\nvar a: int = 1; @export_enum(\n\t"a:1",\n\t"b:2"\n) var sneak = 0\n',
      5,
      /untyped var sneak/,
      false,
    ],
    [
      "A2 semicolon multiline @rpc func",
      'extends Node\nvar a: int = 1; @rpc(\n\t"any_peer"\n) func sneak(a: int):\n\treturn a\n',
      4,
      /untyped return type on func sneak/,
      true,
    ],
    [
      "A2 semicolon multiline @rpc trailing backslash func",
      'extends Node\nvar a: int = 1; @rpc(\n\t"any_peer"\n) \\\nfunc sneak(a: int):\n\treturn a\n',
      5,
      /untyped return type on func sneak/,
      true,
    ],
    [
      "A2 semicolon multiline @warning_ignore followed by second semicolon",
      'extends Node\nvar a: int = 1; @warning_ignore(\n\t"unused_private_class_variable"\n) var _ok: int = 2; var sneak = 3\n',
      4,
      /untyped var sneak/,
      false,
    ],
    [
      "A2 class inline multiline @rpc func",
      'extends Node\nclass Inner: @rpc(\n\t"any_peer"\n) func sneak(a: int):\n\treturn a\n',
      4,
      /untyped return type on func sneak/,
      true,
    ],
    [
      "A2 if inline multiline @warning_ignore var",
      'extends RefCounted\nfunc f() -> void:\n\tif true: @warning_ignore(\n\t\t"unused_variable"\n\t) var sneak = 1\n',
      5,
      /untyped var sneak/,
      false,
    ],
    [
      "A2 multiline if closing-line multiline @warning_ignore var",
      'extends RefCounted\nfunc f(a: bool, b: bool) -> void:\n\tif (\n\t\ta\n\t\tand b\n\t): @warning_ignore(\n\t\t"unused_variable"\n\t) var sneak = 1\n',
      8,
      /untyped var sneak/,
      false,
    ],
    [
      "A2 inline lambda semicolon @warning_ignore var",
      'extends RefCounted\nfunc f() -> void:\n\tvar cb: Callable = func() -> void: pass; @warning_ignore("unused_variable") var sneak = 1\n',
      3,
      /untyped var sneak/,
      false,
    ],
  ];

  for (const eol of ["\n", "\r\n"]) {
    for (const [label, rawSrc, expectedLine, pattern, uncond] of cases) {
      const src = rawSrc.replace(/\n/g, eol);
      const hits = lintBothModes(OTHER_PATH, OTHER_REL, src);
      assert.equal(hits.length, 1, `${label}: ${JSON.stringify(hits)}`);
      assert.equal(hits[0].line, expectedLine, label);
      assert.match(hits[0].message, pattern, label);
      assert.equal(Boolean(hits[0].unconditional), uncond, label);

      const strictHits = lintBothModes(
        "sketches/core-loop/src/presentation/synth.gd",
        "src/presentation/synth.gd",
        src,
      );
      assert.equal(strictHits.length, 1, `strict ${label}`);
      assert.equal(strictHits[0].unconditional, true, `strict ${label}`);
    }
  }

  const clean = [
    "extends Node",
    "@rpc \\",
    '("any_peer") func ok(a: int) -> int:',
    "\treturn a",
    'var a: int = 1; @export_enum(\n\t"a:1"\n) var ok_v: int = 0',
  ].join("\n");
  for (const rel of [OTHER_REL, "src/presentation/synth.gd"]) {
    assert.deepEqual(lintBothModes(`sketches/core-loop/${rel}`, rel, clean), [], rel);
  }
});

test("L20 F10-R2-4: catches inline lambdas across headers, func defaults, named lambdas, bare vars, and nested defaults", () => {
  const singleFaultCases = [
    [
      "if header lambda",
      "extends RefCounted\nfunc f() -> void:\n\tif (func() -> bool: const SNEAK = 1; return true).call():\n\t\tpass\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "elif header lambda",
      "extends RefCounted\nfunc f(c: bool) -> void:\n\tif c:\n\t\tpass\n\telif (func() -> bool: const SNEAK = 1; return true).call():\n\t\tpass\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "for header lambda",
      "extends RefCounted\nfunc f() -> void:\n\tfor i: int in (func() -> Array: const SNEAK = 1; return [1]).call():\n\t\tpass\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "while header lambda",
      "extends RefCounted\nfunc f() -> void:\n\twhile (func() -> bool: const SNEAK = 1; return false).call():\n\t\tpass\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "match arm when lambda",
      "extends RefCounted\nfunc f(x: int) -> void:\n\tmatch x:\n\t\t1 when (func() -> bool: const SNEAK = 1; return true).call():\n\t\t\tpass\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "match var-bound when lambda with inline typed body",
      "extends RefCounted\nfunc f(x: int) -> void:\n\tmatch x:\n\t\tvar bound when (func() -> bool: const SNEAK = 1; return true).call(): var ok: int = bound\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "multiline if header lambda",
      "extends RefCounted\nfunc f() -> void:\n\tif (\n\t\t(func() -> bool: const SNEAK = 1; return true).call()\n\t):\n\t\tpass\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "backslash if header lambda",
      "extends RefCounted\nfunc f() -> void:\n\tif (func() -> bool: const SNEAK = 1; return true).call() \\\n\t\tand true:\n\t\tpass\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "func default param single-line lambda",
      "extends RefCounted\nfunc f(cb: Callable = func(x: int) -> void: const SNEAK = 1) -> void:\n\tpass\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "func default param multiline sig lambda",
      "extends RefCounted\nfunc f(\n\tcb: Callable = func(x: int) -> void: var sneak = x,\n) -> void:\n\tpass\n",
      /untyped var sneak/,
      false,
    ],
    [
      "func default param multiline lambda header + inline body",
      "extends RefCounted\nfunc f(\n\tcb: Callable = func(\n\t\tx: int\n\t) -> void: const SNEAK = 1\n) -> void:\n\tpass\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "func default param backslash lambda",
      "extends RefCounted\nfunc f(\n\tcb: Callable = func \\\n\t() -> void: const SNEAK = 1\n) -> void:\n\tpass\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "named inline lambda const",
      "extends RefCounted\nfunc f() -> void:\n\tvar cb: Callable = func my_lam(x: int) -> void: const SNEAK = 1\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "named inline lambda var",
      "extends RefCounted\nfunc f() -> void:\n\tvar cb: Callable = func my_lam(x: int) -> void: var sneak = x\n",
      /untyped var sneak/,
      false,
    ],
    [
      "func default named inline lambda",
      "extends RefCounted\nfunc f(cb: Callable = func my_lam() -> void: const SNEAK = 1) -> void:\n\tpass\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "bare var before comma in array",
      "extends RefCounted\nfunc f() -> void:\n\tvar a: Array = [func() -> void: var sneak, 1]\n",
      /untyped var sneak/,
      false,
    ],
    [
      "bare var before comma in call",
      "extends RefCounted\nfunc f() -> void:\n\tg(func() -> void: var sneak, 1)\n",
      /untyped var sneak/,
      false,
    ],
    [
      "bare var before comma in dict",
      'extends RefCounted\nfunc f() -> void:\n\tvar d: Dictionary = {"k": func() -> void: var sneak,}\n',
      /untyped var sneak/,
      false,
    ],
    [
      "bare var before ]",
      "extends RefCounted\nfunc f() -> void:\n\tvar a: Array = [func() -> void: var sneak]\n",
      /untyped var sneak/,
      false,
    ],
    [
      "bare var before )",
      "extends RefCounted\nfunc f() -> void:\n\tg(func() -> void: var sneak)\n",
      /untyped var sneak/,
      false,
    ],
    [
      "bare var before }",
      'extends RefCounted\nfunc f() -> void:\n\tvar d: Dictionary = {"k": func() -> void: var sneak}\n',
      /untyped var sneak/,
      false,
    ],
    [
      "multiline lambda bare var before )",
      "extends RefCounted\nfunc f() -> void:\n\tg(func() -> void:\n\t\tvar sneak)\n",
      /untyped var sneak/,
      false,
    ],
    [
      "multiline lambda bare var before ]",
      "extends RefCounted\nfunc f() -> void:\n\tvar a: Array = [func() -> void:\n\t\tvar sneak]\n",
      /untyped var sneak/,
      false,
    ],
    [
      "nested lambda in lambda default param",
      "extends RefCounted\nfunc f() -> void:\n\tvar cb: Callable = func(inner: Callable = func() -> void: const SNEAK = 1) -> void:\n\t\tpass\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "nested lambda on unclosed multiline lambda opening line",
      "extends RefCounted\nfunc f() -> void:\n\tvar cb: Callable = func(inner: Callable = func() -> void: const SNEAK = 1,\n\t\tx: int = 2\n\t) -> void:\n\t\tpass\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "dict value nested lambda default with typed body",
      'extends RefCounted\nfunc f() -> void:\n\tvar d: Dictionary = {\n\t\t"k": func(inner: Callable = func() -> void: const SNEAK = 1) -> void: var ok: int = 1,\n\t}\n',
      /untyped const SNEAK/,
      true,
    ],
    [
      "dict key lambda before :",
      'extends RefCounted\nfunc f() -> void:\n\tvar d: Dictionary = {\n\t\t(func() -> String: const SNEAK = 1; return "k").call(): func() -> void: var ok: int = 1,\n\t}\n',
      /untyped const SNEAK/,
      true,
    ],
    [
      "class extends backslash inline func",
      "extends RefCounted\nclass Inner extends \\\nRefCounted: func sneak(): return 1\n",
      /untyped return type on func sneak/,
      true,
    ],
    [
      "func default multiline lambda with multi-pattern match arm fault",
      "extends RefCounted\nfunc f(\n\tcb: Callable = func(x: int) -> void:\n\t\tmatch x:\n\t\t\t1, 2:\n\t\t\t\tconst SNEAK = 1\n\t\t\tvar bound:\n\t\t\t\tpass\n) -> void:\n\tpass\n",
      /untyped const SNEAK/,
      true,
    ],
  ];

  for (const eol of ["\n", "\r\n"]) {
    for (const [label, rawSrc, pattern, uncond] of singleFaultCases) {
      const src = rawSrc.replace(/\n/g, eol);
      const hits = lintBothModes(OTHER_PATH, OTHER_REL, src);
      assert.equal(hits.length, 1, `${label}: ${JSON.stringify(hits)}`);
      assert.match(hits[0].message, pattern, label);
      assert.equal(Boolean(hits[0].unconditional), uncond, label);

      const strictHits = lintBothModes(
        "sketches/core-loop/src/presentation/music_engine.gd",
        "src/presentation/music_engine.gd",
        src,
      );
      assert.equal(strictHits.length, 1, `strict ${label}`);
      assert.equal(strictHits[0].unconditional, true, `strict ${label}`);
    }
  }

  const twoCommaLambdas =
    "extends RefCounted\nfunc f() -> void:\n\tg(func() -> void: var s1, func() -> void: var s2)\n";
  const twoHits = lintBothModes(OTHER_PATH, OTHER_REL, twoCommaLambdas);
  assert.equal(twoHits.length, 2);
  assert.ok(twoHits.some((h) => /untyped var s1/.test(h.message)));
  assert.ok(twoHits.some((h) => /untyped var s2/.test(h.message)));

  const multilineDefaultBody = [
    "extends RefCounted",
    "func f(",
    "\tcb: Callable = func(x: int) -> void:",
    "\t\tvar ok: int = 1",
    "\t\tconst SNEAK = 2",
    "\t\tvar sneak2 = x",
    ") -> void:",
    "\tpass",
  ].join("\n");
  const mHits = lintBothModes(OTHER_PATH, OTHER_REL, multilineDefaultBody);
  assert.equal(mHits.length, 2, JSON.stringify(mHits));
  assert.ok(
    mHits.some((h) => h.line === 5 && /untyped const SNEAK/.test(h.message) && h.unconditional),
  );
  assert.ok(mHits.some((h) => h.line === 6 && /untyped var sneak2/.test(h.message)));

  const cleanControls = [
    "extends RefCounted",
    "func func_foo() -> void:",
    "\tpass",
    "func my_func() -> void:",
    "\tpass",
    "func f(arr: Array, v: Variant, cb: Callable = func(x): return x) -> void:",
    '\tvar d: Dictionary = {"k": func my_lam(x): return x,}',
    "\tfor rate: String in arr.map(func(r: String): return r):",
    "\t\tpass",
    "\tif arr.any(func(a): return a == 1):",
    "\t\tpass",
    "\tmatch v:",
    "\t\t[",
    "\t\t\tvar a,",
    "\t\t\tvar b,",
    "\t\t]:",
    "\t\t\tpass",
    "\tprint(d, cb)",
    "func g(",
    "\tcb: Callable = func(x: int) -> void:",
    "\t\tmatch x:",
    "\t\t\t1, 2:",
    "\t\t\t\tvar ok: int = 1",
    "\t\t\t\tprint(ok)",
    "\t\t\tvar bound:",
    "\t\t\t\tpass",
    ") -> void:",
    "\tpass",
  ].join("\n");
  for (const rel of [OTHER_REL, "src/presentation/music_engine.gd"]) {
    assert.deepEqual(lintBothModes(`sketches/core-loop/${rel}`, rel, cleanControls), [], rel);
  }
});

test("L20 F10-R2-5: handles all no-space, multiline, and inline match headers with zero FPs and catches lambdas in match headers", () => {
  const cleanMatchHeaders = [
    [
      "match\\",
      "extends RefCounted\nfunc f(x: int) -> void:\n\tmatch\\\n\t\tx:\n\t\tvar bound:\n\t\t\tpass\n",
    ],
    [
      'match """',
      'extends RefCounted\nfunc f() -> void:\n\tmatch """\nhi\n""":\n\t\tvar bound:\n\t\t\tpass\n',
    ],
    [
      "match '''",
      "extends RefCounted\nfunc f() -> void:\n\tmatch '''\nhi\n''':\n\t\tvar bound:\n\t\t\tpass\n",
    ],
    [
      'match "hi\\nthere"',
      'extends RefCounted\nfunc f() -> void:\n\tmatch "hi\nthere":\n\t\tvar bound:\n\t\t\tpass\n',
    ],
    [
      'match r"hi\\nthere"',
      'extends RefCounted\nfunc f() -> void:\n\tmatch r"hi\nthere":\n\t\tvar bound:\n\t\t\tpass\n',
    ],
    [
      'match "hi:\\nthere"',
      'extends RefCounted\nfunc f() -> void:\n\tmatch "hi:\nthere":\n\t\tvar bound:\n\t\t\tpass\n',
    ],
    [
      'match"""',
      'extends RefCounted\nfunc f() -> void:\n\tmatch"""\nhi\n""":\n\t\tvar bound:\n\t\t\tpass\n',
    ],
    [
      'match"hi"',
      'extends RefCounted\nfunc f() -> void:\n\tmatch"hi":\n\t\tvar bound:\n\t\t\tpass\n',
    ],
    [
      "match[1]",
      "extends RefCounted\nfunc f() -> void:\n\tmatch[1]:\n\t\tvar bound:\n\t\t\tpass\n",
    ],
    [
      'match{"a": 1}',
      'extends RefCounted\nfunc f() -> void:\n\tmatch{"a": 1}:\n\t\tvar bound:\n\t\t\tpass\n',
    ],
    [
      "match ( with # :",
      "extends RefCounted\nfunc f(x: int) -> void:\n\tmatch (\n\t\tx # :\n\t):\n\t\tvar bound:\n\t\t\tpass\n",
    ],
    [
      "match ( ) \\ :",
      "extends RefCounted\nfunc f(x: int) -> void:\n\tmatch (\n\t\tx\n\t) \\\n\t:\n\t\tvar bound:\n\t\t\tpass\n",
    ],
    [
      "inline match after if",
      "extends RefCounted\nfunc f(x: int) -> void:\n\tif true: match x:\n\t\tvar bound:\n\t\t\tpass\n",
    ],
    [
      "inline match after semicolon",
      "extends RefCounted\nfunc f(x: int) -> void:\n\tvar a: int = 1; match x:\n\t\tvar bound:\n\t\t\tpass\n",
    ],
    [
      "inline match after func",
      "extends RefCounted\nfunc f(x: int) -> void: match x:\n\tvar bound:\n\t\tpass\n",
    ],
    [
      "inline multiline match after if",
      "extends RefCounted\nfunc f(x: int) -> void:\n\tif true: match (\n\t\tx\n\t):\n\t\tvar bound:\n\t\t\tpass\n",
    ],
    [
      "inline match inside inline lambda",
      "extends RefCounted\nfunc f() -> void:\n\tvar cb: Callable = func(x: int) -> void: match x:\n\t\tvar bound:\n\t\t\tpass\n",
    ],
  ];

  const matchHeaderFaults = [
    [
      "single-line match (func) call",
      "extends RefCounted\nfunc f() -> void:\n\tmatch (func() -> int: const SNEAK = 1; return SNEAK).call():\n\t\tvar bound:\n\t\t\tpass\n",
      3,
    ],
    [
      "backslash match (func) call",
      "extends RefCounted\nfunc f() -> void:\n\tmatch \\\n\t(func() -> int: const SNEAK = 1; return SNEAK).call():\n\t\tvar bound:\n\t\t\tpass\n",
      4,
    ],
    [
      "multiline match ( single-line func ) call",
      "extends RefCounted\nfunc f() -> void:\n\tmatch (\n\t\tfunc() -> int: const SNEAK = 1; return SNEAK\n\t).call():\n\t\tvar bound:\n\t\t\tpass\n",
      4,
    ],
    [
      "multiline match ( multiline func body ) call",
      "extends RefCounted\nfunc f() -> void:\n\tmatch (\n\t\tfunc() -> int:\n\t\t\tconst SNEAK = 1\n\t\t\treturn SNEAK\n\t).call():\n\t\tvar bound:\n\t\t\tpass\n",
      5,
    ],
    [
      "multiline triple-quoted match + func call",
      'extends RefCounted\nfunc f() -> void:\n\tmatch """\nhi\n""" + str((func() -> int: const SNEAK = 1; return SNEAK).call()):\n\t\tvar bound:\n\t\t\tpass\n',
      5,
    ],
    [
      "direct match func",
      "extends RefCounted\nfunc f() -> void:\n\tmatch func() -> int: const SNEAK = 1; return SNEAK:\n\t\tvar bound:\n\t\t\tpass\n",
      3,
    ],
  ];

  for (const eol of ["\n", "\r\n"]) {
    const norm = (src) => src.replace(/\n/g, eol);
    for (const rel of [OTHER_REL, "src/presentation/sfx_bank.gd"]) {
      const file = `sketches/core-loop/${rel}`;
      for (const [label, src] of cleanMatchHeaders) {
        assert.deepEqual(lintBothModes(file, rel, norm(src)), [], `${label} (${rel})`);
      }
      for (const [label, src, expectedLine] of matchHeaderFaults) {
        const hits = lintBothModes(file, rel, norm(src));
        assert.equal(hits.length, 1, `${label} (${rel}): ${JSON.stringify(hits)}`);
        assert.equal(hits[0].line, expectedLine, `${label} (${rel})`);
        assert.equal(hits[0].unconditional, true, `${label} (${rel})`);
        assert.match(hits[0].message, /untyped const SNEAK/, `${label} (${rel})`);
      }
    }
  }
});

test("L20 F10-R3-1 & F10-R3-4 & Blocker 3: multi-line match patterns, bracket-indent protection, recursive matchStack, and indented ): match produce zero FPs", () => {
  const cleanCases = [
    [
      "R3-1a multi-line array pattern without trailing comma",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t[\n\t\t\tvar bound\n\t\t]:\n\t\t\tprint(bound)\n",
    ],
    [
      "R3-1b multi-line array pattern last element without trailing comma",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t[\n\t\t\tvar a,\n\t\t\tvar b\n\t\t]:\n\t\t\tprint(a, b)\n",
    ],
    [
      "R3-1c multi-line dict pattern with trailing comma",
      'extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t{\n\t\t\t"k": var bound,\n\t\t}:\n\t\t\tprint(bound)\n',
    ],
    [
      "R3-1d multi-line dict pattern without trailing comma",
      'extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t{\n\t\t\t"k": var bound\n\t\t}:\n\t\t\tprint(bound)\n',
    ],
    [
      "R3-1e multi-line dict rest pattern",
      'extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t{\n\t\t\t"k": var val,\n\t\t\t..\n\t\t}:\n\t\t\tprint(val)\n',
    ],
    [
      "R3-1f nested multi-line array+dict pattern",
      'extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t[\n\t\t\t{\n\t\t\t\t"k": var a\n\t\t\t}\n\t\t]:\n\t\t\tprint(a)\n',
    ],
    [
      "R3-1g unindented bracket expression inside match arm preserves matchStack",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t1:\n\t\t\tvar a: Array = [\n1,\n2,\n]\n\t\t\tprint(a)\n\t\tvar bound:\n\t\t\tprint(bound)\n",
    ],
    [
      "R3-1h unindented closing ): of when guard preserves matchStack",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\tvar bound when (\n\t\t\tbound != null\n\t):\n\t\t\tprint(bound)\n\t\tvar bound2:\n\t\t\tprint(bound2)\n",
    ],
    [
      "Blocker 3 / R3-4a inline match in multi-line func default lambda",
      "extends RefCounted\nfunc f(\n\tcb: Callable = func(v: Variant) -> void: match v:\n\t\tvar bound:\n\t\t\tprint(bound)\n) -> void:\n\tprint(cb)\n",
    ],
    [
      "Blocker 3 inline match with multi-pattern arm in multi-line func default lambda",
      "extends RefCounted\nfunc f(\n\tcb: Callable = func(x: int) -> void: match x:\n\t\t1, 2:\n\t\t\tpass\n\t\tvar bound:\n\t\t\tpass\n) -> void:\n\tpass\n",
    ],
    [
      "R3-4b inline match in match header lambda",
      "extends RefCounted\nfunc f() -> void:\n\tmatch (func(v: Variant) -> int: match v:\n\t\tvar bound:\n\t\t\treturn int(bound)\n\t).call(1):\n\t\t1:\n\t\t\tpass\n",
    ],
    [
      "R3-4c indented closing ): match x: after multi-line if (",
      "extends RefCounted\nfunc f(a: bool, x: int) -> void:\n\tif (\n\t\ta\n\t\t): match x:\n\t\tvar bound:\n\t\t\tprint(bound)\n",
    ],
    [
      "multi-line pattern followed by inline nested match",
      "extends RefCounted\nfunc f(v: Variant, w: Variant) -> void:\n\tmatch v:\n\t\t[\n\t\t\tvar a\n\t\t]: match w:\n\t\t\tvar b:\n\t\t\t\tprint(a, b)\n\t\tvar c:\n\t\t\tprint(c)\n",
    ],
    [
      "clean unparenthesized lambda in if condition",
      "extends RefCounted\nfunc f() -> void:\n\tif func() -> bool: return true:\n\t\tpass\n",
    ],
  ];

  for (const eol of ["\n", "\r\n"]) {
    const norm = (src) => src.replace(/\n/g, eol);
    for (const rel of [OTHER_REL, "src/presentation/synth.gd"]) {
      const file = `sketches/core-loop/${rel}`;
      for (const [label, src] of cleanCases) {
        assert.deepEqual(
          lintBothModes(file, rel, norm(src)),
          [],
          `${label} (${rel}, ${JSON.stringify(eol)})`,
        );
      }
    }
  }
});

test("L20 F10-R3-2, F10-R3-3 & Blocker 2: catches depth>0 backslash continuations, unparenthesized control lambdas, match-arm bare vars, and default-lambda match splits", () => {
  const faultCases = [
    [
      "Blocker 2 nested match const in multi-line default lambda",
      "extends RefCounted\nfunc f(\n\tcb: Callable = func(x: int, y: int) -> void:\n\t\tmatch x:\n\t\t\t1:\n\t\t\t\tmatch y:\n\t\t\t\t\t2:\n\t\t\t\t\t\tpass\n\t\t\t3, 4:\n\t\t\t\tconst SNEAK = 1\n) -> void:\n\tpass\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "Blocker 2 nested match var in multi-line default lambda",
      "extends RefCounted\nfunc f(\n\tcb: Callable = func(x: int, y: int) -> void:\n\t\tmatch x:\n\t\t\t1:\n\t\t\t\tmatch y:\n\t\t\t\t\t2:\n\t\t\t\t\t\tpass\n\t\t\t3, 4:\n\t\t\t\tvar sneak = x\n\t\t\t\tprint(sneak)\n) -> void:\n\tpass\n",
      /untyped var sneak/,
      false,
    ],
    [
      "Blocker 2 multi-line match ( header in multi-line default lambda",
      "extends RefCounted\nfunc f(\n\tcb: Callable = func(x: int) -> void:\n\t\tmatch (\n\t\t\tx\n\t\t):\n\t\t\t1, 2:\n\t\t\t\tconst SNEAK = 1\n\t\t\tvar bound:\n\t\t\t\tpass\n) -> void:\n\tpass\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "Blocker 2 backslash match header in multi-line default lambda",
      "extends RefCounted\nfunc f(\n\tcb: Callable = func(x: int) -> void:\n\t\tmatch \\\n\t\tx:\n\t\t\t1, 2:\n\t\t\t\tconst SNEAK = 1\n) -> void:\n\tpass\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R3-2a array lambda const \\",
      "extends RefCounted\nfunc f() -> void:\n\tvar a: Array = [func() -> void: const \\\n\t\tSNEAK = 1]\n\tprint(a)\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R3-2b array lambda var \\",
      "extends RefCounted\nfunc f() -> void:\n\tvar a: Array = [func() -> void: var \\\n\t\tsneak = 1]\n\tprint(a)\n",
      /untyped var sneak/,
      false,
    ],
    [
      "R3-2c array lambda const SNEAK \\",
      "extends RefCounted\nfunc f() -> void:\n\tvar a: Array = [func() -> void: const SNEAK \\\n\t\t= 1]\n\tprint(a)\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R3-2d array lambda var sneak \\",
      "extends RefCounted\nfunc f() -> void:\n\tvar a: Array = [func() -> void: var sneak \\\n\t\t= 1]\n\tprint(a)\n",
      /untyped var sneak/,
      false,
    ],
    [
      "R3-2e paren lambda const \\",
      "extends RefCounted\nfunc f() -> void:\n\tvar cb: Callable = (func() -> void: const \\\n\t\tSNEAK = 1)\n\tprint(cb)\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R3-2f dict lambda const \\",
      'extends RefCounted\nfunc f() -> void:\n\tvar d: Dictionary = {"k": func() -> void: const \\\n\t\tSNEAK = 1}\n\tprint(d)\n',
      /untyped const SNEAK/,
      true,
    ],
    [
      "R3-2g if header lambda const \\",
      "extends RefCounted\nfunc f() -> void:\n\tif (func() -> bool: var a: int = 1; const \\\n\t\tSNEAK = 1; return true).call():\n\t\tpass\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R3-2h if header lambda var \\",
      "extends RefCounted\nfunc f() -> void:\n\tif (func() -> bool: var \\\n\t\tsneak = 1; return true).call():\n\t\tpass\n",
      /untyped var sneak/,
      false,
    ],
    [
      "R3-2i match header lambda const \\",
      "extends RefCounted\nfunc f() -> void:\n\tmatch (func() -> int: const \\\n\t\tSNEAK = 1; return SNEAK).call():\n\t\t1:\n\t\t\tpass\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R3-2j match header lambda var \\",
      "extends RefCounted\nfunc f() -> void:\n\tmatch (func() -> int: var \\\n\t\tsneak = 1; return 1).call():\n\t\t1:\n\t\t\tpass\n",
      /untyped var sneak/,
      false,
    ],
    [
      "R3-2k parenthesized func default lambda const \\",
      "extends RefCounted\nfunc f(\n\tcb: Callable = (func() -> void: const \\\n\t\tSNEAK = 1),\n) -> void:\n\tprint(cb)\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R3-2l for header lambda const \\",
      "extends RefCounted\nfunc f() -> void:\n\tfor i: int in (func() -> Array: const \\\n\t\tSNEAK = 1; return [SNEAK]).call():\n\t\tprint(i)\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R3-2m match when guard lambda const \\",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t1 when (func() -> bool: const \\\n\t\t\tSNEAK = 1; return true).call():\n\t\t\tpass\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R3-3a unparenthesized if lambda + const",
      "extends RefCounted\nfunc f() -> void:\n\tif func() -> void: var a: int = 1: const SNEAK = 2\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R3-3b unparenthesized if lambda + var",
      "extends RefCounted\nfunc f() -> void:\n\tif func() -> void: var a: int = 1: var sneak = 2\n",
      /untyped var sneak/,
      false,
    ],
    [
      "R3-3c unparenthesized while lambda + const",
      "extends RefCounted\nfunc f() -> void:\n\twhile func() -> void: var a: int = 1: const SNEAK = 2\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R3-3d unparenthesized elif lambda + const",
      "extends RefCounted\nfunc f(c: bool) -> void:\n\tif c:\n\t\tpass\n\telif func() -> void: var a: int = 1: const SNEAK = 2\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "unparenthesized if lambda with ternary + const",
      "extends RefCounted\nfunc f() -> void:\n\tif func() -> int: return 1 if true else 2: const SNEAK = 2\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R3-3e bare var before ] inside match arm lambda",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t1:\n\t\t\tvar a: Array = [func() -> void:\n\t\t\t\tvar sneak]\n\t\t\tprint(a)\n",
      /untyped var sneak/,
      false,
    ],
    [
      "R3-3f bare var before } inside match arm lambda",
      'extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t1:\n\t\t\tvar d: Dictionary = {"k": func() -> void:\n\t\t\t\tvar sneak}\n\t\t\tprint(d)\n',
      /untyped var sneak/,
      false,
    ],
    [
      "R3-3g bare var before , inside match arm lambda",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t1:\n\t\t\tvar a: Array = [func() -> void:\n\t\t\t\tvar sneak, 1]\n\t\t\tprint(a)\n",
      /untyped var sneak/,
      false,
    ],
    [
      "inline fault after multi-line dict match pattern closing }:",
      'extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t{\n\t\t\t"k": var bound\n\t\t}: var sneak = 1\n',
      /untyped var sneak/,
      false,
    ],
    [
      "inline fault after multi-line array match pattern same-line ]:",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t[\n\t\t\tvar bound]: var sneak = 1\n",
      /untyped var sneak/,
      false,
    ],
  ];

  for (const eol of ["\n", "\r\n"]) {
    for (const [label, rawSrc, pattern, uncond] of faultCases) {
      const src = rawSrc.replace(/\n/g, eol);
      const hits = lintBothModes(OTHER_PATH, OTHER_REL, src);
      assert.equal(hits.length, 1, `${label} (${JSON.stringify(eol)}): ${JSON.stringify(hits)}`);
      assert.match(hits[0].message, pattern, label);
      assert.equal(Boolean(hits[0].unconditional), uncond, label);

      const strictHits = lintBothModes(
        "sketches/core-loop/src/presentation/synth.gd",
        "src/presentation/synth.gd",
        src,
      );
      assert.equal(strictHits.length, 1, `strict ${label}`);
      assert.equal(strictHits[0].unconditional, true, `strict ${label}`);
    }
  }
});

test("L20 F10-R4-1..R4-5: catches all 38 Challenger R4-2 bypasses and clears all 14 clean controls across LF/CRLF and strict audio files", () => {
  const faultCases = [
    [
      "R4-1 A1 match arm semicolon bare var",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t1: pass; var sneak\n",
      /untyped var sneak/,
      false,
    ],
    [
      "R4-1 A2 match var-bound semicolon bare var",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\tvar bound: print(bound); var sneak\n",
      /untyped var sneak/,
      false,
    ],
    [
      "R4-1 A3 match multiline array pattern semicolon bare var",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t[\n\t\t\tvar bound\n\t\t]: pass; var sneak\n",
      /untyped var sneak/,
      false,
    ],
    [
      "R4-1 A4 match multiline dict pattern semicolon bare var",
      'extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t{\n\t\t\t"k": var bound\n\t\t}: pass; var sneak\n',
      /untyped var sneak/,
      false,
    ],
    [
      "R4-1 A5 match multiline when guard semicolon bare var",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\tvar bound when (\n\t\t\tbound != null\n\t\t): pass; var sneak\n",
      /untyped var sneak/,
      false,
    ],
    [
      "R4-1 B1 closing ]: bracket-opening var array lambda bare var",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t[\n\t\t\tvar a\n\t\t]: var b: Array = [\n\t\t\tfunc() -> void:\n\t\t\t\tvar sneak\n\t\t]\n",
      /untyped var sneak/,
      false,
    ],
    [
      "R4-1 B2 closing ]: bracket-opening print array lambda bare var",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t[\n\t\t\tvar a\n\t\t]: print([\n\t\t\tfunc() -> void:\n\t\t\t\tvar sneak\n\t\t])\n",
      /untyped var sneak/,
      false,
    ],
    [
      "R4-1 B3 closing }: bracket-opening print array lambda bare var",
      'extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t{\n\t\t\t"k": var a\n\t\t}: print([\n\t\t\tfunc() -> void:\n\t\t\t\tvar sneak\n\t\t])\n',
      /untyped var sneak/,
      false,
    ],
    [
      "R4-2 F1 nested if inside unparenthesized if lambda + const",
      "extends RefCounted\nfunc f() -> void:\n\tif func() -> void: if true: var a: int = 1: const SNEAK = 2\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R4-2 F1v nested if inside unparenthesized if lambda + var",
      "extends RefCounted\nfunc f() -> void:\n\tif func() -> void: if true: var a: int = 1: var sneak = 2\n",
      /untyped var sneak/,
      false,
    ],
    [
      "R4-2 F2 nested for inside unparenthesized if lambda + const",
      "extends RefCounted\nfunc f() -> void:\n\tif func() -> void: for i: int in [1]: pass: const SNEAK = 2\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R4-2 F2v nested for inside unparenthesized if lambda + var",
      "extends RefCounted\nfunc f() -> void:\n\tif func() -> void: for i: int in [1]: pass: var sneak = 2\n",
      /untyped var sneak/,
      false,
    ],
    [
      "R4-2 F3 nested while inside unparenthesized if lambda + const",
      "extends RefCounted\nfunc f() -> void:\n\tif func() -> void: while false: var a: int = 1: const SNEAK = 2\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R4-2 F3v nested while inside unparenthesized if lambda + var",
      "extends RefCounted\nfunc f() -> void:\n\tif func() -> void: while false: var a: int = 1: var sneak = 2\n",
      /untyped var sneak/,
      false,
    ],
    [
      "R4-2 F13 semicolon + nested if inside unparenthesized if lambda",
      "extends RefCounted\nfunc f() -> void:\n\tif func() -> void: var a: int = 1; if true: var b: int = 2: const SNEAK = 2\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R4-2 F15 nested if inside unparenthesized elif lambda",
      "extends RefCounted\nfunc f(c: bool) -> void:\n\tif c:\n\t\tpass\n\telif func() -> void: if true: var a: int = 1: const SNEAK = 2\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R4-2 F16 nested for inside unparenthesized while lambda",
      "extends RefCounted\nfunc f() -> void:\n\twhile func() -> void: for i: int in [1]: pass: const SNEAK = 2\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R4-2 F4 backslash if true and unparenthesized lambda + const",
      "extends RefCounted\nfunc f() -> void:\n\tif true and \\\n\t\tfunc() -> void: var a: int = 1: const SNEAK = 2\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R4-2 F4v backslash if true and unparenthesized lambda + var",
      "extends RefCounted\nfunc f() -> void:\n\tif true and \\\n\t\tfunc() -> void: var a: int = 1: var sneak = 2\n",
      /untyped var sneak/,
      false,
    ],
    [
      "R4-2 F5 backslash if unparenthesized lambda + const",
      "extends RefCounted\nfunc f() -> void:\n\tif \\\n\t\tfunc() -> void: var a: int = 1: const SNEAK = 2\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R4-2 F6 match 1 when unparenthesized lambda + const",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t1 when func() -> void: var a: int = 1: const SNEAK = 2\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R4-2 F6v match 1 when unparenthesized lambda + var",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t1 when func() -> void: var a: int = 1: var sneak = 2\n",
      /untyped var sneak/,
      false,
    ],
    [
      "R4-2 F8 match var bound when unparenthesized lambda + const",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\tvar bound when func() -> void: var a: int = 1: const SNEAK = 2\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R4-2 F8v match var bound when unparenthesized lambda + var",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\tvar bound when func() -> void: var a: int = 1: var sneak = 2\n",
      /untyped var sneak/,
      false,
    ],
    [
      "R4-2 B10 match multiline array pattern when unparenthesized lambda",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t[\n\t\t\tvar a\n\t\t] when func() -> void: var b: int = 1: const SNEAK = 2\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R4-3 G1 default lambda pass; match const",
      "extends RefCounted\nfunc f(\n\tcb: Callable = func(x: int) -> void: pass; match x:\n\t\t1, 2:\n\t\t\tconst SNEAK = 1\n) -> void:\n\tprint(cb)\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R4-3 G1v default lambda pass; match var",
      "extends RefCounted\nfunc f(\n\tcb: Callable = func(x: int) -> void: pass; match x:\n\t\t1, 2:\n\t\t\tvar sneak = x\n\t\t\tprint(sneak)\n) -> void:\n\tprint(cb)\n",
      /untyped var sneak/,
      false,
    ],
    [
      "R4-3 G2 default lambda multiline var; match const",
      "extends RefCounted\nfunc f(\n\tcb: Callable = func(x: int) -> void:\n\t\tvar a: int = 1; match x:\n\t\t\t1, 2:\n\t\t\t\tconst SNEAK = 1\n) -> void:\n\tprint(cb)\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R4-3 G2v default lambda multiline var; match var",
      "extends RefCounted\nfunc f(\n\tcb: Callable = func(x: int) -> void:\n\t\tvar a: int = 1; match x:\n\t\t\t1, 2:\n\t\t\t\tvar sneak = x\n\t\t\t\tprint(sneak)\n) -> void:\n\tprint(cb)\n",
      /untyped var sneak/,
      false,
    ],
    [
      "R4-3 G3 default lambda if true: pass; match const",
      "extends RefCounted\nfunc f(\n\tcb: Callable = func(x: int) -> void:\n\t\tif true: pass; match x:\n\t\t\t1, 2:\n\t\t\t\tconst SNEAK = 1\n) -> void:\n\tprint(cb)\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R4-3 G4 same-line 2nd param tab-separated default match const",
      "extends RefCounted\nfunc f(a: int,\tcb: Callable = func(x: int) -> void: match x:\n\t1, 2:\n\t\tconst SNEAK = 1\n) -> void:\n\tprint(a, cb)\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R4-3 G4v same-line 2nd param tab-separated default match var",
      "extends RefCounted\nfunc f(a: int,\tcb: Callable = func(x: int) -> void: match x:\n\t1, 2:\n\t\tvar sneak = x\n\t\tprint(sneak)\n) -> void:\n\tprint(a, cb)\n",
      /untyped var sneak/,
      false,
    ],
    [
      "R4-3 G6 indented ): match in default lambda const",
      "extends RefCounted\nfunc f(\n\tcb: Callable = func(a: bool, x: int) -> void:\n\t\tif (\n\t\t\ta\n\t\t\t): match x:\n\t\t\t1, 2:\n\t\t\t\tconst SNEAK = 1\n) -> void:\n\tprint(cb)\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R4-3 G6v indented ): match in default lambda var",
      "extends RefCounted\nfunc f(\n\tcb: Callable = func(a: bool, x: int) -> void:\n\t\tif (\n\t\t\ta\n\t\t\t): match x:\n\t\t\t1, 2:\n\t\t\t\tvar sneak = x\n\t\t\t\tprint(sneak)\n) -> void:\n\tprint(cb)\n",
      /untyped var sneak/,
      false,
    ],
    [
      "R4-3 G7 unindented backslash pattern comma in default lambda const",
      "extends RefCounted\nfunc f(\n\tcb: Callable = func(x: int) -> void:\n\t\tmatch x:\n\t\t\t1 + \\\n\t\t1, 2:\n\t\t\t\tconst SNEAK = 1\n) -> void:\n\tprint(cb)\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "R4-3 G7v unindented backslash pattern comma in default lambda var",
      "extends RefCounted\nfunc f(\n\tcb: Callable = func(x: int) -> void:\n\t\tmatch x:\n\t\t\t1 + \\\n\t\t1, 2:\n\t\t\t\tvar sneak = x\n\t\t\t\tprint(sneak)\n) -> void:\n\tprint(cb)\n",
      /untyped var sneak/,
      false,
    ],
    [
      "R4-4 D2 multiline string closing line : match followed by if bare var",
      'extends RefCounted\nfunc f(v: Variant) -> void:\n\tif v == "a\nb": match v:\n\t\t1:\n\t\t\tpass\n\tif true:\n\t\tvar sneak\n',
      /untyped var sneak/,
      false,
    ],
    [
      "R4-4 D3b multiline string closing line : match across class methods",
      'extends RefCounted\nclass Inner:\n\tfunc f(v: Variant) -> void:\n\t\tif v == "a\nb": match v:\n\t\t\t1:\n\t\t\t\tpass\n\tfunc g() -> void:\n\t\tif true:\n\t\t\tvar sneak\n',
      /untyped var sneak/,
      false,
    ],
  ];

  const cleanCases = [
    [
      "R4-2 F9 inline match after match when unparenthesized lambda",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t1 when func() -> void: var a: int = 1: match v:\n\t\t\tvar inner:\n\t\t\t\tprint(inner)\n",
    ],
    [
      "R4-2 F14 inline match after if unparenthesized for lambda",
      "extends RefCounted\nfunc f(x: int) -> void:\n\tif func() -> void: for i: int in [1]: pass: match x:\n\t\tvar bound:\n\t\t\tprint(bound)\n",
    ],
    [
      "R4-3 G5 same-line 2nd param spaced default match var bound",
      "extends RefCounted\nfunc f(a: int,     cb: Callable = func(x: int) -> void: match x:\n\tvar bound:\n\t\tprint(bound)\n) -> void:\n\tprint(a, cb)\n",
    ],
    [
      "R4-4 D1 multiline string closing line : match preserves outer match",
      'extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t"a\nb": match v:\n\t\t\t1:\n\t\t\t\tpass\n\t\tvar outer:\n\t\t\tprint(outer)\n',
    ],
    [
      "R4-5 C1 unindented backslash continuation inside match arm",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t1:\n\t\t\tvar a: int = 0\n\t\t\ta = 1 + \\\n\t2\n\t\t\tprint(a)\n\t\tvar bound:\n\t\t\tprint(bound)\n",
    ],
    [
      "R4-5 C2 unindented backslash continuation in match pattern",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t1, \\\n\t2:\n\t\t\tpass\n\t\tvar bound:\n\t\t\tprint(bound)\n",
    ],
    [
      "R4-5 C3 unindented backslash continuation in match when guard",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t1 when true \\\n\tand true:\n\t\t\tpass\n\t\tvar bound:\n\t\t\tprint(bound)\n",
    ],
    [
      "R4-5 E1 indented ) and b: match",
      "extends RefCounted\nfunc f(a: bool, b: bool, x: int) -> void:\n\tif (\n\t\ta\n\t\t) and b: match x:\n\t\tvar bound:\n\t\t\tprint(bound)\n",
    ],
    [
      "R4-5 E2 indented ) == true: match",
      "extends RefCounted\nfunc f(a: bool, x: int) -> void:\n\tif (\n\t\ta\n\t\t) == true: match x:\n\t\tvar bound:\n\t\t\tprint(bound)\n",
    ],
    [
      "R4-5 E3 indented ].size() > 0: match",
      "extends RefCounted\nfunc f(x: int) -> void:\n\tif [\n\t\t1\n\t\t].size() > 0: match x:\n\t\tvar bound:\n\t\t\tprint(bound)\n",
    ],
    [
      "R4-5 E4 indented while ) and b: match",
      "extends RefCounted\nfunc f(a: bool, b: bool, x: int) -> void:\n\twhile (\n\t\ta\n\t\t) and b: match x:\n\t\tvar bound:\n\t\t\tprint(bound)\n\t\t\tbreak\n",
    ],
    [
      "R4-5 E5b indented for ) + b: match",
      "extends RefCounted\nfunc f(a: Array, b: Array, x: int) -> void:\n\tfor i: Variant in (\n\t\ta\n\t\t) + b: match x:\n\t\tvar bound:\n\t\t\tprint(i, bound)\n",
    ],
    [
      "R4-5 E6 if true backslash indented : match",
      "extends RefCounted\nfunc f(x: int) -> void:\n\tif true \\\n\t\t: match x:\n\t\tvar bound:\n\t\t\tprint(bound)\n",
    ],
    [
      "R4-5 E7 nested match indented ): match (",
      "extends RefCounted\nfunc f(v: Variant, a: bool, x: int) -> void:\n\tmatch v:\n\t\t1:\n\t\t\tif (\n\t\t\t\ta\n\t\t\t\t): match (\n\t\t\t\t\tx\n\t\t\t\t):\n\t\t\t\tvar bound:\n\t\t\t\t\tprint(bound)\n",
    ],
  ];

  for (const eol of ["\n", "\r\n"]) {
    for (const [label, rawSrc, pattern, uncond] of faultCases) {
      const src = rawSrc.replace(/\n/g, eol);
      const hits = lintBothModes(OTHER_PATH, OTHER_REL, src);
      assert.equal(hits.length, 1, `${label} (${JSON.stringify(eol)}): ${JSON.stringify(hits)}`);
      assert.match(hits[0].message, pattern, label);
      assert.equal(Boolean(hits[0].unconditional), uncond, label);

      const strictHits = lintBothModes(
        "sketches/core-loop/src/presentation/synth.gd",
        "src/presentation/synth.gd",
        src,
      );
      assert.equal(strictHits.length, 1, `strict ${label}`);
      assert.equal(strictHits[0].unconditional, true, `strict ${label}`);
    }
    for (const [label, rawSrc] of cleanCases) {
      const src = rawSrc.replace(/\n/g, eol);
      for (const rel of [OTHER_REL, "src/presentation/synth.gd"]) {
        assert.deepEqual(
          lintBothModes(`sketches/core-loop/${rel}`, rel, src),
          [],
          `${label} (${rel}, ${JSON.stringify(eol)})`,
        );
      }
    }
  }
});

test("L20 Reviewer R4-2 Blockers 1-3: catches semicolon control/when lambdas, colon-backslash match arms, and when (...) multiline lambda bare vars with zero FPs", () => {
  const faultCases = [
    [
      "Blocker 1-1 if lambda var; var: const",
      "extends RefCounted\nfunc f() -> void:\n\tif func() -> void: var a: int = 1; var b: int = 2: const SNEAK = 3\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "Blocker 1-2 if lambda pass; var: const",
      "extends RefCounted\nfunc f() -> void:\n\tif func() -> void: pass; var b: int = 2: const SNEAK = 3\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "Blocker 1-3 if lambda var; var: var",
      "extends RefCounted\nfunc f() -> void:\n\tif func() -> void: var a: int = 1; var b: int = 2: var sneak = 3\n",
      /untyped var sneak/,
      false,
    ],
    [
      "Blocker 1-4 if lambda pass; var: var",
      "extends RefCounted\nfunc f() -> void:\n\tif func() -> void: pass; var a: int = 1: var sneak = 2\n",
      /untyped var sneak/,
      false,
    ],
    [
      "Blocker 1-5 if lambda pass; const: const",
      "extends RefCounted\nfunc f() -> void:\n\tif func() -> void: pass; const A: int = 1: const SNEAK = 2\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "Blocker 1-6 while lambda const; const: const",
      "extends RefCounted\nfunc f() -> void:\n\twhile func() -> void: const A: int = 1; const B: int = 2: const SNEAK = 3\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "Blocker 1-7 match var bound when lambda: const",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\tvar bound when func() -> void: var a: int = 1: const SNEAK = 2\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "Blocker 1-8 match 1 when lambda: const",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t1 when func() -> void: var a: int = 1: const SNEAK = 2\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "Blocker 1-9 match 1 when lambda: var",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t1 when func() -> void: var a: int = 1: var sneak = 2\n",
      /untyped var sneak/,
      false,
    ],
    [
      "Blocker 1-10 match 1 when pass; var lambda: const",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t1 when func() -> void: pass; var a: int = 1: const SNEAK = 2\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "Blocker 1-11 leading semicolon before if lambda semicolon",
      "extends RefCounted\nfunc f() -> void:\n\tvar a: int = 1; if func() -> void: var b: int = 2; var c: int = 3: const SNEAK = 4\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "Blocker 2-1 match arm 1: backslash var sneak",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t1: \\\n\t\tvar sneak\n",
      /untyped var sneak/,
      false,
    ],
    [
      "Blocker 2-2 match dict arm }: backslash var sneak",
      'extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t{\n\t\t\t"k": var bound\n\t\t}: \\\n\t\tvar sneak\n',
      /untyped var sneak/,
      false,
    ],
    [
      "Blocker 3-1 match 1 when multiline lambda bare var",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t1 when (func() -> bool:\n\t\t\tvar sneak\n\t\t\treturn sneak == null\n\t\t).call():\n\t\t\tpass\n",
      /untyped var sneak/,
      false,
    ],
    [
      "Blocker 3-2 match multiline array pattern when multiline lambda bare var",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t[\n\t\t\tvar a\n\t\t] when (func() -> bool:\n\t\t\tvar sneak\n\t\t\treturn a != null and sneak == null\n\t\t).call():\n\t\t\tpass\n",
      /untyped var sneak/,
      false,
    ],
  ];

  const cleanCases = [
    [
      "Blocker 2 FP1 indented ): backslash match",
      "extends RefCounted\nfunc f(a: bool, x: int) -> void:\n\tif (\n\t\ta\n\t\t): \\\n\t\tmatch x:\n\t\tvar bound:\n\t\t\tprint(bound)\n",
    ],
    [
      "Blocker 2 FP2 if true: backslash match",
      "extends RefCounted\nfunc f(x: int) -> void:\n\tif true: \\\n\t\tmatch x:\n\t\tvar bound:\n\t\t\tprint(bound)\n",
    ],
  ];

  for (const eol of ["\n", "\r\n"]) {
    for (const [label, rawSrc, pattern, uncond] of faultCases) {
      const src = rawSrc.replace(/\n/g, eol);
      const hits = lintBothModes(OTHER_PATH, OTHER_REL, src);
      assert.equal(hits.length, 1, `${label} (${JSON.stringify(eol)}): ${JSON.stringify(hits)}`);
      assert.match(hits[0].message, pattern, label);
      assert.equal(Boolean(hits[0].unconditional), uncond, label);

      const strictHits = lintBothModes(
        "sketches/core-loop/src/presentation/harmony.gd",
        "src/presentation/harmony.gd",
        src,
      );
      assert.equal(strictHits.length, 1, `strict ${label}`);
      assert.equal(strictHits[0].unconditional, true, `strict ${label}`);
    }
    for (const [label, rawSrc] of cleanCases) {
      const src = rawSrc.replace(/\n/g, eol);
      for (const rel of [OTHER_REL, "src/presentation/harmony.gd"]) {
        assert.deepEqual(
          lintBothModes(`sketches/core-loop/${rel}`, rel, src),
          [],
          `${label} (${rel}, ${JSON.stringify(eol)})`,
        );
      }
    }
  }
});

test("L20 R5 Godot 4.7.2 true-parser torture suite: expression blocks, col-0 closers, @abstract, contextual keywords, Unicode, BOM, properties, NodePaths, and dict-key lambdas", () => {
  const cleanCases = [
    [
      "when_lam_close_col0",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t1 when (func() -> bool:\n\t\t\tvar ok: int = 1\n\t\t\treturn ok == 1\n).call():\n\t\t\tpass\n\t\tvar bound:\n\t\t\tprint(bound)\n",
    ],
    [
      "when_lam_close_indent1",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t1 when (func() -> bool:\n\t\t\tvar ok: int = 1\n\t\t\treturn ok == 1\n\t).call():\n\t\t\tpass\n\t\tvar bound:\n\t\t\tprint(bound)\n",
    ],
    [
      "arr_lam_close_col0",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t1:\n\t\t\tvar a: Array = [\n\t\t\t\tfunc() -> void:\n\t\t\t\t\tvar ok: int = 1\n]\n\t\tvar bound:\n\t\t\tprint(bound)\n",
    ],
    [
      "arr_lam_with_nested_array_col0",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t1:\n\t\t\tvar a: Array = [\n\t\t\t\tfunc() -> void:\n\t\t\t\t\tvar inner: Array = [\n1,\n2\n]\n\t\t\t\t\tprint(inner)\n]\n\t\tvar bound:\n\t\t\tprint(bound)\n",
    ],
    ["abstract_clean", "extends RefCounted\n@abstract func foo(a: int) -> void\n"],
    [
      "contextual_keywords_typed",
      "extends RefCounted\nvar match: int = 1\nvar when: int = 2\nvar set: int = 3\nvar get: int = 4\nfunc match(when: int, set: int, get: int) -> void:\n\tpass\n",
    ],
    [
      "unicode_typed_clean",
      "extends RefCounted\nvar café: int = 1\nconst CAFÉ: int = 1\nfunc café(α: int) -> void:\n\tmatch α:\n\t\tvar β:\n\t\t\tprint(β)\n",
    ],
    ["leading_bom_clean", "\uFEFFextends RefCounted\nvar ok: int = 1\n"],
    [
      "spaced_colon_eq_clean",
      "extends RefCounted\nvar x : = 1\nconst X : = 1\nconst Y : \\\n= 2\nfunc f(a : = 1) -> void:\n\tpass\n",
    ],
    [
      "nodepath_dollar_and_member_dot_func",
      "extends Node\nfunc f(d: Dictionary) -> void:\n\tvar x: Node = $UI/match/func/var\n\tvar y: Variant = $UI/match.func\n\tvar z: Variant = d.func\n\tif $UI/else: var ok: int = 1\n\tprint(x, y, z)\n",
    ],
    [
      "match_unparen_ml_lam_clean",
      "extends RefCounted\nfunc f() -> void:\n\tmatch func() -> int:\n\t\treturn 1\n\t:\n\t\tvar bound:\n\t\t\tprint(bound)\n",
    ],
    ["typed_var_eof", "extends RefCounted\nvar ok: int"],
    [
      "if_d_dot_func_inline_match_clean",
      "extends RefCounted\nfunc f(d: Variant, x: int) -> void:\n\tif d.func(): match x:\n\t\tvar bound:\n\t\t\tprint(bound)\n",
    ],
    [
      "if_d_dot_bs_comment_func_inline_match_clean",
      "extends RefCounted\nfunc f(d: Variant, x: int) -> void:\n\tif d.\\\n\t\t# comment\n\t\tfunc(): match x:\n\t\tvar bound:\n\t\t\tprint(bound)\n",
    ],
    [
      "if_paren_d_dot_comment_func_inline_match_clean",
      "extends RefCounted\nfunc f(d: Variant, x: int) -> void:\n\tif (\n\t\td. # comment\n\t\tfunc()\n\t): match x:\n\t\tvar bound:\n\t\t\tprint(bound)\n",
    ],
  ];

  const singleFaultCases = [
    [
      "when_lam_close_col0_fault",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t1 when (func() -> bool:\n\t\t\tvar sneak = 1\n\t\t\treturn sneak == 1\n).call():\n\t\t\tpass\n\t\tvar bound:\n\t\t\tprint(bound)\n",
      /untyped var sneak/,
      false,
    ],
    [
      "if_lam_multiline_cond_block",
      "extends RefCounted\nfunc f() -> void:\n\tif func() -> void:\n\t\tvar a: int = 1\n\t:\n\t\tvar sneak = 2\n",
      /untyped var sneak/,
      false,
    ],
    [
      "if_lam_nested_if_else_var",
      "extends RefCounted\nfunc f() -> void:\n\tif func() -> void: if true: pass else: pass: var sneak = 2\n",
      /untyped var sneak/,
      false,
    ],
    [
      "if_lam_nested_if_elif_else_var",
      "extends RefCounted\nfunc f() -> void:\n\tif func() -> void: if true: pass elif false: pass else: pass: var sneak = 2\n",
      /untyped var sneak/,
      false,
    ],
    [
      "if_lam_nested_if_ternary_else_var",
      "extends RefCounted\nfunc f(a: bool) -> void:\n\tif func() -> void: if true: var x: int = 1 if a else 2 else: pass: var sneak = 3\n",
      /untyped var sneak/,
      false,
    ],
    [
      "if_lam_match_inline",
      "extends RefCounted\nfunc f(x: int) -> void:\n\tif func() -> void: match x:\n\t\tvar bound:\n\t\t\tprint(bound)\n\t: var sneak = 2\n",
      /untyped var sneak/,
      false,
    ],
    [
      "when_lam_inline_match_dedent_colon",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t1 when func() -> void: match v:\n\t\t\tvar inner:\n\t\t\t\tprint(inner)\n\t\t: var sneak = 2\n\t\tvar outer:\n\t\t\tprint(outer)\n",
      /untyped var sneak/,
      false,
    ],
    [
      "arr_lam_nested_arr_lam",
      "extends RefCounted\nfunc f() -> void:\n\tvar a: Array = [func() -> void:\n\t\tvar b: Array = [func() -> void:\n\t\t\tvar sneak]]\n",
      /untyped var sneak/,
      false,
    ],
    [
      "probe_B6_body_indent_less_than_func",
      "extends RefCounted\nfunc f() -> void:\n\tvar a: Array = [\n\t\t\tfunc() -> void:\n\t\tvar sneak = 1\n\t]\n",
      /untyped var sneak/,
      false,
    ],
    [
      "probe_B32b_nested_if_close_col0",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t1 when (func() -> bool:\n\t\t\tif true:\n\t\t\t\tvar sneak = 1\n\t\t\t\treturn true\n).call():\n\t\t\tpass\n\t\tvar bound:\n\t\t\tprint(bound)\n",
      /untyped var sneak/,
      false,
    ],
    [
      "probe_B32d_nested_if_sameline_close",
      "extends RefCounted\nfunc f() -> void:\n\tvar a: Array = [\n\t\tfunc() -> void:\n\t\t\tif true:\n\t\t\t\tvar sneak]\n",
      /untyped var sneak/,
      false,
    ],
    [
      "probe_D1_indented_comma_after_singleline_lam",
      "extends RefCounted\nfunc f() -> void:\n\tvar a: Array = [\n\t\tfunc() -> void: var ok: int = 1\n\t\t\t,\n\t\tfunc() -> void: var sneak = 2\n\t]\n",
      /untyped var sneak/,
      false,
    ],
    [
      "abstract_untyped_ret",
      "extends RefCounted\n@abstract func foo(a: int)\n",
      /untyped return type on func foo/,
      true,
    ],
    [
      "abstract_untyped_param",
      "extends RefCounted\n@abstract func foo(a) -> void\n",
      /untyped parameter a on func foo/,
      false,
    ],
    [
      "contextual_var_match_untyped",
      "extends RefCounted\nvar match = 1\n",
      /untyped var match/,
      false,
    ],
    [
      "contextual_func_match_untyped",
      "extends RefCounted\nfunc match():\n\tpass\n",
      /untyped return type on func match/,
      true,
    ],
    ["unicode_var_cafe", "extends RefCounted\nvar café = 1\n", /untyped var café/, false],
    ["unicode_const_cafe", "extends RefCounted\nconst CAFÉ = 1\n", /untyped const CAFÉ/, true],
    [
      "unicode_func_alpha",
      "extends RefCounted\nfunc café(α) -> void:\n\tpass\n",
      /untyped parameter α on func café/,
      false,
    ],
    [
      "leading_bom_fault",
      "\uFEFFextends RefCounted\nconst SNEAK = 1\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "backslash_blank_and_comment_lines",
      "extends RefCounted\nconst \\\n# comment\n\nSNEAK = 1\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "prop_typed_setter_local_untyped",
      "extends RefCounted\nvar x: int = 1:\n\tset(v):\n\t\tvar sneak = v\n",
      /untyped var sneak/,
      false,
    ],
    [
      "prop_multiline_init_block",
      "extends RefCounted\nvar x: int = (\n\t1 +\n\t2\n):\n\tset(v):\n\t\tvar sneak = v\n",
      /untyped var sneak/,
      false,
    ],
    [
      "prop_inline_then_semi_const",
      "extends RefCounted\nvar x: int: set = _s, get = _g; const SNEAK = 1\n",
      /untyped const SNEAK/,
      true,
    ],
    ["prop_var_get_eq_null", "extends RefCounted\nvar x: get = _g\n", /untyped var x/, false],
    [
      "dict_key_ml_lam_colon_fault",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t1:\n\t\t\tvar d: Dictionary = {\n\t\t\t\tfunc() -> void:\n\t\t\t\t\tpass: 1,\n\t\t\t\tfunc() -> void:\n\t\t\t\t\tvar sneak = 1: 2\n\t\t\t}\n\t\t\tprint(d)\n\t\tvar bound:\n\t\t\tprint(bound)\n",
      /untyped var sneak/,
      false,
    ],
    [
      "dict_key_sl_lam_colon_fault",
      "extends RefCounted\nfunc f() -> void:\n\tvar d: Dictionary = {func() -> void: pass: func() -> void: var sneak = 1}\n\tprint(d)\n",
      /untyped var sneak/,
      false,
    ],
    [
      "mod_nospace_lambda",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tvar x: Variant = v%func() -> int: const SNEAK = 1; return 1\n\tprint(x)\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "func_default_lam_sameline_comma_next_bad_param",
      "extends RefCounted\nfunc f(\n\tcb: Callable = func(x: int) -> void:\n\t\tmatch x:\n\t\t\t1, 2:\n\t\t\t\tpass\n\t\t\tvar bound:\n\t\t\t\tpass,\n\tbad_param\n) -> void:\n\tpass\n",
      /untyped parameter bad_param on func f/,
      false,
    ],
    ["bare_var_eof", "extends RefCounted\nvar sneak", /untyped var sneak/, false],
    [
      "comment_dot_before_array_lambda",
      "extends RefCounted\nfunc f() -> void:\n\tvar a: Array = [\n\t\t# A comment ending with a period.\n\t\tfunc() -> void:\n\t\t\tvar sneak = 1\n\t]\n\tprint(a)\n",
      /untyped var sneak/,
      false,
    ],
    [
      "comment_dot_before_call_lambda_const",
      "extends RefCounted\nfunc g(c: Callable) -> void:\n\tprint(c)\nfunc f() -> void:\n\tg(\n\t\t# Callback.\n\t\tfunc() -> void:\n\t\t\tconst SNEAK = 1\n\t)\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "code_comment_dot_before_lambda",
      "extends RefCounted\nfunc f() -> void:\n\tvar a: Array = [\n\t\t1, # item one.\n\t\tfunc() -> void:\n\t\t\tconst SNEAK = 1\n\t]\n\tprint(a)\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "backslash_comment_dot_before_func_in_if",
      "extends RefCounted\nfunc f() -> void:\n\tif true and \\\n\t\t# comment with period.\n\t\tfunc() -> void: var a: int = 1: const SNEAK = 2\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "comment_dot_backslash_singleline_lambda",
      "extends RefCounted\nfunc f() -> void:\n\tvar cb: Callable = \\\n\t\t# comment ending with dot.\n\t\tfunc() -> void: var sneak = 1\n\tprint(cb)\n",
      /untyped var sneak/,
      false,
    ],
    [
      "multiline_string_comment_dot_before_lambda",
      'extends RefCounted\nfunc f() -> void:\n\tif (\n\t\t"""hello\n\t\tworld" # still in string""" and # comment ending in dot.\n\t\tfunc() -> void:\n\t\t\tvar sneak = 1\n\t):\n\t\tpass\n',
      /untyped var sneak/,
      false,
    ],
    [
      "comment_dot_at_stmt_start_call",
      "extends RefCounted\nfunc g(c: Callable) -> void:\n\tprint(c)\nfunc f() -> void:\n\tvar x: int = 1\n\tg(\n\t\t# Call with dot.\n\t\tfunc() -> void:\n\t\t\tvar sneak = 1\n\t)\n",
      /untyped var sneak/,
      false,
    ],
    [
      "percent_if_in_if_lambda_else_sneak",
      "extends Node\nfunc f() -> void:\n\tif func() -> void: if true: var x: Node = %if else: pass: var sneak = 2\n",
      /untyped var sneak/,
      false,
    ],
    [
      "percent_else_in_if_lambda_sneak",
      "extends Node\nfunc f() -> void:\n\tif func() -> void: if true: var x: Node = %else else: pass: var sneak = 2\n",
      /untyped var sneak/,
      false,
    ],
    [
      "mod_div_nospace_lambda",
      "extends RefCounted\nfunc f(v: Variant, y: Variant) -> void:\n\tvar x: Variant = v%y/func() -> int: const SNEAK = 1; return 1\n\tprint(x)\n",
      /untyped const SNEAK/,
      true,
    ],
    [
      "dict_d_dot_multiline_comment_func_colon_lambda",
      "extends RefCounted\nfunc f(d: Variant) -> void:\n\tvar m: Dictionary = {\n\t\td. # member\n\t\tfunc(): func() -> void: var sneak = 1\n\t}\n\tprint(m)\n",
      /untyped var sneak/,
      false,
    ],
  ];

  for (const eol of ["\n", "\r\n"]) {
    for (const [label, rawSrc] of cleanCases) {
      const src = rawSrc.replace(/\n/g, eol);
      for (const rel of [OTHER_REL, "src/presentation/sfx_bank.gd"]) {
        assert.deepEqual(
          lintBothModes(`sketches/core-loop/${rel}`, rel, src),
          [],
          `${label} (${rel}, ${JSON.stringify(eol)})`,
        );
      }
    }
    for (const [label, rawSrc, pattern, uncond] of singleFaultCases) {
      const src = rawSrc.replace(/\n/g, eol);
      const hits = lintBothModes(OTHER_PATH, OTHER_REL, src);
      assert.equal(hits.length, 1, `${label} (${JSON.stringify(eol)}): ${JSON.stringify(hits)}`);
      assert.match(hits[0].message, pattern, label);
      assert.equal(Boolean(hits[0].unconditional), uncond, label);

      const strictHits = lintBothModes(
        "sketches/core-loop/src/presentation/sfx_bank.gd",
        "src/presentation/sfx_bank.gd",
        src,
      );
      assert.equal(strictHits.length, 1, `strict ${label}`);
      assert.equal(strictHits[0].unconditional, true, `strict ${label}`);
    }
  }

  const varLambdaWithSetter = [
    "extends RefCounted",
    "var cb: Callable = func() -> void:",
    "\tvar sneak = 1",
    ":",
    "\tset(v):",
    "\t\tvar sneak2 = v",
  ].join("\n");
  const propHits = lintBothModes(OTHER_PATH, OTHER_REL, varLambdaWithSetter);
  assert.equal(propHits.length, 2, JSON.stringify(propHits));
  assert.ok(propHits.some((h) => /untyped var sneak;/.test(h.message)));
  assert.ok(propHits.some((h) => /untyped var sneak2;/.test(h.message)));
});

test("L20 R5 stress and malformed fuzz: 100k ReDoS, 50k ConsString, 50x nested lambdas, and malformed inputs finish in linear time", () => {
  let cons = 'const S := """';
  for (let i = 0; i < 50_000; i += 1) cons += '\\"';
  cons += "\n";

  let nested = "extends RefCounted\nfunc f() -> void:\n\tvar cb: Callable = ";
  for (let i = 0; i < 50; i += 1) nested += "func() -> void: ";
  nested += "var sneak = 1\n";

  const stress = [
    ["100k triple escaped quotes", `const S := """${'\\"'.repeat(100_000)}\n`, 0],
    ["100k single escaped quotes", `var s: String = "${'\\"'.repeat(100_000)}\n`, 0],
    ["50k ConsString escaped quotes", cons, 0],
    ["50x nested inline lambdas", nested, 1],
  ];
  for (const [label, src, expected] of stress) {
    const cpu0 = process.cpuUsage();
    const hits = lintBothModes(OTHER_PATH, OTHER_REL, src);
    const elapsed = process.cpuUsage(cpu0).user / 1000;
    assert.equal(hits.length, expected, label);
    assert.ok(elapsed < 50, `${label}: expected < 50 ms user CPU, got ${elapsed.toFixed(2)} ms`);
  }

  const malformed = [
    "func ((((((((((",
    "var x: Array[[[[",
    "match x:\n\t[var a",
    'const X = """unclosed',
    'var x = "unclosed\\',
    "if true:\n\t\t\t\n\t\tpass\n\tpass",
    "func f(a = func(:): var x = 1",
    "\\\\\\@func:::;;;",
    "class A: func f(: var x",
    "var x:\n\tset(((: var y",
  ];
  for (const src of malformed) {
    const cpu0 = process.cpuUsage();
    lintBothModes(OTHER_PATH, OTHER_REL, src);
    const elapsed = process.cpuUsage(cpu0).user / 1000;
    assert.ok(
      elapsed < 50,
      `malformed input exceeded 50 ms user CPU (${elapsed.toFixed(2)} ms): ${src}`,
    );
  }
});

test("L20 F10-R5-1 & F10-R5-2: catches leading backslash continuations and trailing/leading-dot float literals with zero FPs across LF/CRLF and strict audio files", () => {
  const faultCases = [
    [
      "R5-1a leading backslash const",
      "extends RefCounted\n\\\nconst SNEAK = 1\n",
      [[/untyped const SNEAK/, true]],
    ],
    [
      "R5-1b leading backslash var",
      "extends RefCounted\n\\\nvar sneak = 1\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R5-1c leading backslash func",
      "extends RefCounted\n\\\nfunc bad(x):\n\treturn x\n",
      [
        [/untyped parameter x on func bad/, false],
        [/untyped return type on func bad/, true],
      ],
    ],
    [
      "R5-1d leading backslash static var and func",
      "extends RefCounted\n\\\nstatic var sneak = 1\n\\\nstatic func bad(x):\n\treturn x\n",
      [
        [/untyped var sneak/, false],
        [/untyped parameter x on func bad/, false],
        [/untyped return type on func bad/, true],
      ],
    ],
    [
      "R5-1e leading backslash annotation var",
      "extends RefCounted\n\\\n@export var sneak = 1\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R5-1f leading backslash local var",
      "extends RefCounted\nfunc f() -> void:\n\t\\\n\tvar sneak = 1\n\tprint(sneak)\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R5-1g leading backslash lambda var",
      "extends RefCounted\nfunc f() -> void:\n\tvar a: Array = [\n\t\tfunc() -> void:\n\t\t\t\\\n\t\t\tvar sneak = 1\n\t\t\tprint(sneak)\n\t]\n\tprint(a)\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R5-1h leading backslash if inline const",
      "extends RefCounted\nfunc f() -> void:\n\t\\\n\tif true: const SNEAK = 1\n",
      [[/untyped const SNEAK/, true]],
    ],
    [
      "R5-1i leading backslash inner class var",
      "extends RefCounted\n\\\nclass Inner: var sneak = 1\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R5-1k chained leading backslashes with comment and blank line",
      "extends RefCounted\n\\\n# comment\n\n\\\nconst SNEAK = 1\n",
      [[/untyped const SNEAK/, true]],
    ],
    [
      "R5-1l leading backslash before else and inside match arms",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tif false:\n\t\tpass\n\t\\\n\telse:\n\t\tmatch v:\n\t\t\t\\\n\t\t\t1, 2:\n\t\t\t\t\\\n\t\t\t\tvar sneak = 1\n\t\t\t\tprint(sneak)\n\t\t\t\\\n\t\t\tvar bound:\n\t\t\t\tprint(bound)\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R5-2a trailing dot float 1. when multiline lambda",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t1. when (func() -> bool:\n\t\t\tvar sneak = 1\n\t\t\tconst SNEAK = 2\n\t\t\treturn true\n\t\t).call():\n\t\t\tpass\n",
      [
        [/untyped var sneak/, false],
        [/untyped const SNEAK/, true],
      ],
    ],
    [
      "R5-2b trailing dot float -1. multi pattern when lambda",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t0, -1. when (func() -> bool:\n\t\t\tvar sneak = 1\n\t\t\treturn true\n\t\t).call():\n\t\t\tpass\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R5-2c trailing dot float 2. else var in lambda",
      "extends RefCounted\nfunc f(a: bool) -> void:\n\tvar cb: Callable = func() -> void: if a: var x: float = 2. else: var sneak = 1\n\tprint(cb)\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R5-2d trailing dot float ternary 1. if a else 2. else pass",
      "extends RefCounted\nfunc f(a: bool) -> void:\n\tif func() -> void: if true: var x: float = 1. if a else 2. else: pass: var sneak = 1\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R5-2e trailing dot float 2. else pass const",
      "extends RefCounted\nfunc f(a: bool) -> void:\n\tif func() -> void: if a: var x: float = 2. else: pass: const SNEAK = 1\n",
      [[/untyped const SNEAK/, true]],
    ],
    [
      "R5-2f trailing dot float 2. elif pass var",
      "extends RefCounted\nfunc f(a: bool, b: bool) -> void:\n\tif func() -> void: if a: var x: float = 2. elif b: pass: var sneak = 1\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R5-2g trailing dot underscore float 1_0. else var",
      "extends RefCounted\nfunc f(a: bool) -> void:\n\tvar cb: Callable = func() -> void: if a: var x: float = 1_0. else: var sneak = 1\n\tprint(cb)\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R5-2i leading dot float .5 when multiline lambda",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\t.5 when (func() -> bool:\n\t\t\tvar sneak = 1\n\t\t\treturn true\n\t\t).call():\n\t\t\tpass\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R5-2j leading dot float .5 ternary in single-line lambda",
      "extends RefCounted\nfunc f(a: bool) -> void:\n\tif func() -> void: if true: var x: float = .5 if a else .2 else: pass: var sneak = 1\n",
      [[/untyped var sneak/, false]],
    ],
  ];

  const cleanCases = [
    [
      "R5-1j leading backslash before match var bound",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\t\\\n\tmatch v:\n\t\tvar bound:\n\t\t\tprint(bound)\n",
    ],
    [
      "R5-2h trailing dot float 2. else match var bound",
      "extends RefCounted\nfunc f(a: bool, v: Variant) -> void:\n\tvar cb: Callable = func() -> void: if a: var x: float = 2. else: match v:\n\t\tvar bound:\n\t\t\tprint(bound)\n\tprint(cb)\n",
    ],
  ];

  for (const eol of ["\n", "\r\n"]) {
    for (const [label, rawSrc, expected] of faultCases) {
      const src = rawSrc.replace(/\n/g, eol);
      const hits = lintBothModes(OTHER_PATH, OTHER_REL, src);
      assert.equal(
        hits.length,
        expected.length,
        `${label} (${JSON.stringify(eol)}): ${JSON.stringify(hits)}`,
      );
      for (let i = 0; i < expected.length; i += 1) {
        assert.match(hits[i].message, expected[i][0], `${label}[${i}]`);
        assert.equal(Boolean(hits[i].unconditional), expected[i][1], `${label}[${i}]`);
      }

      const strictHits = lintBothModes(
        "sketches/core-loop/src/presentation/synth.gd",
        "src/presentation/synth.gd",
        src,
      );
      assert.equal(strictHits.length, expected.length, `strict ${label}`);
      for (let i = 0; i < expected.length; i += 1) {
        assert.match(strictHits[i].message, expected[i][0], `strict ${label}[${i}]`);
        assert.equal(strictHits[i].unconditional, true, `strict ${label}[${i}]`);
      }
    }
    for (const [label, rawSrc] of cleanCases) {
      const src = rawSrc.replace(/\n/g, eol);
      for (const rel of [OTHER_REL, "src/presentation/synth.gd"]) {
        assert.deepEqual(
          lintBothModes(`sketches/core-loop/${rel}`, rel, src),
          [],
          `${label} (${rel}, ${JSON.stringify(eol)})`,
        );
      }
    }
  }
});

test("L20 F10-R5-3: contextual when constant/enum in single, multi, and expression match patterns inside lambdas preserves unconditional flags with zero FPs", () => {
  const faultCases = [
    [
      "R5-3a leading when comma in array lambda match",
      "extends RefCounted\nconst when: int = 1\nfunc f(v: Variant) -> void:\n\tvar a: Array = [\n\t\tfunc() -> void:\n\t\t\tmatch v:\n\t\t\t\twhen, 2:\n\t\t\t\t\tvar sneak = 1\n\t\t\t\t\tconst SNEAK = 2\n\t\t\t\t\tprint(sneak)\n\t]\n\tprint(a)\n",
      [
        [/untyped var sneak/, false],
        [/untyped const SNEAK/, true],
      ],
    ],
    [
      "R5-3b enum middle when comma in array lambda match",
      "extends RefCounted\nenum { when = 1 }\nfunc f(v: Variant) -> void:\n\tvar a: Array = [\n\t\tfunc() -> void:\n\t\t\tmatch v:\n\t\t\t\t1, when, 2:\n\t\t\t\t\tvar sneak = 1\n\t\t\t\t\tconst SNEAK = 2\n\t\t\t\t\tprint(sneak)\n\t]\n\tprint(a)\n",
      [
        [/untyped var sneak/, false],
        [/untyped const SNEAK/, true],
      ],
    ],
    [
      "R5-3c trailing var after when comma match inside array lambda",
      "extends RefCounted\nconst when: int = 1\nfunc f(v: Variant) -> void:\n\tvar a: Array = [\n\t\tfunc() -> void:\n\t\t\tmatch v:\n\t\t\t\twhen, 2:\n\t\t\t\t\tpass\n\t\t\tvar sneak = 1\n\t\t\tprint(sneak)\n\t]\n\tprint(a)\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R5-3d enum when comma in dict lambda match",
      'extends RefCounted\nenum { when = 1 }\nfunc f(v: Variant) -> void:\n\tvar d: Dictionary = {\n\t\t"k": func() -> void:\n\t\t\tmatch v:\n\t\t\t\twhen, 2:\n\t\t\t\t\tvar sneak = 1\n\t\t\t\t\tprint(sneak)\n\t}\n\tprint(d)\n',
      [[/untyped var sneak/, false]],
    ],
    [
      "R5-3e default-param lambda match when comma preserves unconditional const",
      "extends RefCounted\nconst when: int = 1\nfunc f(\n\tcb: Callable = func(v: Variant) -> void:\n\t\tmatch v:\n\t\t\twhen, 2:\n\t\t\t\tconst SNEAK = 1\n) -> void:\n\tprint(cb)\n",
      [[/untyped const SNEAK/, true]],
    ],
    [
      "R5-3h single when pattern arm",
      "extends RefCounted\nconst when: int = 1\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\twhen:\n\t\t\tvar sneak = 1\n\t\t\tprint(sneak)\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R5-3i when constant with when guard",
      "extends RefCounted\nconst when: int = 1\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\twhen when true:\n\t\t\tvar sneak = 1\n\t\t\tprint(sneak)\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R5-3j unary minus when and binary plus when in lambda match",
      "extends RefCounted\nconst when: int = 1\nfunc f(v: Variant) -> void:\n\tvar a: Array = [\n\t\tfunc() -> void:\n\t\t\tmatch v:\n\t\t\t\t-when, 1 + when, 2 | when:\n\t\t\t\t\tvar sneak = 1\n\t\t\t\t\tprint(sneak)\n\t]\n\tprint(a)\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R5-3k when plus when with multiline guard lambda",
      "extends RefCounted\nconst when: int = 1\nfunc f(v: Variant) -> void:\n\tvar a: Array = [\n\t\tfunc() -> void:\n\t\t\tmatch v:\n\t\t\t\twhen + when when (func() -> bool:\n\t\t\t\t\tvar sneak = 1\n\t\t\t\t\treturn sneak == 1\n\t\t\t\t).call():\n\t\t\t\t\tpass\n\t]\n\tprint(a)\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R5-3l var when binding with multiline guard lambda",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\tvar when when (func() -> bool:\n\t\t\tvar sneak = 1\n\t\t\treturn when != null and sneak == 1\n\t\t).call():\n\t\t\tpass\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R5-3m true and null literal patterns with guard lambdas",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\ttrue when (func() -> bool:\n\t\t\tvar sneak1 = 1\n\t\t\treturn sneak1 == 1\n\t\t).call():\n\t\t\tpass\n\t\tnull when (func() -> bool:\n\t\t\tvar sneak2 = 2\n\t\t\treturn sneak2 == 2\n\t\t).call():\n\t\t\tpass\n",
      [
        [/untyped var sneak1/, false],
        [/untyped var sneak2/, false],
      ],
    ],
  ];

  const cleanCases = [
    [
      "R5-3f default-param lambda match when comma pass zero FP",
      "extends RefCounted\nconst when: int = 1\nfunc f(\n\tcb: Callable = func(v: Variant) -> void:\n\t\tmatch v:\n\t\t\twhen, 2:\n\t\t\t\tpass\n) -> void:\n\tprint(cb)\n",
    ],
    [
      "R5-3g standalone lambda match when comma followed by var bound zero FP",
      "extends RefCounted\nconst when: int = 1\nfunc f(v: Variant) -> void:\n\tvar cb: Callable = func() -> void:\n\t\tmatch v:\n\t\t\twhen, 2:\n\t\t\t\tpass\n\t\t\tvar bound:\n\t\t\t\tprint(bound)\n\tprint(cb)\n",
    ],
  ];

  for (const eol of ["\n", "\r\n"]) {
    for (const [label, rawSrc, expected] of faultCases) {
      const src = rawSrc.replace(/\n/g, eol);
      const hits = lintBothModes(OTHER_PATH, OTHER_REL, src);
      assert.equal(
        hits.length,
        expected.length,
        `${label} (${JSON.stringify(eol)}): ${JSON.stringify(hits)}`,
      );
      for (let i = 0; i < expected.length; i += 1) {
        assert.match(hits[i].message, expected[i][0], `${label}[${i}]`);
        assert.equal(Boolean(hits[i].unconditional), expected[i][1], `${label}[${i}]`);
      }

      const strictHits = lintBothModes(
        "sketches/core-loop/src/presentation/harmony.gd",
        "src/presentation/harmony.gd",
        src,
      );
      assert.equal(strictHits.length, expected.length, `strict ${label}`);
      for (let i = 0; i < expected.length; i += 1) {
        assert.match(strictHits[i].message, expected[i][0], `strict ${label}[${i}]`);
        assert.equal(strictHits[i].unconditional, true, `strict ${label}[${i}]`);
      }
    }
    for (const [label, rawSrc] of cleanCases) {
      const src = rawSrc.replace(/\n/g, eol);
      for (const rel of [OTHER_REL, "src/presentation/harmony.gd"]) {
        assert.deepEqual(
          lintBothModes(`sketches/core-loop/${rel}`, rel, src),
          [],
          `${label} (${rel}, ${JSON.stringify(eol)})`,
        );
      }
    }
  }
});

test("L20 F10-R5-4, F10-R5-5 & Reviewer R5-2 Blockers 1-2: catches $/percent NodePath func/keyword bypasses, rejects reserved lambda names, drains stray DEDENT, preserves modulo/format controls, and bounds non-ASCII SCRATCH search", () => {
  const faultCases = [
    [
      "R5-4a $func and (true): set(v) const",
      "extends Node\nvar a: bool = $func and (true):\n\tget:\n\t\treturn a\n\tset(v): const SNEAK = 1\n",
      [[/untyped const SNEAK/, true]],
    ],
    [
      "R5-4b $func and (true): set(v) var",
      "extends Node\nvar a: bool = $func and (true):\n\tget:\n\t\treturn a\n\tset(v): var sneak = 1\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R5-4c $func and (true): get inline var",
      "extends Node\nvar a: bool = $func and (true):\n\tset(v):\n\t\ta = v\n\tget: var sneak = 1; return sneak == 1\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R5-4d $A/func and (true): set(v) const",
      "extends Node\nvar a: bool = $A/func and (true):\n\tget:\n\t\treturn a\n\tset(v): const SNEAK = 1\n",
      [[/untyped const SNEAK/, true]],
    ],
    [
      "R5-4e $/root/func and (true): set(v) const",
      "extends Node\nvar a: bool = $/root/func and (true):\n\tget:\n\t\treturn a\n\tset(v): const SNEAK = 1\n",
      [[/untyped const SNEAK/, true]],
    ],
    [
      "R5-4f %func and (true): set(v) var",
      "extends Node\nvar a: bool = %func and (true):\n\tget:\n\t\treturn a\n\tset(v): var sneak = 1\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R5-4g %A/func and (true): set(v) const",
      "extends Node\nvar a: bool = %A/func and (true):\n\tget:\n\t\treturn a\n\tset(v): const SNEAK = 1\n",
      [[/untyped const SNEAK/, true]],
    ],
    [
      "R5-4h $func or (false): set(v) const",
      "extends Node\nvar a: bool = $func or (false):\n\tget:\n\t\treturn a\n\tset(v): const SNEAK = 1\n",
      [[/untyped const SNEAK/, true]],
    ],
    [
      "Blocker 1-1 $UI/func and (true) whole-file preservation",
      "extends Node\nvar x: Variant = $UI/func and (true):\n\tget: return null\nvar after_var = 1\nconst AFTER_CONST = 2\nfunc after_fn(bad_param):\n\tvar body_var = 3\n",
      [
        [/untyped var after_var/, false],
        [/untyped const AFTER_CONST/, true],
        [/untyped parameter bad_param on func after_fn/, false],
        [/untyped return type on func after_fn/, true],
        [/untyped var body_var/, false],
      ],
    ],
    [
      "Blocker 1-2 $UI/func or (true)",
      "extends Node\nvar x: Variant = $UI/func or (true):\n\tget: return null\nvar after_var = 1\n",
      [[/untyped var after_var/, false]],
    ],
    [
      "Blocker 1-3 %UI/func and (true)",
      "extends Node\nvar x: Variant = %UI/func and (true):\n\tget: return null\nvar after_var = 1\n",
      [[/untyped var after_var/, false]],
    ],
    [
      "Blocker 1-6 $/root/func and (true)",
      "extends Node\nvar x: Variant = $/root/func and (true):\n\tget: return null\nvar after_var = 1\n",
      [[/untyped var after_var/, false]],
    ],
    [
      "Blocker 1-7 quoted percent UI/func and (true)",
      'extends Node\nvar x: Variant = %"UI"/func and (true):\n\tget: return null\nvar after_var = 1\n',
      [[/untyped var after_var/, false]],
    ],
    [
      "Blocker 1-8 quoted dollar UI/func and (true)",
      'extends Node\nvar x: Variant = $"UI"/func and (true):\n\tget: return null\nvar after_var = 1\n',
      [[/untyped var after_var/, false]],
    ],
    [
      "Blocker 1-9 multiline get block after $UI/func and (true)",
      "extends Node\nvar x: Variant = $UI/func and (true):\n\tget:\n\t\tvar ok: int = 1\n\t\treturn ok\nfunc bad(a):\n\tvar sneak = a\n",
      [
        [/untyped parameter a on func bad/, false],
        [/untyped return type on func bad/, true],
        [/untyped var sneak/, false],
      ],
    ],
    [
      "Blocker 1-10 multiline set(v) after $UI/func and (true)",
      "extends Node\nvar x: Variant = $UI/func and (true):\n\tset(v):\n\t\tprint(v)\nvar after_var = 1\n",
      [[/untyped var after_var/, false]],
    ],
    [
      "Blocker 1-P13 spaced % func and (true)",
      "extends Node\nvar x: Variant = % func and (true):\n\tget: return null\nvar after_var = 1\n",
      [[/untyped var after_var/, false]],
    ],
    [
      "Blocker 1-A38 spaced $ UI/func and (true)",
      "extends Node\nvar x: Variant = $ UI/func and (true):\n\tget: return null\nconst AFTER_FILE_SNEAK = 1\n",
      [[/untyped const AFTER_FILE_SNEAK/, true]],
    ],
    [
      "Blocker 1-11 inner class $UI/func preserves outer declarations",
      "extends Node\nclass Inner extends Node:\n\tvar x: Variant = $UI/func and (true):\n\t\tget: return null\n\tvar inner_after = 1\nvar outer_after = 2\n",
      [
        [/untyped var inner_after/, false],
        [/untyped var outer_after/, false],
      ],
    ],
    [
      "R5-5a $/root/if in single-line lambda",
      "extends Node\nfunc f() -> void:\n\tif func() -> void: if true: var x: Node = $/root/if else: pass: var sneak = 2\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R5-5b $/root/else in single-line lambda",
      "extends Node\nfunc f() -> void:\n\tif func() -> void: if true: var x: Node = $/root/else else: pass: var sneak = 2\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R5-5c $/if const in single-line lambda",
      "extends Node\nfunc f() -> void:\n\tif func() -> void: if true: var x: Node = $/if else: pass: const SNEAK = 2\n",
      [[/untyped const SNEAK/, true]],
    ],
    [
      "R5-5d $ /root/if in single-line lambda",
      "extends Node\nfunc f() -> void:\n\tif func() -> void: if true: var x: Node = $ /root/if else: pass: var sneak = 2\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R5-5e % if in single-line lambda",
      "extends Node\nfunc f() -> void:\n\tif func() -> void: if true: var x: Node = % if else: pass: var sneak = 2\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R5-5f % else in single-line lambda",
      "extends Node\nfunc f() -> void:\n\tif func() -> void: if true: var x: Node = % else else: pass: var sneak = 2\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R5-5g % A/if in single-line lambda",
      "extends Node\nfunc f() -> void:\n\tif func() -> void: if true: var x: Node = % A/if else: pass: var sneak = 2\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R5-5h % A/else in single-line lambda",
      "extends Node\nfunc f() -> void:\n\tif func() -> void: if true: var x: Node = % A/else else: pass: var sneak = 2\n",
      [[/untyped var sneak/, false]],
    ],
    [
      'Blocker 2-1 %"A"/if',
      'extends Node\nfunc f() -> void:\n\tif func() -> void: if true: var x: Node = %"A"/if else: pass: var sneak = 2\n',
      [[/untyped var sneak/, false]],
    ],
    [
      'Blocker 2-2 %"A"/else const',
      'extends Node\nfunc f() -> void:\n\tif func() -> void: if true: var x: Node = %"A"/else else: pass: const SNEAK = 2\n',
      [[/untyped const SNEAK/, true]],
    ],
    [
      "Blocker 2-3 %'A'/if",
      "extends Node\nfunc f() -> void:\n\tif func() -> void: if true: var x: Node = %'A'/if else: pass: var sneak = 2\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "Blocker 2-4 %'A'/else",
      "extends Node\nfunc f() -> void:\n\tif func() -> void: if true: var x: Node = %'A'/else else: pass: var sneak = 2\n",
      [[/untyped var sneak/, false]],
    ],
    [
      'Blocker 2-P10 % "A"/if',
      'extends Node\nfunc f() -> void:\n\tif func() -> void: if true: var x: Node = % "A"/if else: pass: var sneak = 2\n',
      [[/untyped var sneak/, false]],
    ],
    [
      "Blocker 2-P28 $/ root/if",
      "extends Node\nfunc f() -> void:\n\tif func() -> void: if true: var x: Node = $/ root/if else: pass: var sneak = 2\n",
      [[/untyped var sneak/, false]],
    ],
    [
      'Blocker 2-7 $A/%"B"/if',
      'extends Node\nfunc f() -> void:\n\tif func() -> void: if true: var x: Node = $A/%"B"/if else: pass: var sneak = 2\n',
      [[/untyped var sneak/, false]],
    ],
    [
      'Blocker 2-8 $A/%"B"/else and single-quote',
      "extends Node\nfunc f() -> void:\n\tif func() -> void: if true: var x: Node = $A/%'B'/else else: pass: var sneak = 2\n",
      [[/untyped var sneak/, false]],
    ],
    [
      'Blocker 2-9 %A/%"B"/if',
      'extends Node\nfunc f() -> void:\n\tif func() -> void: if true: var x: Node = %A/%"B"/if else: pass: var sneak = 2\n',
      [[/untyped var sneak/, false]],
    ],
    [
      'Blocker 2-10 %A/%"B"/else',
      'extends Node\nfunc f() -> void:\n\tif func() -> void: if true: var x: Node = %A/%"B"/else else: pass: var sneak = 2\n',
      [[/untyped var sneak/, false]],
    ],
    [
      'Blocker 2-P9 $%"A"/if',
      'extends Node\nfunc f() -> void:\n\tif func() -> void: if true: var x: Node = $%"A"/if else: pass: var sneak = 2\n',
      [[/untyped var sneak/, false]],
    ],
    [
      'Blocker 2-P18 $/root/%"A"/else',
      'extends Node\nfunc f() -> void:\n\tif func() -> void: if true: var x: Node = $/root/%"A"/else else: pass: var sneak = 2\n',
      [[/untyped var sneak/, false]],
    ],
    [
      "Blocker 2-P29 $A / if",
      "extends Node\nfunc f() -> void:\n\tif func() -> void: if true: var x: Node = $A / if else: pass: var sneak = 2\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "Blocker 2-P30 %A / if",
      "extends Node\nfunc f() -> void:\n\tif func() -> void: if true: var x: Node = %A / if else: pass: var sneak = 2\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "Blocker 2 extra raw/backslash/multiline/fmt-percent NodePaths",
      'extends Node\nfunc f() -> void:\n\tif func() -> void: if true: var x: Node = %r"A"/if else: pass: var sneak1 = 1\n\tif func() -> void: if true: var y: Node = %A/\\\nif else: pass: var sneak2 = 2\n\tif func() -> void: if true: var z: Node = ($\n\t\tA /\n\t\tif\n\t) else: pass: var sneak3 = 3\n\tif func() -> void: if true: var s: String = "%s" % %if else: pass: var sneak4 = 4\n',
      [
        [/untyped var sneak1/, false],
        [/untyped var sneak2/, false],
        [/untyped var sneak3/, false],
        [/untyped var sneak4/, false],
      ],
    ],
    [
      "Control string format ternary fault",
      'extends RefCounted\nfunc f(c: bool) -> void:\n\tif func() -> void: if true: var s: String = "%s" % "a" if c else "b" else: pass: var sneak = 1\n',
      [[/untyped var sneak/, false]],
    ],
    [
      "Control string format nospace ternary fault",
      'extends RefCounted\nfunc f(c: bool) -> void:\n\tif func() -> void: if true: var s: String = "%s"%"a" if c else "b" else: pass: var sneak = 1\n',
      [[/untyped var sneak/, false]],
    ],
    [
      "Control binary modulo spaced func lambda",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tvar x: Variant = v % func() -> int: const SNEAK = 1; return 1\n\tprint(x)\n",
      [[/untyped const SNEAK/, true]],
    ],
    [
      "Control binary modulo div spaced func lambda",
      "extends RefCounted\nfunc f(v: Variant, y: Variant) -> void:\n\tvar x: Variant = v % y / func() -> int: const SNEAK = 1; return 1\n\tprint(x)\n",
      [[/untyped const SNEAK/, true]],
    ],
    [
      "Control binary modulo func lambda inside stopElse single-line lambda",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tif func() -> void: if true: var x: Variant = v % func() -> int: const SNEAK = 1; return 1 else: pass: pass\n",
      [[/untyped const SNEAK/, true]],
    ],
  ];

  const cleanCases = [
    [
      "Control string format ternary clean",
      'extends RefCounted\nfunc f(c: bool) -> void:\n\tif func() -> void: if true: var s: String = "%s" % "a" if c else "b" else: pass: pass\n',
    ],
    [
      "Control $A/B.func() inline match clean",
      "extends Node\nfunc f(x: int) -> void:\n\tif $A/B.func(): match x:\n\t\tvar bound:\n\t\t\tprint(bound)\n",
    ],
  ];

  for (const eol of ["\n", "\r\n"]) {
    for (const [label, rawSrc, expected] of faultCases) {
      const src = rawSrc.replace(/\n/g, eol);
      const hits = lintBothModes(OTHER_PATH, OTHER_REL, src);
      assert.equal(
        hits.length,
        expected.length,
        `${label} (${JSON.stringify(eol)}): ${JSON.stringify(hits)}`,
      );
      for (let i = 0; i < expected.length; i += 1) {
        assert.match(hits[i].message, expected[i][0], `${label}[${i}]`);
        assert.equal(Boolean(hits[i].unconditional), expected[i][1], `${label}[${i}]`);
      }

      const strictHits = lintBothModes(
        "sketches/core-loop/src/presentation/music_engine.gd",
        "src/presentation/music_engine.gd",
        src,
      );
      assert.equal(strictHits.length, expected.length, `strict ${label}`);
      for (let i = 0; i < expected.length; i += 1) {
        assert.match(strictHits[i].message, expected[i][0], `strict ${label}[${i}]`);
        assert.equal(strictHits[i].unconditional, true, `strict ${label}[${i}]`);
      }
    }
    for (const [label, rawSrc] of cleanCases) {
      const src = rawSrc.replace(/\n/g, eol);
      for (const rel of [OTHER_REL, "src/presentation/music_engine.gd"]) {
        assert.deepEqual(
          lintBothModes(`sketches/core-loop/${rel}`, rel, src),
          [],
          `${label} (${rel}, ${JSON.stringify(eol)})`,
        );
      }
    }
  }

  const bigNoFunc = `extends RefCounted\n${"# aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\n".repeat(12_000)}`;
  lintBothModes(OTHER_PATH, OTHER_REL, bigNoFunc);
  const tinyNonAscii = "extends RefCounted\nvar café: int = 1\n";
  const cpu0 = process.cpuUsage();
  for (let i = 0; i < 2_000; i += 1) {
    assert.deepEqual(lintL20(OTHER_PATH, OTHER_REL, tinyNonAscii), []);
  }
  const elapsed = process.cpuUsage(cpu0).user / 1000;
  assert.ok(
    elapsed < 80,
    `2000 tiny non-ASCII files after large SCRATCH took ${elapsed.toFixed(2)} ms user CPU`,
  );
});

test("L20 F10-R6-1: handles property getter get(): with empty parentheses, backslash continuations, and block comma accessors without bypasses or match FPs", () => {
  const faultCases = [
    [
      "R6-1a inline get(): var bypass",
      "extends RefCounted\nvar a: int = 1:\n\tget(): var sneak = 1; return sneak\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R6-1b inline get(): const bypass",
      "extends RefCounted\nvar a: int = 1:\n\tget(): const SNEAK = 1; return SNEAK\n",
      [[/untyped const SNEAK/, true]],
    ],
    [
      "R6-1c spaced get (): var bypass",
      "extends RefCounted\nvar a: int = 1:\n\tget (): var sneak = 1; return sneak\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R6-1d multiline get(): followed by inline set(v): var bypass",
      "extends RefCounted\nvar a: int = 1:\n\tget():\n\t\treturn a\n\tset(v): var sneak = v\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R6-1e multiline get(): followed by inline set(v): const bypass",
      "extends RefCounted\nvar a: int = 1:\n\tget():\n\t\treturn a\n\tset(v): const SNEAK = 1\n",
      [[/untyped const SNEAK/, true]],
    ],
    [
      "R6-1f multiline get(): # comment followed by inline set(v): var bypass",
      "extends RefCounted\nvar a: int = 1:\n\tget(): # getter\n\t\treturn a\n\tset(v): var sneak = v\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R6-1g multiline set(v): followed by inline get(): var bypass",
      "extends RefCounted\nvar a: int = 1:\n\tset(v):\n\t\ta = v\n\tget(): var sneak = 1; return sneak\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R6-1h static var with inline get(): var bypass",
      "extends RefCounted\nstatic var a: int = 1:\n\tget(): var sneak = 1; return sneak\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R6-1i @export var with multiline get(): and inline set(v): var bypass",
      "extends Node\n@export var a: int = 1:\n\tget():\n\t\treturn a\n\tset(v): var sneak = v\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R6-1j inner class var with multiline get(): and inline set(v): const bypass",
      "extends RefCounted\nclass Inner:\n\tvar a: int = 1:\n\t\tget():\n\t\t\treturn a\n\t\tset(v): const SNEAK = 1\n",
      [[/untyped const SNEAK/, true]],
    ],
    [
      "R6-1 sibling get(): backslash before colon",
      "extends RefCounted\nvar a: int = 1:\n\tget() \\\n\t: var sneak = 1; return sneak\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R6-1 sibling get backslash before ()",
      "extends RefCounted\nvar a: int = 1:\n\tget \\\n\t(): var sneak = 1; return sneak\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R6-1 sibling get (): multiline followed by spaced set (v):",
      "extends RefCounted\nvar a: int = 1:\n\tget ():\n\t\treturn a\n\tset (v): var sneak = v\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R6-1 sibling inline get(): then inline set(v): both fault",
      "extends RefCounted\nvar a: int = 1:\n\tget(): var s1 = 1; return s1\n\tset(v): const S2 = 2; a = v + S2\n",
      [
        [/untyped var s1/, false],
        [/untyped const S2/, true],
      ],
    ],
    [
      "R6-1 sibling untyped var with get(): flags both var and getter local",
      "extends RefCounted\nvar a:\n\tget(): var sneak = 1; return sneak\n",
      [
        [/untyped var a/, false],
        [/untyped var sneak/, false],
      ],
    ],
    [
      "R6-1 sibling untyped var = 1 with get(): flags both var and getter local",
      "extends RefCounted\nvar a = 1:\n\tget(): var sneak = 1; return sneak\n",
      [
        [/untyped var a/, false],
        [/untyped var sneak/, false],
      ],
    ],
    [
      "R6-1 sibling typed no-init var with get():",
      "extends RefCounted\nvar a: int:\n\tget(): var sneak = 1; return sneak\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R6-1 sibling block set = _s, get = _g preserves subsequent top-level var",
      "extends RefCounted\nfunc _s(v: int) -> void:\n\tpass\nfunc _g() -> int:\n\treturn 1\nvar a: int = 1:\n\tset = _s, get = _g\nvar sneak = 1\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R6-1 sibling block set = _s, newline get = _g preserves subsequent top-level var",
      "extends RefCounted\nfunc _s(v: int) -> void:\n\tpass\nfunc _g() -> int:\n\treturn 1\nvar a: int = 1:\n\tset = _s,\n\tget = _g\nvar sneak = 1\n",
      [[/untyped var sneak/, false]],
    ],
  ];

  const cleanCases = [
    [
      "R6-1k inline get(): match a: var bound zero FP",
      "extends RefCounted\nvar a: int = 1:\n\tget(): match a:\n\t\tvar bound:\n\t\t\treturn bound\n",
    ],
    [
      "R6-1l multiline get(): then inline set(v): match v: var bound zero FP",
      "extends RefCounted\nvar a: int = 1:\n\tget():\n\t\treturn a\n\tset(v): match v:\n\t\tvar bound:\n\t\t\tprint(bound)\n",
    ],
    [
      "R6-1 clean inline set = _s, get = _g",
      "extends RefCounted\nfunc _s(v: int) -> void:\n\tpass\nfunc _g() -> int:\n\treturn 1\nvar a: int = 1: set = _s, get = _g\n",
    ],
    [
      "R6-1 clean block set = _s, get = _g",
      "extends RefCounted\nfunc _s(v: int) -> void:\n\tpass\nfunc _g() -> int:\n\treturn 1\nvar a: int = 1:\n\tset = _s, get = _g\n",
    ],
  ];

  for (const eol of ["\n", "\r\n"]) {
    for (const [label, rawSrc, expected] of faultCases) {
      const src = rawSrc.replace(/\n/g, eol);
      const hits = lintBothModes(OTHER_PATH, OTHER_REL, src);
      assert.equal(
        hits.length,
        expected.length,
        `${label} (${JSON.stringify(eol)}): ${JSON.stringify(hits)}`,
      );
      for (let i = 0; i < expected.length; i += 1) {
        assert.match(hits[i].message, expected[i][0], `${label}[${i}]`);
        assert.equal(Boolean(hits[i].unconditional), expected[i][1], `${label}[${i}]`);
      }

      const strictHits = lintBothModes(
        "sketches/core-loop/src/presentation/synth.gd",
        "src/presentation/synth.gd",
        src,
      );
      assert.equal(strictHits.length, expected.length, `strict ${label}`);
      for (let i = 0; i < expected.length; i += 1) {
        assert.match(strictHits[i].message, expected[i][0], `strict ${label}[${i}]`);
        assert.equal(strictHits[i].unconditional, true, `strict ${label}[${i}]`);
      }
    }
    for (const [label, rawSrc] of cleanCases) {
      const src = rawSrc.replace(/\n/g, eol);
      for (const rel of [OTHER_REL, "src/presentation/synth.gd"]) {
        assert.deepEqual(
          lintBothModes(`sketches/core-loop/${rel}`, rel, src),
          [],
          `${label} (${rel}, ${JSON.stringify(eol)})`,
        );
      }
    }
  }
});

test("L20 F10-R6-2 & Reviewer R6-2 Blocker 1: member keywords after dot always emit TK_IDENT so binary modulo never swallows lambdas or emits FPs", () => {
  const faultCases = [
    [
      "R6-2a / K3 single-line if d.and % func() var",
      "extends RefCounted\nfunc f(d: Variant) -> void:\n\tif true: var x: Variant = d.and % func() -> int: var sneak = 1; return sneak\n\tprint(d)\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R6-2b single-line if d.and % func() const",
      "extends RefCounted\nfunc f(d: Variant) -> void:\n\tif true: var x: Variant = d.and % func() -> int: const SNEAK = 1; return SNEAK\n\tprint(d)\n",
      [[/untyped const SNEAK/, true]],
    ],
    [
      "R6-2c / K1 single-line if d.if % func() var",
      "extends RefCounted\nfunc f(d: Variant) -> void:\n\tif true: var x: Variant = d.if % func() -> int: var sneak = 1; return sneak\n\tprint(d)\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "K2 single-line if d.if % func() const",
      "extends RefCounted\nfunc f(d: Variant) -> void:\n\tif true: var x: Variant = d.if % func() -> int: const SNEAK = 1; return SNEAK\n\tprint(d)\n",
      [[/untyped const SNEAK/, true]],
    ],
    [
      "R6-2d / K5 single-line if d.func % func() var",
      "extends RefCounted\nfunc f(d: Variant) -> void:\n\tif true: var x: Variant = d.func % func() -> int: var sneak = 1; return sneak\n\tprint(d)\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R6-2e / K4 single-line if d.return % func() var",
      "extends RefCounted\nfunc f(d: Variant) -> void:\n\tif true: var x: Variant = d.return % func() -> int: var sneak = 1; return sneak\n\tprint(d)\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R6-2f / K8 single-line if d.in % func() var",
      "extends RefCounted\nfunc f(d: Variant) -> void:\n\tif true: var x: Variant = d.in % func() -> int: var sneak = 1; return sneak\n\tprint(d)\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "K6 single-line if d.else % func() var",
      "extends RefCounted\nfunc f(d: Variant) -> void:\n\tif true: var x: Variant = d.else % func() -> int: var sneak = 1; return sneak\n\tprint(d)\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "K7 single-line if d.var % func() var",
      "extends RefCounted\nfunc f(d: Variant) -> void:\n\tif true: var x: Variant = d.var % func() -> int: var sneak = 1; return sneak\n\tprint(d)\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R6-2g single-line if d.and % y / func() var",
      "extends RefCounted\nfunc f(d: Variant, y: Variant) -> void:\n\tif true: var x: Variant = d.and % y / func() -> int: var sneak = 1; return sneak\n\tprint(d, y)\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "K10 single-line if d.if % string / func() var",
      'extends RefCounted\nfunc f(d: Dictionary) -> void:\n\tif true: var x: Variant = d.if % "x" / func() -> int: var sneak = 1; return sneak\n\tprint(d)\n',
      [[/untyped var sneak/, false]],
    ],
    [
      "K11 single-line if d.if % a / func() var",
      "extends RefCounted\nfunc f(d: Dictionary, a: Variant) -> void:\n\tif true: var x: Variant = d.if % a / func() -> int: var sneak = 1; return sneak\n\tprint(d, a)\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R6-2h single-line if d.and%func() const",
      "extends RefCounted\nfunc f(d: Variant) -> void:\n\tif true: var x: Variant = d.and%func() -> int: const SNEAK = 1; return SNEAK\n\tprint(d)\n",
      [[/untyped const SNEAK/, true]],
    ],
    [
      "K9 single-line if d.if%func() const",
      "extends RefCounted\nfunc f(d: Dictionary) -> void:\n\tif true: var x: Variant = d.if%func() -> int: const SNEAK = 1; return SNEAK\n\tprint(d)\n",
      [[/untyped const SNEAK/, true]],
    ],
    [
      "R6-2i multiline array lambda inside single-line if d.and % func()",
      "extends RefCounted\nfunc f(d: Variant) -> void:\n\tif true: var x: Array = [\n\t\td.and % func() -> int:\n\t\t\tvar sneak = 1\n\t\t\tconst SNEAK = 2\n\t\t\treturn sneak\n\t]\n\tprint(d)\n",
      [
        [/untyped var sneak/, false],
        [/untyped const SNEAK/, true],
      ],
    ],
    [
      "R6-2j / K15 normal body array (func).call().and % multiline func()",
      "extends RefCounted\nfunc f() -> void:\n\tvar a: Array = [\n\t\t(func() -> Variant: return 1).call().and % func() -> int:\n\t\t\tvar sneak = 1\n\t\t\tconst SNEAK = 2\n\t\t\treturn sneak\n\t]\n\tprint(a)\n",
      [
        [/untyped var sneak/, false],
        [/untyped const SNEAK/, true],
      ],
    ],
    [
      "K14 normal body array (func).call().if % multiline func()",
      "extends RefCounted\nfunc f(d: Dictionary) -> void:\n\tvar a: Array = [\n\t\t(func() -> Dictionary: return d).call().if % func() -> int:\n\t\t\tvar sneak = 1\n\t\t\tconst SNEAK = 2\n\t\t\treturn sneak\n\t]\n\tprint(a)\n",
      [
        [/untyped var sneak/, false],
        [/untyped const SNEAK/, true],
      ],
    ],
    [
      "R6-2k / K12 normal body (func).call().if % inline func() const",
      "extends RefCounted\nfunc f() -> void:\n\tvar a: Variant = (func() -> Variant: return 1).call().if % func() -> int: const SNEAK = 1; return SNEAK\n\tprint(a)\n",
      [[/untyped const SNEAK/, true]],
    ],
    [
      "R6-2l match when guard (func).call().is % multiline func()",
      "extends RefCounted\nfunc f(v: Variant, d: Variant) -> void:\n\tmatch v:\n\t\t1 when ((func() -> Variant: return d).call().is % func() -> int:\n\t\t\tvar sneak = 1\n\t\t\tconst SNEAK = 2\n\t\t\treturn sneak\n\t\t):\n\t\t\tpass\n",
      [
        [/untyped var sneak/, false],
        [/untyped const SNEAK/, true],
      ],
    ],
    [
      "K27 match when guard (func).call().if % multiline func() != null",
      "extends RefCounted\nfunc f(v: Variant, d: Dictionary) -> void:\n\tmatch v:\n\t\t1 when ((func() -> Dictionary: return d).call().if % func() -> int:\n\t\t\tvar sneak = 1\n\t\t\tconst SNEAK = 2\n\t\t\treturn sneak\n\t\t) != null:\n\t\t\tpass\n",
      [
        [/untyped var sneak/, false],
        [/untyped const SNEAK/, true],
      ],
    ],
    [
      "R6-2m default-param (func).call().and % multiline func() preserves unconditional const",
      "extends RefCounted\nfunc f(\n\tx: Variant = (func() -> Variant: return 1).call().and % func() -> int:\n\t\tconst SNEAK = 1\n\t\treturn SNEAK\n) -> void:\n\tprint(x)\n",
      [[/untyped const SNEAK/, true]],
    ],
    [
      "K28 default-param (func).call().if % multiline func() catches var and unconditional const",
      "extends RefCounted\nfunc f(\n\td: Dictionary = {},\n\tx: Variant = (func() -> Dictionary: return d).call().if % func() -> int:\n\t\tvar sneak = 1\n\t\tconst SNEAK = 2\n\t\treturn sneak\n) -> void:\n\tprint(x)\n",
      [
        [/untyped var sneak/, false],
        [/untyped const SNEAK/, true],
      ],
    ],
    [
      "K32 class var paren (func).call().if % multiline func()",
      "extends RefCounted\nvar d: Dictionary = {}\nvar x: Variant = (\n\t(func() -> Dictionary: return d).call().if % func() -> int:\n\t\tvar sneak = 1\n\t\tconst SNEAK = 2\n\t\treturn sneak\n)\n",
      [
        [/untyped var sneak/, false],
        [/untyped const SNEAK/, true],
      ],
    ],
    [
      "K17 nested unparenthesized if lambda d.if % func() else: pass: const SNEAK2",
      "extends RefCounted\nfunc f(d: Dictionary) -> void:\n\tif func() -> void: if true: var s: Variant = d.if % func() -> void: var sneak = 1 else: pass: const SNEAK2 = 2\n",
      [
        [/untyped var sneak/, false],
        [/untyped const SNEAK2/, true],
      ],
    ],
    [
      "K18 property get: d.if % func() const",
      "extends RefCounted\nvar d: Dictionary = {}\nvar a: Variant:\n\tget: return d.if % func() -> int: const SNEAK = 1; return SNEAK\n",
      [[/untyped const SNEAK/, true]],
    ],
    [
      "K19 property set(v): d.if % func() var",
      "extends RefCounted\nvar d: Dictionary = {}\nvar a: Variant:\n\tset(v): var s: Variant = d.if % func() -> int: var sneak = 1; return sneak\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "K26 single-line for d.if % func() const",
      "extends RefCounted\nfunc f(d: Dictionary) -> void:\n\tfor i: int in [1]: var s: Variant = d.if % func() -> int: const SNEAK = 1; return SNEAK\n",
      [[/untyped const SNEAK/, true]],
    ],
    [
      "K29 single-line elif d.if % func() const",
      "extends RefCounted\nfunc f(d: Dictionary) -> void:\n\tif false:\n\t\tpass\n\telif true: var s: Variant = d.if % func() -> int: const SNEAK = 1; return SNEAK\n",
      [[/untyped const SNEAK/, true]],
    ],
    [
      "K30 single-line else d.if % func() const",
      "extends RefCounted\nfunc f(d: Dictionary) -> void:\n\tif false:\n\t\tpass\n\telse: var s: Variant = d.if % func() -> int: const SNEAK = 1; return SNEAK\n",
      [[/untyped const SNEAK/, true]],
    ],
    [
      "K31 single-line while d.if % func() const",
      "extends RefCounted\nfunc f(d: Dictionary) -> void:\n\twhile false: var s: Variant = d.if % func() -> int: const SNEAK = 1; return SNEAK\n",
      [[/untyped const SNEAK/, true]],
    ],
    [
      "R6-2 sibling dot newline comment keyword % multiline func()",
      "extends RefCounted\nfunc f(d: Dictionary) -> void:\n\tvar a: Array = [\n\t\t(func() -> Dictionary: return d).call().\n\t\t# comment\n\t\tif % func() -> int:\n\t\t\tvar sneak = 1\n\t\t\treturn sneak\n\t]\n\tprint(a)\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R6-2 sibling dot backslash newline keyword % func()",
      "extends RefCounted\nfunc f(d: Dictionary) -> void:\n\tif true: var x: Variant = d.\\\n\tif % func() -> int: const SNEAK = 1; return SNEAK\n\tprint(d)\n",
      [[/untyped const SNEAK/, true]],
    ],
    [
      "R6-2 sibling chained d.if.and % func()",
      "extends RefCounted\nfunc f(d: Dictionary) -> void:\n\tif true: var x: Variant = d.if.and % func() -> int: var sneak = 1; return sneak\n\tprint(d)\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R6-2 sibling contextual member d.match / d.when / d.set / d.get / d.true % func()",
      "extends RefCounted\nfunc f(d: Dictionary) -> void:\n\tif true: var a: Variant = d.match % func() -> int: var s1 = 1; return s1\n\tif true: var b: Variant = d.when % func() -> int: var s2 = 1; return s2\n\tif true: var c: Variant = d.set % func() -> int: var s3 = 1; return s3\n\tif true: var e: Variant = d.get % func() -> int: var s4 = 1; return s4\n\tif true: var g: Variant = d.true % func() -> int: var s5 = 1; return s5\n",
      [
        [/untyped var s1/, false],
        [/untyped var s2/, false],
        [/untyped var s3/, false],
        [/untyped var s4/, false],
        [/untyped var s5/, false],
      ],
    ],
    [
      "R6-2 sibling E.when match pattern with multiline guard lambda",
      "extends RefCounted\nenum E { when = 1 }\nfunc f(v: Variant) -> void:\n\tmatch v:\n\t\tE.when when (func() -> bool:\n\t\t\tvar sneak = 1\n\t\t\treturn sneak == 1\n\t\t).call():\n\t\t\tpass\n",
      [[/untyped var sneak/, false]],
    ],
    [
      "R6-2 sibling same-line annotation before %elif and %else single-line statements",
      'extends Node\nfunc f() -> void:\n\tif true: @warning_ignore("unused_variable") %elif.set_meta("k", func() -> void: var s1 = 1; const S2 = 2)\n\tif true: @warning_ignore("unused_variable") %else.set_meta("k", func() -> void: const S3 = 3)\n',
      [
        [/untyped var s1/, false],
        [/untyped const S2/, true],
        [/untyped const S3/, true],
      ],
    ],
  ];

  const cleanCases = [
    [
      "K28_clean strict-clean default-param (func).call().if % func() zero FP",
      "extends RefCounted\nfunc f(\n\td: Dictionary = {},\n\tx: Variant = (func() -> Dictionary: return d).call().if % func() -> int:\n\t\tprint(1)\n\t\treturn 1\n) -> void:\n\tprint(x)\n",
    ],
    [
      "R6-2n strict-clean default-param (func).call().and % func() zero FP",
      "extends RefCounted\nfunc f(\n\tx: Variant = (func() -> Variant: return 1).call().and % func() -> void:\n\t\tprint(1)\n) -> void:\n\tprint(x)\n",
    ],
    [
      "K21 strict-clean single-line lambda if d.if % func() else: match v: var bound zero FP",
      "extends RefCounted\nfunc f(d: Dictionary, v: Variant) -> void:\n\tvar cb: Callable = func() -> void: if true: var s: Variant = d.if % func() -> int: return 1 else: match v:\n\t\tvar bound:\n\t\t\tprint(bound)\n\tprint(cb)\n",
    ],
    [
      "R6-2o strict-clean (func).call().and % func() -> void: match v: var bound zero FP",
      "extends RefCounted\nfunc f(v: Variant) -> void:\n\tvar a: Variant = (func() -> Variant: return 1).call().and % func() -> void: match v:\n\t\tvar bound:\n\t\t\tprint(bound)\n\tprint(a)\n",
    ],
    [
      "R6-2p strict-clean single-line if d.and % func() -> void: match v: var bound zero FP",
      "extends RefCounted\nfunc f(d: Variant, v: Variant) -> void:\n\tif true: var x: Variant = d.and % func() -> void: match v:\n\t\tvar bound:\n\t\t\tprint(bound)\n\tprint(d)\n",
    ],
    [
      "R6-2 sibling clean same-line annotation before %elif and %else match",
      'extends Node\nfunc f(v: Variant) -> void:\n\tif true: @warning_ignore("unused_variable") %elif.set_meta("k", func() -> void: match v:\n\t\tvar bound:\n\t\t\tprint(bound)\n\t)\n\tif true: @warning_ignore("unused_variable") %else.set_meta("k", func() -> void: match v:\n\t\tvar bound:\n\t\t\tprint(bound)\n\t)\n',
    ],
  ];

  for (const eol of ["\n", "\r\n"]) {
    for (const [label, rawSrc, expected] of faultCases) {
      const src = rawSrc.replace(/\n/g, eol);
      const hits = lintBothModes(OTHER_PATH, OTHER_REL, src);
      assert.equal(
        hits.length,
        expected.length,
        `${label} (${JSON.stringify(eol)}): ${JSON.stringify(hits)}`,
      );
      for (let i = 0; i < expected.length; i += 1) {
        assert.match(hits[i].message, expected[i][0], `${label}[${i}]`);
        assert.equal(Boolean(hits[i].unconditional), expected[i][1], `${label}[${i}]`);
      }

      const strictHits = lintBothModes(
        "sketches/core-loop/src/presentation/sfx_bank.gd",
        "src/presentation/sfx_bank.gd",
        src,
      );
      assert.equal(strictHits.length, expected.length, `strict ${label}`);
      for (let i = 0; i < expected.length; i += 1) {
        assert.match(strictHits[i].message, expected[i][0], `strict ${label}[${i}]`);
        assert.equal(strictHits[i].unconditional, true, `strict ${label}[${i}]`);
      }
    }
    for (const [label, rawSrc] of cleanCases) {
      const src = rawSrc.replace(/\n/g, eol);
      for (const rel of [OTHER_REL, "src/presentation/sfx_bank.gd"]) {
        assert.deepEqual(
          lintBothModes(`sketches/core-loop/${rel}`, rel, src),
          [],
          `${label} (${rel}, ${JSON.stringify(eol)})`,
        );
      }
    }
  }
});
