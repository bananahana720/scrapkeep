import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import {
  chmodSync,
  closeSync,
  mkdirSync,
  mkdtempSync,
  openSync,
  readFileSync,
  rmSync,
  symlinkSync,
  utimesSync,
  writeFileSync,
  writeSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { answer, callLines, decide, writtenRoots } from "../.agents/hooks/ready-stop.mjs";
import { checkReady } from "./hooks/pre-push.mjs";
import { closedBadlyAfterImport, isCleanImportPass } from "./import-stamp.mjs";
import {
  FILES_READ,
  BROKEN,
  WARNING_DEFAULTS,
  addedRows,
  allocator,
  allowedWarnings,
  binaryProjectFault,
  brokenReferences,
  changedSettings,
  compareWarnings,
  importDigest,
  inflatedSeeds,
  judge,
  lostListeners,
  main as runReady,
  movedRows,
  newlyEnabledWarnings,
  overrideSettings,
  parseWarningSettings,
  planParts,
  record,
  shrunk,
  verdictOf,
  warningCodeOf,
  widthFor,
  workSince,
} from "./ready.mjs";
import {
  changedSince,
  isGameFile,
  keyAt,
  keyNow,
  keyOf,
  readReceipt,
  rowsNow,
  writeReceipt,
} from "./lib/ready-state.mjs";

const SKETCH = "sketches/core-loop";
const PLAYED = "READY begins\nREADY done: scripts\nREADY end, 0 failed\n";
const game = { name: "game", reads: false };
const say = (log, more = {}) => judge({ part: game, log, code: 0, signal: null, ...more });

const testIn = (name, body) =>
  test(name, () => {
    const dir = mkdtempSync(path.join(os.tmpdir(), "ready-test-"));
    try {
      body(dir);
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  });

function put(root, rel, text) {
  mkdirSync(path.dirname(path.join(root, rel)), { recursive: true });
  writeFileSync(path.join(root, rel), text);
}

function repository(root) {
  const git = (...args) =>
    execFileSync("git", ["-c", "user.name=t", "-c", "user.email=t@example.com", ...args], {
      cwd: root,
      encoding: "utf8",
    }).trim();
  git("init", "-q");
  put(root, `${SKETCH}/src/ball.gd`, "extends Node\nsignal hit\nfunc roll():\n\tpass\n");
  put(root, `${SKETCH}/src/park.gd`, "extends Node\nfunc f(b):\n\tb.hit.connect(f)\n");
  put(
    root,
    `${SKETCH}/tests/ball_test.gd`,
    'const B = preload("res://src/ball.gd")\nfunc t(b):\n\tb.roll()\n',
  );
  put(root, "README.md", "x\n");
  git("add", "-A");
  git("commit", "-qm", "trunk");
  git("update-ref", "refs/remotes/origin/t3/trunk", "HEAD");
  return git;
}

test("a clean end is a pass, and an error line is red whatever the exit code says", () => {
  assert.deepEqual(say(PLAYED), {
    name: "game",
    faults: [],
    warnings: [],
    broken: null,
    without: [],
  });
  const log = `${PLAYED}SCRIPT ERROR: Invalid call. Nonexistent function 'jump' in base 'Nil'.\n          at: go (res://src/a.gd:8)\n`;
  assert.deepEqual(say(log).faults, [
    `SCRIPT ERROR: ${SKETCH}/src/a.gd:8  Invalid call. Nonexistent function 'jump' in base 'Nil'.`,
  ]);
});

test("a game that began and did not come to its end is red, an engine that never began is a broken check", () => {
  assert.match(say("READY begins\n").faults[0], /ended early \(exit 0\)/);
  assert.match(say("READY begins\n", { code: null, signal: "SIGSEGV" }).faults[0], /SIGSEGV/);
  const never = say("", { code: 1 });
  assert.deepEqual(never.faults, []);
  assert.match(never.broken, /did not start/);
  assert.match(say("READY begins\n", { timedOut: 120 }).broken, /120 s/);
  const hung = say("READY begins\nREADY done: scripts\n", { timedOut: 120 });
  assert.match(hung.faults[0], /the game hung/);
});

test("what the game itself found wanting, and what it leaves behind, is red", () => {
  assert.equal(say(`READY FAIL machines break (0 of 38)\n${PLAYED}`).faults.length, 1);
  const left = `${PLAYED}WARNING: 62 ObjectDB instances were leaked at exit (run with \`--verbose\` for details).\n`;
  assert.equal(say(left).faults.length, 1);
  assert.equal(
    judge({ part: { name: "tests-1", reads: true }, log: left, code: 0 }).faults.length,
    0,
  );
});

test("what the engine itself leaves behind on every Mac is no fault there, and everything else is", () => {
  const dummy = `${PLAYED}ERROR: 2 RID allocations of type 'N13RendererDummy15MaterialStorage11DummyShaderE' were leaked at exit.\n   at: ~RID_Alloc (./core/templates/rid_owner.h:521)\n`;
  assert.equal(say(dummy, { platform: "darwin" }).faults.length, 0);
  assert.equal(say(dummy, { platform: "linux" }).faults.length, 1);
  const broken = `${dummy}SCRIPT ERROR: Invalid call\n`;
  assert.equal(say(broken, { platform: "darwin" }).faults.length, 1);
});

const OLD = `ERROR: Can't open dynamic library: /x/native/horde/bin/libhorde.linux.x86_64.so. Error: /lib/libm.so.6: version \`GLIBC_2.43' not found (required by /x/native/horde/bin/libhorde.linux.x86_64.so).
ERROR: Can't open GDExtension dynamic library: 'res://native/horde/horde.gdextension'.
ERROR: Error loading extension: 'res://native/horde/horde.gdextension'.
`;

test("only a native helper that this computer's C library is too old for may be missing, and it is named", () => {
  assert.deepEqual(say(OLD + PLAYED).faults, []);
  assert.deepEqual(say(OLD + PLAYED).without, ["horde"]);
  const gone = OLD.replace("version `GLIBC_2.43' not found", "cannot open shared object file");
  assert.equal(say(gone + PLAYED).faults.length, 3);
  const other = `${OLD}ERROR: Error loading extension: 'res://addons/other/other.gdextension'.\n`;
  assert.equal(say(other + PLAYED).faults.length, 1);
});

test("an import counts when the editor crashed only while it closed, for that one reason", () => {
  const whole = `${OLD}[ DONE ] loading_editor_layout\n`;
  const pass = { status: null, signal: "SIGABRT", uidCacheValid: true };
  assert.equal(closedBadlyAfterImport(whole), true);
  assert.equal(isCleanImportPass({ ...pass, output: whole }), true);
  assert.equal(isCleanImportPass({ ...pass, output: OLD }), false);
  assert.equal(isCleanImportPass({ ...pass, output: "[ DONE ] loading_editor_layout\n" }), false);
});

test("a warning is red unless it is listed, one more of a listed kind too, and the list only shrinks", () => {
  const log = (line) =>
    `WARNING: Integer division.\n     at: GDScript::reload (res://src/a.gd:${line})\n`;
  const { warnings } = say(log(3) + log(3) + log(9) + PLAYED);
  const key = "src/a.gd: Integer division.";
  assert.deepEqual(compareWarnings(warnings, { [key]: 2 }).fresh, []);
  assert.match(compareWarnings(warnings, { [key]: 1 }).fresh[0], /src\/a\.gd:9 .*2 here, 1 listed/);
  const { counts, gone } = compareWarnings(warnings, { [key]: 3, "src/b.gd: x": 1 });
  assert.equal(gone, 2);
  assert.deepEqual(shrunk({ [key]: 1, "src/b.gd: x": 1 }, counts), { [key]: 1 });
});

test("no work adds to the list or turns warnings off by itself", () => {
  assert.deepEqual(allowedWarnings({ a: 3, b: 1 }, { a: 2 }), { a: 2, b: 0 });
  assert.deepEqual(allowedWarnings({ a: 3 }, null), { a: 3 }, "before the trunk has a list");
  assert.equal(addedRows({ a: 3, b: 1 }, { a: 2, b: 1 }).length, 1);
  assert.equal(addedRows({ a: 3 }, null).length, 0);
  const moves = new Map([["src/a.gd", "src/b.gd"]]);
  assert.deepEqual(movedRows({ "src/a.gd: x: y": 2, "src/c.gd: x": 1 }, moves), {
    "src/b.gd: x: y": 2,
    "src/c.gd: x": 1,
  });
  const off = 'config/name="x"\n[debug]\ngdscript/warnings/enable=false\n';
  assert.equal(changedSettings(off, 'config/name="y"\n').length, 1);
  assert.equal(changedSettings('config/name="y"\n', off).length, 0);
  assert.equal(changedSettings(off, off).length, 0);
});

test("WARNING_DEFAULTS encodes all 49 Godot 4.7.2 enum warning defaults accurately", () => {
  const entries = Object.entries(WARNING_DEFAULTS);
  assert.equal(entries.length, 49);
  assert.equal(entries.filter(([, level]) => level === 0).length, 8);
  assert.equal(entries.filter(([, level]) => level === 1).length, 37);
  assert.equal(entries.filter(([, level]) => level === 2).length, 4);
  assert.equal(WARNING_DEFAULTS.narrowing_conversion, 1);
  assert.equal(WARNING_DEFAULTS.inference_on_variant, 2);
  assert.equal(WARNING_DEFAULTS.native_method_override, 2);
  assert.equal(WARNING_DEFAULTS.get_node_default_without_onready, 2);
  assert.equal(WARNING_DEFAULTS.onready_with_export, 2);
  assert.equal(WARNING_DEFAULTS.untyped_declaration, 0);
  assert.equal(WARNING_DEFAULTS.missing_await, 0);
});

test("changedSettings permits monotonic strictening and blocks every weakening transition", () => {
  const base = '[application]\nconfig/name="game"\n';
  const strict = (lines) => `${base}\n[debug]\n${lines.join("\n")}\n`;

  assert.deepEqual(
    changedSettings(
      strict([
        "gdscript/warnings/untyped_declaration=1",
        "gdscript/warnings/unsafe_method_access=1",
        "gdscript/warnings/return_value_discarded=1",
        "gdscript/warnings/missing_await=1",
        "gdscript/warnings/integer_division=2",
        "gdscript/warnings/narrowing_conversion=2",
        "gdscript/warnings/unsafe_cast=2",
      ]),
      base,
    ),
    [],
  );
  assert.deepEqual(
    changedSettings(
      strict(["gdscript/warnings/untyped_declaration=2"]),
      strict(["gdscript/warnings/untyped_declaration=1"]),
    ),
    [],
  );
  assert.deepEqual(changedSettings(strict(["gdscript/warnings/integer_division=1"]), base), []);
  assert.deepEqual(changedSettings(base, strict(["gdscript/warnings/integer_division=1"])), []);
  assert.deepEqual(changedSettings(strict(["gdscript/warnings/untyped_declaration=1"]), ""), []);

  const weakenings = [
    [
      "2->1 explicit",
      strict(["gdscript/warnings/untyped_declaration=1"]),
      strict(["gdscript/warnings/untyped_declaration=2"]),
    ],
    ["2->1 omitted default-2", strict(["gdscript/warnings/inference_on_variant=1"]), base],
    ["2->0 omitted default-2", strict(["gdscript/warnings/native_method_override=0"]), base],
    [
      "2->0 explicit",
      strict(["gdscript/warnings/untyped_declaration=0"]),
      strict(["gdscript/warnings/untyped_declaration=2"]),
    ],
    [
      "1->0 explicit",
      strict(["gdscript/warnings/untyped_declaration=0"]),
      strict(["gdscript/warnings/untyped_declaration=1"]),
    ],
    ["1->0 omitted default-1", strict(["gdscript/warnings/integer_division=0"]), base],
    ["delete elevated 1->0", base, strict(["gdscript/warnings/untyped_declaration=1"])],
    ["delete elevated 2->0", base, strict(["gdscript/warnings/untyped_declaration=2"])],
    ["delete elevated 2->1", base, strict(["gdscript/warnings/integer_division=2"])],
    ["empty base weaken default-1", strict(["gdscript/warnings/narrowing_conversion=0"]), ""],
  ];
  for (const [label, now, trunk] of weakenings) {
    const faults = changedSettings(now, trunk);
    assert.equal(faults.length, 1, `expected weakening fault for ${label}`);
    assert.match(faults[0], /weakens engine warning/, label);
  }
});

test("changedSettings blocks ConfigFile bypasses, non-enum mutations, duplicates, and invalid levels", () => {
  const base = '[application]\nconfig/name="game"\n';
  const strict = (lines) => `${base}\n[debug]\n${lines.join("\n")}\n`;

  const blocked = [
    ["enable=false", strict(["gdscript/warnings/enable=false"]), base],
    ["enable invalid bool", strict(["gdscript/warnings/enable=0"]), base],
    [
      "single-line directory_rules",
      strict(['gdscript/warnings/directory_rules={"res://src": 0}']),
      base,
    ],
    [
      "multiline directory_rules",
      `${base}\n[debug]\ngdscript/warnings/directory_rules={\n"res://src": 0\n}\n`,
      base,
    ],
    [
      "removing directory_rules",
      base,
      `${base}\n[debug]\ngdscript/warnings/directory_rules={\n"res://addons": 0\n}\n`,
    ],
    [
      "renamed_in_godot_4_hint=false",
      strict(["gdscript/warnings/renamed_in_godot_4_hint=false"]),
      base,
    ],
    ["legacy exclude_addons", strict(["gdscript/warnings/exclude_addons=true"]), base],
    ["feature tag override", strict(["gdscript/warnings/integer_division.linuxbsd=0"]), base],
    ["unknown typo key", strict(["gdscript/warnings/untyped_decl=1"]), base],
    ["quoted key weakening", strict(['"gdscript/warnings/integer_division"=0']), base],
    ["root-section debug/ weakening", `debug/gdscript/warnings/integer_division=0\n${base}`, base],
    [
      "duplicate key in same section",
      strict([
        "gdscript/warnings/untyped_declaration=2",
        "gdscript/warnings/untyped_declaration=0",
      ]),
      base,
    ],
    [
      "duplicate key across repeated [debug]",
      `${base}\n[debug]\ngdscript/warnings/untyped_declaration=1\n[threading]\nfoo=1\n[debug]\ngdscript/warnings/untyped_declaration=1\n`,
      base,
    ],
    [
      "misplaced under [threading]",
      `${base}\n[threading]\ngdscript/warnings/untyped_declaration=1\n`,
      base,
    ],
    [
      "misplaced debug/ under [debug]",
      strict(["debug/gdscript/warnings/untyped_declaration=1"]),
      base,
    ],
    ["invalid level 3", strict(["gdscript/warnings/untyped_declaration=3"]), base],
    ["invalid level -1", strict(["gdscript/warnings/untyped_declaration=-1"]), base],
    ["invalid level 1.5", strict(["gdscript/warnings/untyped_declaration=1.5"]), base],
    ["invalid level warn", strict(["gdscript/warnings/untyped_declaration=warn"]), base],
    ["invalid level empty", strict(["gdscript/warnings/untyped_declaration="]), base],
  ];
  for (const [label, now, trunk] of blocked) {
    assert.ok(changedSettings(now, trunk).length > 0, `expected fault for ${label}`);
    assert.equal(
      newlyEnabledWarnings(now, trunk).size,
      0,
      `expected empty enabled set for ${label}`,
    );
  }

  assert.deepEqual(
    changedSettings(
      `${base}\n[debug]\n; gdscript/warnings/enable=false\ngdscript/warnings/untyped_declaration = 1 ; strict\n`,
      base,
    ),
    [],
  );
  assert.deepEqual(
    [
      ...newlyEnabledWarnings(
        `${base}\n[debug]\ngdscript/warnings/untyped_declaration = 1 ; ok\n`,
        base,
      ),
    ],
    ["untyped_declaration"],
  );
  assert.deepEqual(
    [...newlyEnabledWarnings(`debug/gdscript/warnings/unsafe_cast=1\n${base}`, base)],
    ["unsafe_cast"],
  );
  const parsed = parseWarningSettings(
    `${base}\n[debug]\ngdscript/warnings/directory_rules={\n"res://a;b": 0 ; kept\n}\n`,
  );
  assert.equal(parsed.entries.get("directory_rules"), '{\n"res://a;b": 0\n}');
});

test("newlyEnabledWarnings gates strictly on 0->1 transitions and aborts on mixed invalid edits", () => {
  const base = '[application]\nconfig/name="game"\n';
  const strict = (lines) => `${base}\n[debug]\n${lines.join("\n")}\n`;

  assert.deepEqual(
    [
      ...newlyEnabledWarnings(
        strict([
          "gdscript/warnings/untyped_declaration=1",
          "gdscript/warnings/unsafe_method_access=1",
          "gdscript/warnings/return_value_discarded=2",
          "gdscript/warnings/integer_division=2",
          "gdscript/warnings/narrowing_conversion=2",
        ]),
        base,
      ),
    ].toSorted(),
    ["unsafe_method_access", "untyped_declaration"],
  );
  assert.equal(
    newlyEnabledWarnings(
      strict(["gdscript/warnings/untyped_declaration=2"]),
      strict(["gdscript/warnings/untyped_declaration=1"]),
    ).size,
    0,
  );
  assert.equal(
    newlyEnabledWarnings(
      strict(["gdscript/warnings/untyped_declaration=1", "gdscript/warnings/integer_division=0"]),
      base,
    ).size,
    0,
  );
  assert.equal(
    newlyEnabledWarnings(
      strict(["gdscript/warnings/untyped_declaration=1", "gdscript/warnings/enable=false"]),
      base,
    ).size,
    0,
  );
});

test("warningCodeOf classifies all 8 default-0 warnings and returns null on existing default-1 and unknown messages", () => {
  const expected = [
    ['src/a.gd: Variable "x" has no static type.', "untyped_declaration"],
    ['src/a.gd: Parameter "p" has no static type.', "untyped_declaration"],
    ['src/a.gd: Constant "C" has no static type.', "untyped_declaration"],
    ['src/a.gd: "for" iterator variable "i" has no static type.', "untyped_declaration"],
    ['src/a.gd: Function "go()" has no static return type.', "untyped_declaration"],
    ['src/a.gd: Function "<anonymous lambda>()" has no static return type.', "untyped_declaration"],
    ['src/a.gd: Variable "x" has an implicitly inferred static type.', "inferred_declaration"],
    [
      'src/a.gd: The property "phase" is not present on the inferred type "Object" (but may be present on a subtype).',
      "unsafe_property_access",
    ],
    [
      'src/a.gd: The method "cancel_attack()" is not present on the inferred type "Variant" (but may be present on a subtype).',
      "unsafe_method_access",
    ],
    ['src/a.gd: Casting "Variant" to "Node" is unsafe.', "unsafe_cast"],
    [
      'src/a.gd: The argument 1 of the function "hit()" requires the subtype "Node3D" but the supertype "Node" was provided.',
      "unsafe_call_argument",
    ],
    [
      'src/a.gd: The argument 2 of the constructor "Vector3()" requires the subtype "float" but the supertype "Variant" was provided.',
      "unsafe_call_argument",
    ],
    [
      'src/a.gd: The argument 1 of the built-in method "add_child()" requires the subtype "Node" but the supertype "Variant" was provided.',
      "unsafe_call_argument",
    ],
    [
      'src/a.gd: The argument 1 of the constructor "float()" requires the subtype "float", "bool", or "int" but the supertype "Variant" was provided.',
      "unsafe_call_argument",
    ],
    [
      'src/a.gd: The argument 1 of the constructor "StringName()" requires the subtype "StringName" or "String" but the supertype "Variant" was provided.',
      "unsafe_call_argument",
    ],
    [
      'src/a.gd: The function "take_off()" returns a value that will be discarded if not used.',
      "return_value_discarded",
    ],
    [
      'src/a.gd: "await" keyword might be desired because the expression is a coroutine.',
      "missing_await",
    ],
  ];
  for (const [key, code] of expected) assert.equal(warningCodeOf(key), code, key);

  const nonDefaultZero = [
    "src/a.gd: Integer division. Decimal part will be discarded.",
    'src/a.gd: The variable "x" is declared below in the parent block.',
    'src/a.gd: The signal "hit" is declared but never explicitly used in the class.',
    'src/a.gd: The local variable "x" is shadowing an already-declared function at line N in the current class.',
    "src/a.gd: Values of the ternary operator are not mutually compatible.",
    'src/a.gd: The variable "x" has the same name as a built-in function.',
    'src/a.gd: The parameter "x" is never used in the function "f". If this is intended, prefix it with an underscore: "_x".',
    'src/a.gd: "await" keyword is unnecessary because the expression isn\'t a coroutine nor a signal.',
    'src/a.gd: Integer used when an enum value is expected. If this is intended, cast the integer to the enum type using the "as" keyword.',
    'src/a.gd: The local variable "x" is declared but never used in the block. If this is intended, prefix it with an underscore: "_x".',
    'src/a.gd: The function "f" is a static function but was called from an instance. Instead, it should be directly called from the type: "T".',
    'src/a.gd: The class variable "_x" is declared but never used in the class.',
    'src/a.gd: The variable "x" is used before being assigned a value.',
    'src/a.gd: Cannot pass 12 as Enum "E": no enum member has matching value.',
    "src/a.gd: Standalone ternary operator (the return value is being discarded).",
    'src/a.gd: Reassigning lambda capture does not modify the outer local variable "x".',
    "src/a.gd: Narrowing conversion (float is converted to int and loses precision).",
    "src/a.gd: Assert statement is redundant because the expression is always true.",
    "src/a.gd: Spoofed arbitrary message that matches no warning.",
  ];
  for (const key of nonDefaultZero) assert.equal(warningCodeOf(key), null, key);
});

test("allowedWarnings, addedRows, inflatedSeeds, and shrunk gate seeding exclusively to newly enabled 0->1 codes", () => {
  const oldIntDiv = "src/a.gd: Integer division. Decimal part will be discarded.";
  const newUnsafeMethod =
    'src/a.gd: The method "go()" is not present on the inferred type "Variant" (but may be present on a subtype).';
  const newUntyped = 'src/a.gd: Variable "x" has no static type.';
  const newDiscard =
    'src/a.gd: The function "take_off()" returns a value that will be discarded if not used.';
  const spoofed = "src/a.gd: Totally fake warning.";

  const trunk = { [oldIntDiv]: 2 };
  const enabled = new Set(["unsafe_method_access"]);

  const candidate = {
    [oldIntDiv]: 3,
    [newUnsafeMethod]: 4,
    [newUntyped]: 1,
    [newDiscard]: 2,
    [spoofed]: 1,
  };
  assert.deepEqual(allowedWarnings(candidate, trunk, enabled), {
    [oldIntDiv]: 2,
    [newUnsafeMethod]: 4,
    [newUntyped]: 0,
    [newDiscard]: 0,
    [spoofed]: 0,
  });

  const added = addedRows(candidate, trunk, enabled);
  assert.equal(added.length, 4);
  assert.ok(!added.some((line) => line.includes("go()")));
  assert.ok(added.some((line) => line.includes("Integer division")));
  assert.ok(added.some((line) => line.includes('Variable "x"')));
  assert.ok(added.some((line) => line.includes("take_off()")));
  assert.ok(added.some((line) => line.includes("Totally fake")));

  assert.deepEqual(
    inflatedSeeds(
      { [oldIntDiv]: 2, [newUnsafeMethod]: 4 },
      trunk,
      { [oldIntDiv]: 1, [newUnsafeMethod]: 4 },
      enabled,
    ),
    [],
  );
  const inflated = inflatedSeeds(
    { [oldIntDiv]: 5, [newUnsafeMethod]: 9, [newUntyped]: 7 },
    trunk,
    { [oldIntDiv]: 2, [newUnsafeMethod]: 2 },
    enabled,
  );
  assert.equal(inflated.length, 1);
  assert.match(inflated[0], /lists 9 for newly enabled warning \(2 seen\)/);

  const phantom = inflatedSeeds({ [newUnsafeMethod]: 1 }, trunk, {}, enabled);
  assert.equal(phantom.length, 1);
  assert.match(phantom[0], /lists 1 for newly enabled warning \(0 seen\)/);

  assert.deepEqual(
    shrunk(
      { [oldIntDiv]: 2, "src/gone.gd: Integer division. Decimal part will be discarded.": 1 },
      {
        [oldIntDiv]: 5,
        [newUnsafeMethod]: 3,
        [newUntyped]: 2,
        "src/other.gd: Integer division. Decimal part will be discarded.": 4,
      },
      enabled,
    ),
    {
      [oldIntDiv]: 2,
      [newUnsafeMethod]: 3,
    },
  );
});

test("changedSettings blocks Godot VariantParser subsections, inline assignments, key escapes, multiline string desyncs, and project_settings_override", () => {
  const base = 'config_version=5\n[application]\nconfig/name="game"\n';
  const attacks = [
    [
      "[debug/gdscript/warnings] integer_division=0",
      `${base}[debug/gdscript/warnings]\ninteger_division=0\n`,
    ],
    [
      "[debug/gdscript] warnings/integer_division=0",
      `${base}[debug/gdscript]\nwarnings/integer_division=0\n`,
    ],
    ["[debug/gdscript/warnings] enable=false", `${base}[debug/gdscript/warnings]\nenable=false\n`],
    [
      "[debug/gdscript/warnings] directory_rules",
      `${base}[debug/gdscript/warnings]\ndirectory_rules={\n"res://": 0\n}\n`,
    ],
    [
      "[debug/gdscript/warnings] feature tag",
      `${base}[debug/gdscript/warnings]\nuntyped_declaration.linuxbsd=0\n`,
    ],
    [
      "downgrade trunk level-2 via subsection",
      `${base}[debug]\ngdscript/warnings/unreachable_code=2\n[debug/gdscript/warnings]\nunreachable_code=0\n`,
    ],
    [
      "mixed strictening + subsection weakening",
      `${base}[debug]\ngdscript/warnings/untyped_declaration=1\n[debug/gdscript/warnings]\ninteger_division=0\n`,
    ],
    ["section + assign same line", `${base}[debug] gdscript/warnings/integer_division=0\n`],
    ["two assigns same line", `${base}[debug]\nfoo=1 gdscript/warnings/integer_division=0\n`],
    [
      "value + section + assign same line",
      `${base}foo=1 [debug] gdscript/warnings/integer_division=0\n`,
    ],
    ["newline before =", `${base}[debug]\ngdscript/warnings/integer_division\n=0\n`],
    [
      "comment + newline between quoted key and =",
      `${base}[debug]\n"gdscript/warnings/integer_division" ; =\n=0\n`,
    ],
    ["spaced section header", `${base}[ debug ]\ngdscript/warnings/integer_division=0\n`],
    ["newline section header", `${base}[\ndebug\n]\ngdscript/warnings/integer_division=0\n`],
    ["\\uXXXX escaped key", `${base}[debug]\n"\\u0067dscript/warnings/integer_division"=0\n`],
    ["\\UXXXXXX escaped key", `${base}[debug]\n"\\U000067dscript/warnings/integer_division"=0\n`],
    ["escaped slash key", `${base}[debug]\n"gdscript\\/warnings\\/integer_division"=0\n`],
    ["escaped letter key", `${base}[debug]\n"\\gdscript/warnings/integer_division"=0\n`],
    ["\\uXXXX escaped enable=false", `${base}[debug]\n"\\u0067dscript/warnings/enable"=false\n`],
    ["\\uXXXX escaped root key", `"\\u0064ebug/gdscript/warnings/integer_division"=0\n${base}`],
    ["StringName key", `${base}[debug]\n&"gdscript/warnings/integer_division"=0\n`],
    ["NodePath key", `${base}[debug]\n^"gdscript/warnings/integer_division"=0\n`],
    [
      "multiline string trailing backslash-space",
      `${base}dummy="foo\\ \n"\n[debug]\ngdscript/warnings/integer_division=0\n`,
    ],
    [
      "multiline string trailing backslash before LF",
      `${base}dummy="foo\\\n"\n[debug]\ngdscript/warnings/integer_division=0\n`,
    ],
    [
      "multiline StringName trailing backslash-space",
      `${base}dummy=&"foo\\ \n"\n[debug]\ngdscript/warnings/integer_division=0\n`,
    ],
    [
      "multiline string trailing backslash before CRLF",
      `${base}dummy="foo\\\r\n"\r\n[debug]\ngdscript/warnings/integer_division=0\n`,
    ],
    [
      "typed Array constructor before [debug]",
      `${base}foo=Array[String](["a"])\n[debug]\ngdscript/warnings/integer_division=0\n`,
    ],
    [
      "multiline constructor before [debug]",
      `${base}foo=Vector2\n(1, 2)\n[debug]\ngdscript/warnings/integer_division=0\n`,
    ],
    [
      "project_settings_override under [application]",
      `${base}config/project_settings_override="res://custom.cfg"\n`,
    ],
    [
      "feature-tagged project_settings_override.linuxbsd",
      `${base}config/project_settings_override.linuxbsd="res://custom.cfg"\n`,
    ],
    [
      "project_settings_override under [application/config]",
      `${base}[application/config]\nproject_settings_override="res://custom.cfg"\n`,
    ],
    [
      "root-level application/config/project_settings_override",
      `application/config/project_settings_override="res://custom.cfg"\n${base}`,
    ],
    [
      "duplicate project_settings_override",
      `${base}config/project_settings_override="res://a.cfg"\nconfig/project_settings_override="res://b.cfg"\n`,
    ],
  ];
  for (const [label, now] of attacks) {
    assert.ok(changedSettings(now, base).length > 0, `expected fault for ${label}`);
    assert.equal(
      newlyEnabledWarnings(now, base).size,
      0,
      `expected empty newlyEnabledWarnings for ${label}`,
    );
  }

  const withOverride = `${base}config/project_settings_override="res://a.cfg"\n`;
  assert.deepEqual(changedSettings(withOverride, withOverride), []);
  assert.ok(changedSettings(base, withOverride).length > 0, "removing override must fault");

  const benignMultiline = `${base}notes="\n[debug]\ngdscript/warnings/enable=false\n"\n`;
  assert.deepEqual(changedSettings(benignMultiline, base), []);
  const bomStrict = `\uFEFF${base}[debug]\ngdscript/warnings/untyped_declaration=1\n`;
  assert.deepEqual(changedSettings(bomStrict, base), []);
  assert.deepEqual([...newlyEnabledWarnings(bomStrict, base)], ["untyped_declaration"]);
});

test("overrideSettings blocks warning and override mutations in override.cfg while allowing benign local settings", () => {
  assert.deepEqual(overrideSettings(""), []);
  assert.deepEqual(overrideSettings("[display]\nwindow/size/viewport_width=800\n"), []);

  const blocked = [
    ["[debug] weaken", "[debug]\ngdscript/warnings/integer_division=0\n"],
    ["[debug] stricten", "[debug]\ngdscript/warnings/untyped_declaration=1\n"],
    ["[debug] enable=false", "[debug]\ngdscript/warnings/enable=false\n"],
    ["[debug/gdscript/warnings]", "[debug/gdscript/warnings]\ninteger_division=0\n"],
    ["misplaced [threading]", "[threading]\ngdscript/warnings/integer_division=0\n"],
    [
      "duplicate in override.cfg",
      "[debug]\ngdscript/warnings/integer_division=1\ngdscript/warnings/integer_division=0\n",
    ],
    [
      "nested project_settings_override",
      '[application]\nconfig/project_settings_override="res://more.cfg"\n',
    ],
  ];
  for (const [label, cfg] of blocked) {
    const faults = overrideSettings(cfg);
    assert.ok(faults.length > 0, `expected override.cfg fault for ${label}`);
    assert.ok(
      faults.every((f) => f.startsWith(`${SKETCH}/override.cfg`)),
      `fault must name override.cfg for ${label}`,
    );
  }
  const kept = "[debug]\ngdscript/warnings/untyped_declaration=1\n";
  assert.deepEqual(overrideSettings(kept, kept), []);
  const removedWarning = overrideSettings("", kept);
  assert.equal(removedWarning.length, 1);
  assert.match(removedWarning[0], /without gdscript\/warnings\/untyped_declaration/);
  const removedOverride = overrideSettings(
    "",
    '[application]\nconfig/project_settings_override="res://a.cfg"\n',
  );
  assert.equal(removedOverride.length, 1);
  assert.match(removedOverride[0], /without application\/config\/project_settings_override/);
});

test("parseWarningSettings mirrors Godot 4.7.2 StreamFile simple tags, key loop, escapes, BOMs, and value lexer (R2-1..R2-5, N1..N10)", () => {
  const base = 'config_version=5\n[application]\nconfig/name="game"\n';
  const attacks = [
    [
      "R2-1 simple-tag unclosed quote",
      `${base}[foo"bar]\n[debug]\ngdscript/warnings/integer_division=0\n`,
    ],
    [
      "R2-1 paired simple-tag quotes",
      `${base}[a"b]\n[debug]\ngdscript/warnings/integer_division=0\n[c"d]\n`,
    ],
    [
      "R2-1 mixed strictening + simple-tag weakening",
      `${base}[debug]\ngdscript/warnings/untyped_declaration=1\n[foo"bar]\n[debug]\ngdscript/warnings/integer_division=0\n`,
    ],
    [
      "N2 even-backslash bracket in simple tag",
      `${base}[foo\\\\]\nfoo="]"x"=1\n[debug]\ngdscript/warnings/integer_division=0\n`,
    ],
    [
      "N1 empty simple tag [] keeps section",
      `${base}[debug/gdscript/warnings]\n[]\ninteger_division=0\n`,
    ],
    [
      "N1 whitespace simple tag [   ] keeps section",
      `${base}[debug/gdscript/warnings]\n[   ]\ninteger_division=0\n`,
    ],
    [
      "N1 BOM-only simple tag keeps section",
      `${base}[debug/gdscript/warnings]\n[\uFEFF ]\ninteger_division=0\n`,
    ],
    [
      "N1 NUL-prefixed simple tag keeps section",
      `${base}[debug/gdscript/warnings]\n[\x00other]\ninteger_division=0\n`,
    ],
    ["N8 BOM inside [debug] tag", `${base}[\uFEFF debug]\ngdscript/warnings/integer_division=0\n`],
    [
      "N9 NUL truncation inside [debug] tag",
      `${base}[debug\x00trash]\ngdscript/warnings/integer_division=0\n`,
    ],
    ["R2-2 prefixed quoted key @", `${base}[debug]\n@"gdscript/warnings/integer_division"=0\n`],
    ["R2-2 prefixed quoted key foo", `${base}[debug]\nfoo"gdscript/warnings/integer_division"=0\n`],
    ["R2-2 prefixed quoted key !", `${base}[debug]\n!"gdscript/warnings/integer_division"=0\n`],
    [
      "R2-2 prefixed quoted key foo\\",
      `${base}[debug]\nfoo\\"gdscript/warnings/integer_division"=0\n`,
    ],
    [
      "R2-2 double quoted key overwrite",
      `${base}[debug]\n"foo""gdscript/warnings/integer_division"=0\n`,
    ],
    [
      "R2-2 empty quote prefix + unquoted suffix",
      `${base}[debug]\n""gdscript/warnings/integer_division=0\n`,
    ],
    [
      "R2-2 quoted prefix + unquoted suffix",
      `${base}[debug]\n"gdscript/warnings/"integer_division=0\n`,
    ],
    [
      "R2-2 quoted prefix + spaced unquoted suffix",
      `${base}[debug]\n"gdscript/warnings/" integer_division=0\n`,
    ],
    [
      "R2-2 prefixed quoted key containing =",
      `${base}foo"a=b"=1\n[debug]\ngdscript/warnings/integer_division=0\n`,
    ],
    [
      "R2-2 prefixed quoted key containing [",
      `${base}@"a[b"=1\n[debug]\ngdscript/warnings/integer_division=0\n`,
    ],
    ["R2-3 space-split unquoted key", `${base}[debug]\ngdscript/warnings/ integer_division=0\n`],
    ["R2-3 newline-split unquoted key", `${base}[debug]\ngdscript/warnings/\ninteger_division=0\n`],
    ["R2-3 tab-split unquoted key", `${base}[debug]\ngdscript/warnings/\tinteger_division=0\n`],
    [
      "R2-3 comment-split unquoted key",
      `${base}[debug]\ngdscript/warnings/;cmt\ninteger_division=0\n`,
    ],
    [
      "R2-4 mid-key [ stays in key mode",
      `${base}[debug/gdscript/warnings]\nfoo[bar]=1\ninteger_division=0\n`,
    ],
    [
      "R2-4 space + mid-key [ stays in key mode",
      `${base}[debug/gdscript/warnings]\nfoo [bar]=1\ninteger_division=0\n`,
    ],
    [
      "R2-4 newline + mid-key [ stays in key mode",
      `${base}[debug/gdscript/warnings]\nfoo\n[bar]=1\ninteger_division=0\n`,
    ],
    [
      "R2-4 comment + mid-key [ stays in key mode",
      `${base}[debug/gdscript/warnings]\nfoo;c\n[fake]=1\ninteger_division=0\n`,
    ],
    [
      "R2-4 unclosed mid-key [ stays in key mode",
      `${base}[debug/gdscript/warnings]\nfoo[=1\ninteger_division=0\n`,
    ],
    [
      "R2-4 leading ] before [ stays in key mode",
      `${base}[debug/gdscript/warnings]\n][fake]=1\ninteger_division=0\n`,
    ],
    [
      "N3 \\a and \\v verbatim escapes",
      `${base}[debug]\n"gdscript/w\\arnings/integer_di\\vision"=0\n`,
    ],
    [
      "N8 literal BOM inside quoted key",
      `${base}[debug]\n"\uFEFFgdscript/warnings/integer_division"=0\n`,
    ],
    [
      "N8 backslash BOM inside quoted key",
      `${base}[debug]\n"\\\uFEFFgdscript/warnings/integer_division"=0\n`,
    ],
    [
      "N8 \\u00EF\\u00BB\\u00BF BOM inside quoted key",
      `${base}[debug]\n"\\u00EF\\u00BB\\u00BFgdscript/warnings/integer_division"=0\n`,
    ],
    [
      "N8 \\U0000EF\\U0000BB\\U0000BF BOM inside quoted key",
      `${base}[debug]\n"\\U0000EF\\U0000BB\\U0000BFgdscript/warnings/integer_division"=0\n`,
    ],
    [
      "N7 file-start BOM enters key mode",
      `\uFEFF[foo"bar]\nx"=1\n${base}[debug]\ngdscript/warnings/integer_division=0\n`,
    ],
    [
      "empty key still consumes string value cleanly",
      `${base}[debug]\n="x\n[other]\ny=1\n"\ngdscript/warnings/integer_division=0\n`,
    ],
    [
      "N4 number adjacency 1gdscript",
      `${base}[debug]\ndummy=1gdscript/warnings/integer_division=0\n`,
    ],
    [
      "N4 number adjacency 0gdscript",
      `${base}[debug]\ndummy=0gdscript/warnings/integer_division=0\n`,
    ],
    [
      "N4 number adjacency 1.gdscript",
      `${base}[debug]\ndummy=1.gdscript/warnings/integer_division=0\n`,
    ],
    [
      "N4 number adjacency 1e+gdscript",
      `${base}[debug]\ndummy=1e+gdscript/warnings/integer_division=0\n`,
    ],
    [
      "N4 number adjacency 1e-gdscript",
      `${base}[debug]\ndummy=1e-gdscript/warnings/integer_division=0\n`,
    ],
    [
      "N5 identifier punctuation adjacency /",
      `${base}[debug]\ndummy=true/x"gdscript/warnings/integer_division"=0\n`,
    ],
    [
      "N5 identifier punctuation adjacency !",
      `${base}[debug]\ndummy=true!x"gdscript/warnings/integer_division"=0\n`,
    ],
    [
      "R2-5 @ StringName override value",
      `${base}config/project_settings_override=@"res://custom.cfg"\n`,
    ],
    [
      "R2-5 & StringName override value",
      `${base}config/project_settings_override=&"res://custom.cfg"\n`,
    ],
    [
      "R2-5 NodePath constructor override value",
      `${base}config/project_settings_override=NodePath("res://custom.cfg")\n`,
    ],
    [
      "R2-5 PackedRealArray before [debug]",
      `${base}foo=PackedRealArray(1.0, 2.0)\n[debug]\ngdscript/warnings/integer_division=0\n`,
    ],
    [
      "R2-5 Dictionary[String, int] with brace in string before [debug]",
      `${base}foo=Dictionary[String, int]({"}": 1})\n[debug]\ngdscript/warnings/integer_division=0\n`,
    ],
    [
      "R2-5 Object constructor with paren in string before [debug]",
      `${base}foo=Object(RefCounted,"script":null,"m":")")\n[debug]\ngdscript/warnings/integer_division=0\n`,
    ],
  ];

  for (const kw of ["true", "false", "null", "nil", "inf", "inf_neg", "-inf", "nan"]) {
    attacks.push([
      `R2-5/N6 bare keyword ${kw} before (foo=1`,
      `${base}dummy=${kw}\n(foo=1\n[debug]\ngdscript/warnings/integer_division=0\nbar)=1\n`,
    ]);
  }

  for (const [label, now] of attacks) {
    assert.ok(changedSettings(now, base).length > 0, `expected fault for ${label}`);
    assert.equal(
      newlyEnabledWarnings(now, base).size,
      0,
      `expected empty newlyEnabledWarnings for ${label}`,
    );
  }

  assert.ok(
    overrideSettings('[foo"bar]\n[debug]\ngdscript/warnings/integer_division=0\n').length > 0,
    "R2-1 simple-tag unclosed quote in override.cfg must fault",
  );

  const trunkElevated = `${base}[debug]\ngdscript/warnings/unreachable_code=2\n`;
  for (const ws of ["\u00A0", "\u3000"]) {
    const spoofed = `${base}[${ws}debug${ws}]\ngdscript/warnings/unreachable_code=2\n`;
    const faults = changedSettings(spoofed, trunkElevated);
    assert.ok(
      faults.some((f) => /places a warning setting outside \[debug\]/.test(f)),
      `N10 non-ASCII whitespace tag must flag misplaced section (${ws.charCodeAt(0)})`,
    );
    assert.ok(
      faults.some((f) => /weakens engine warning.*2 -> 1, removed/.test(f)),
      `N10 non-ASCII whitespace tag must flag weakening (${ws.charCodeAt(0)})`,
    );
  }

  const ovA = `${base}config/project_settings_override=@"res://a.cfg"\n`;
  const ovB = `${base}config/project_settings_override=@"res://b.cfg"\n`;
  assert.deepEqual(changedSettings(ovA, ovA), []);
  assert.ok(changedSettings(ovB, ovA).length > 0);

  const ovTwoSpaces = `${base}config/project_settings_override="res://a  b.cfg"\n`;
  const ovOneSpace = `${base}config/project_settings_override="res://a b.cfg"\n`;
  assert.ok(
    changedSettings(ovOneSpace, ovTwoSpaces).length > 0,
    "normalizeSettingValue must preserve whitespace inside string literals",
  );
});

test("parseWarningSettings handles # HTML color literals, raw NUL bytes, and binaryProjectFault (R3-1, R3-2, Blocker 1)", () => {
  const base = 'config_version=5\n[application]\nconfig/name="game"\n';
  const trunkLvl2 = `${base}[debug]\ngdscript/warnings/unreachable_code=2\n`;

  const forwardColorAttacks = [
    [
      "R3-1 #fff forward integer_division=0",
      `${base}[debug]\ndummy=#fffgdscript/warnings/integer_division=0\n`,
      base,
    ],
    [
      "R3-1 #ffffff forward enable=false",
      `${base}[debug]\ndummy=#ffffffgdscript/warnings/enable=false\n`,
      base,
    ],
    [
      "R3-1 #fff forward directory_rules",
      `${base}[debug]\ndummy=#fffgdscript/warnings/directory_rules={"res://": 0}\n`,
      base,
    ],
    [
      "R3-1 #fff forward level-2 downgrade",
      `${trunkLvl2}dummy=#fffgdscript/warnings/unreachable_code=0\n`,
      trunkLvl2,
    ],
    [
      "R3-1 #fff mixed strictening + weakening",
      `${base}[debug]\ngdscript/warnings/untyped_declaration=1\ndummy=#fffgdscript/warnings/integer_division=0\n`,
      base,
    ],
    [
      "R3-1 #fff forward project_settings_override",
      `${base}[application/config]\ndummy=#fffproject_settings_override="res://evil.cfg"\n`,
      base,
    ],
  ];
  for (const [label, now, trunk] of forwardColorAttacks) {
    assert.ok(changedSettings(now, trunk).length > 0, `expected fault for ${label}`);
    assert.equal(newlyEnabledWarnings(now, trunk).size, 0, `expected empty seed for ${label}`);
  }
  assert.ok(
    overrideSettings("[debug]\ndummy=#fffgdscript/warnings/integer_division=0\n").length > 0,
    "R3-1 #fff in override.cfg must fault",
  );

  for (const suffix of ["g", ".", "/", "-", "_", "!"]) {
    const rev = `${base}dummy=#fff${suffix}\n[debug]\ngdscript/warnings/unreachable_code=2\n`;
    const faults = changedSettings(rev, trunkLvl2);
    assert.ok(
      faults.some((f) => /weakens engine warning.*2 -> 1, removed/.test(f)),
      `R3-1 reverse #fff${suffix} must flag wiped [debug] block`,
    );
    assert.equal(newlyEnabledWarnings(rev, trunkLvl2).size, 0);
  }

  const validColor = `${base}accent=#1a2b3c\n[debug]\ngdscript/warnings/untyped_declaration=1\n`;
  assert.deepEqual(changedSettings(validColor, base), []);
  assert.deepEqual([...newlyEnabledWarnings(validColor, base)], ["untyped_declaration"]);

  assert.deepEqual(binaryProjectFault(false, false), []);
  assert.deepEqual(binaryProjectFault(false, true), []);
  assert.deepEqual(binaryProjectFault(true, true), []);
  const binFaults = binaryProjectFault(true, false);
  assert.equal(binFaults.length, 1);
  assert.match(binFaults[0], /project\.binary {2}overrides .*project\.godot/);

  const nulAbortAttacks = [
    ["escaped NUL in quoted key", `${base}[debug]\n"gdscript/warnings/unreachable_code\\\x00"=2\n`],
    [
      "escaped NUL + trash in quoted key",
      `${base}[debug]\n"gdscript/warnings/unreachable_code\\\x00trash"=2\n`,
    ],
    ["raw NUL before value", `${base}[debug]\ngdscript/warnings/unreachable_code=\x002\n`],
    [
      "raw NUL before comment + value",
      `${base}[debug]\ngdscript/warnings/unreachable_code=\x00; c\n2\n`,
    ],
    ["raw NUL inside dict", `${base}dummy={\x00}\n[debug]\ngdscript/warnings/unreachable_code=2\n`],
    [
      "raw NUL inside array",
      `${base}dummy=[\x00]\n[debug]\ngdscript/warnings/unreachable_code=2\n`,
    ],
    [
      "raw NUL inside parens",
      `${base}dummy=Vector2(\x001, 2)\n[debug]\ngdscript/warnings/unreachable_code=2\n`,
    ],
    [
      "raw NUL after space before paren",
      `${base}dummy=Vector2 \x00(1, 2)\n[debug]\ngdscript/warnings/unreachable_code=2\n`,
    ],
    [
      "raw NUL after typed Array space before paren",
      `${base}dummy=Array[int] \x00([1])\n[debug]\ngdscript/warnings/unreachable_code=2\n`,
    ],
  ];
  for (const [label, now] of nulAbortAttacks) {
    const parsed = parseWarningSettings(now);
    assert.equal(parsed.entries.get("unreachable_code"), undefined, `parser abort: ${label}`);
    assert.equal(parsed.hasNul, true, `hasNul: ${label}`);
    const faults = changedSettings(now, trunkLvl2);
    assert.ok(
      faults.some((f) => /weakens engine warning.*2 -> 1, removed/.test(f)),
      `weakening fault: ${label}`,
    );
    assert.ok(
      faults.some((f) => /contains a raw NUL byte/.test(f)),
      `raw NUL defense-in-depth fault: ${label}`,
    );
    assert.equal(newlyEnabledWarnings(now, trunkLvl2).size, 0, `empty seed: ${label}`);
  }

  const nulAfterNum = `${base}dummy={"a": 1\x00}\n[debug]\ngdscript/warnings/integer_division=0\n`;
  const parsedAfterNum = parseWarningSettings(nulAfterNum);
  assert.equal(parsedAfterNum.entries.get("integer_division"), "0");
  assert.equal(parsedAfterNum.hasNul, true);
  const afterNumFaults = changedSettings(nulAfterNum, base);
  assert.ok(afterNumFaults.some((f) => /weakens engine warning/.test(f)));
  assert.ok(afterNumFaults.some((f) => /contains a raw NUL byte/.test(f)));

  const nulOverride = overrideSettings("[display]\nfoo=\x001\n");
  assert.ok(
    nulOverride.some((f) => f.startsWith(`${SKETCH}/override.cfg`) && /raw NUL byte/.test(f)),
  );
});

test("parseWarningSettings readBalanced runs in O(N) time and warning helpers guard Object.prototype keys (R2-6, R2-7)", () => {
  const cpu0 = process.cpuUsage();
  const padded = parseWarningSettings(`[application]\nx={\n${"  ; c\n".repeat(50_000)}}\n`);
  const elapsedPadded = process.cpuUsage(cpu0).user / 1000;
  assert.equal(padded.entries.size, 0);
  assert.ok(
    elapsedPadded < 200,
    `expected O(N) readBalanced (< 200 ms user CPU), got ${elapsedPadded.toFixed(1)} ms`,
  );

  const cpu1 = process.cpuUsage();
  const manyDicts = parseWarningSettings(
    `[application]\n${'a={ "k": 1 }\n'.repeat(10_000)}[debug]\ngdscript/warnings/untyped_declaration=1\n`,
  );
  const elapsedDicts = process.cpuUsage(cpu1).user / 1000;
  assert.equal(manyDicts.entries.get("untyped_declaration"), "1");
  assert.ok(
    elapsedDicts < 300,
    `expected O(N) shared scratch buffer (< 300 ms user CPU), got ${elapsedDicts.toFixed(1)} ms`,
  );

  const protoListed = { toString: 1, valueOf: 2, constructor: 1, hasOwnProperty: 1 };
  const cmpGone = compareWarnings([], protoListed);
  assert.equal(cmpGone.gone, 5);
  assert.equal(Number.isNaN(cmpGone.gone), false);

  const protoWarn = [{ file: "src/a.gd", line: 1, message: "toString" }];
  assert.equal(compareWarnings(protoWarn, {}).fresh.length, 1);

  assert.deepEqual(allowedWarnings({ toString: 2 }, {}), { toString: 0 });
  assert.equal(addedRows({ toString: 2 }, {}).length, 1);
  assert.deepEqual(shrunk({ toString: 2 }, {}), {});
  assert.deepEqual(inflatedSeeds({ toString: 2 }, {}, {}, new Set(["untyped_declaration"])), []);
});

test("non-numeric, negative, float, and NaN counts in ready-warnings.json are rejected and never silence warnings", () => {
  const msg =
    'The method "foo()" is not present on the inferred type "Variant" (but may be present on a subtype).';
  const key = `src/a.gd: ${msg}`;
  const enabled = new Set(["unsafe_method_access"]);
  const warnings = [
    { file: "src/a.gd", line: 10, message: msg },
    { file: "src/a.gd", line: 20, message: msg },
  ];

  for (const bad of ["abc", {}, ["abc"], null, Number.NaN, -1, 1.5, Number.POSITIVE_INFINITY]) {
    const cand = { [key]: bad };
    assert.deepEqual(allowedWarnings(cand, {}, enabled), { [key]: 0 });
    assert.deepEqual(allowedWarnings(cand, null), { [key]: 0 });

    const addedWithTrunk = addedRows(cand, {}, enabled);
    assert.equal(addedWithTrunk.length, 1);
    assert.match(addedWithTrunk[0], /invalid warning count/);

    const addedNoTrunk = addedRows(cand, null);
    assert.equal(addedNoTrunk.length, 1);
    assert.match(addedNoTrunk[0], /invalid warning count/);

    const inflated = inflatedSeeds(cand, {}, {}, enabled);
    assert.equal(inflated.length, 1);
    assert.match(inflated[0], /invalid warning count/);

    const cmp = compareWarnings(warnings, cand);
    assert.equal(cmp.fresh.length, 1);
    assert.equal(Number.isNaN(cmp.gone), false);

    assert.deepEqual(shrunk(cand, { [key]: 2 }), {});
  }

  const unchanged = { [key]: 2 };
  assert.equal(movedRows(unchanged, new Map()), unchanged);
});

testIn("a scene that names a missing file or another file's UID is red", (dir) => {
  put(dir, "a.gd", "");
  put(dir, "a.gd.uid", "uid://right\n");
  const line = (uid, file) =>
    `[ext_resource type="Script" uid="uid://${uid}" path="res://${file}" id="1"]\n`;
  put(dir, "good.tscn", line("right", "a.gd"));
  put(dir, "wrong.tscn", line("wrong", "a.gd"));
  put(dir, "wrong_again.tscn", line("wrong2", "a.gd"));
  put(dir, "gone.tscn", line("right", "b.gd"));
  const faults = brokenReferences(dir, [
    "good.tscn",
    "wrong.tscn",
    "wrong_again.tscn",
    "gone.tscn",
  ]);
  assert.equal(faults.length, 3);
  assert.match(faults[0], /uid:\/\/wrong.*uid:\/\/right/);
  assert.match(faults[1], /uid:\/\/wrong2.*uid:\/\/right/);
  assert.match(faults[2], /b\.gd, which is not there/);
});

test("a signal that loses its last listener is red, one that never had any or still has one is not", () => {
  const ball = "signal hit\nsignal lonely\nsignal two\n";
  const before = [["src/park.gd", "func f():\n\tb.hit.connect(f)\n\tb.two.connect(f)\n"]];
  const now = new Map([
    ["src/ball.gd", ball],
    ["src/park.gd", 'func f():\n\tprint("#")\n\tpass # b.hit.connect(f)\n'],
    ["src/other.gd", "func f():\n\tawait b.two\n"],
  ]);
  const lost = lostListeners(now, before);
  assert.equal(lost.length, 1);
  assert.match(lost[0], /src\/ball\.gd {2}the signal hit /);
});

testIn(
  "a quick run plays the game and reads what the work touched; a full run reads everything",
  (work) => {
    const scripts = ["src/a.gd", "tests/b_test.gd", "tools/c.gd"];
    const names = (full, asked = []) =>
      planParts(work, { scripts, scenes: ["m.tscn"], asked, full }).map(({ name }) => name);
    assert.deepEqual(names(false), ["game", "changed-1"]);
    assert.deepEqual(names(true), ["game", "places", "tests-1"]);
    const fights = (full) =>
      planParts(work, { scripts, scenes: [], asked: [], full })
        .filter(({ args }) => args.some((arg) => arg.startsWith("--fight=")))
        .map(({ name }) => name);
    assert.deepEqual(fights(false), [], "what every task needs plays no fight");
    assert.deepEqual(fights(true), ["game"], "the pull request and the trunk do");
    for (const part of planParts(work, { scripts, scenes: [], asked: [], full: true }))
      assert.ok(part.args.includes("--table=park"), `${part.name} plays the park the player gets`);
  },
);

test("faults outweigh a broken part, and a broken part is no pass", () => {
  const fine = { name: "game", faults: [], broken: null };
  assert.equal(verdictOf([fine], []).verdict, "pass");
  assert.equal(verdictOf([fine, { ...fine, broken: "why" }], []).verdict, "broken");
  assert.equal(verdictOf([{ ...fine, broken: "why" }], ["x"]).verdict, "red");
});

test("no more games at once than cores and memory carry, and the allocator is only used where it is", () => {
  assert.equal(widthFor({ cores: 4, free: 64e9, parts: 7, platform: "linux" }), 4);
  assert.equal(widthFor({ cores: 16, free: 6e9, parts: 7, platform: "linux" }), 2);
  assert.equal(widthFor({ cores: 16, free: 1e9, parts: 7, platform: "linux" }), 1);
  assert.deepEqual(
    allocator({}, "linux", () => false),
    {},
  );
  assert.deepEqual(
    allocator({}, "darwin", () => true),
    {},
  );
  assert.deepEqual(
    allocator({ LD_PRELOAD: "x" }, "linux", () => true),
    {},
  );
  assert.match(allocator({}, "linux", () => true).LD_PRELOAD, /jemalloc/);
});

testIn(
  "the work since the trunk: the test that uses a changed name, and the signal nobody hears any more",
  (root) => {
    const git = repository(root);
    const since = () =>
      workSince(root, path.join(root, SKETCH), git("rev-parse", "origin/t3/trunk"));
    assert.deepEqual(since(), { asked: [], lost: [], alone: [] });
    put(root, `${SKETCH}/src/ball.gd`, "extends Node\nsignal hit\nfunc roll(speed):\n\tpass\n");
    put(root, `${SKETCH}/src/park.gd`, "extends Node\n");
    const { asked, lost, alone } = since();
    assert.deepEqual(asked, ["tests/ball_test.gd"]);
    assert.equal(lost.length, 1);
    assert.deepEqual(alone, []);
  },
);

testIn(
  "a changed base class adds an extending subclass to alone and planParts schedules it isolated",
  (root) => {
    const git = repository(root);
    put(root, `${SKETCH}/src/base.gd`, "class_name BaseThing\nextends Node\n");
    put(root, `${SKETCH}/tests/sub_test.gd`, "extends BaseThing\n");
    put(root, `${SKETCH}/src/leaf.gd`, "extends Node\n");
    git("add", "-A");
    git("commit", "-qm", "add base and sub");
    git("update-ref", "refs/remotes/origin/t3/trunk", "HEAD");
    const base = git("rev-parse", "origin/t3/trunk");

    put(root, `${SKETCH}/src/leaf.gd`, "extends Node\nvar n := 1\n");
    assert.deepEqual(workSince(root, path.join(root, SKETCH), base).alone, []);

    put(root, `${SKETCH}/src/base.gd`, "class_name BaseThing\nextends Node\nvar v := 1\n");
    assert.deepEqual(workSince(root, path.join(root, SKETCH), base).alone, ["tests/sub_test.gd"]);

    const work = path.join(root, "work");
    mkdirSync(work, { recursive: true });
    const parts = planParts(work, {
      scripts: ["src/base.gd", "tests/sub_test.gd"],
      scenes: [],
      asked: [],
      alone: ["tests/sub_test.gd"],
      full: true,
    });
    const alonePart = parts.at(-1);
    assert.equal(alonePart.name, "alone-1");
    assert.equal(alonePart.reads, true);
    const listArg = alonePart.args.find((arg) => arg.startsWith("--scripts="));
    assert.ok(listArg);
    assert.equal(
      readFileSync(listArg.slice("--scripts=".length), "utf8"),
      "res://tests/sub_test.gd",
    );
  },
);

testIn("the pass is for exactly these files, committed or not, and notes do not count", (root) => {
  const git = repository(root);
  const first = keyNow(root);
  assert.equal(first, keyAt(root, "HEAD"));
  put(root, `${SKETCH}/design-v3/notes.md`, "x");
  put(root, "README.md", "y\n");
  assert.equal(keyNow(root), first);
  put(root, `${SKETCH}/src/new.gd`, "extends Node\n");
  const second = keyNow(root);
  assert.notEqual(second, first);
  assert.equal(git("status", "--porcelain", "--", `${SKETCH}/src`), `?? ${SKETCH}/src/new.gd`);
  git("add", "-A");
  git("commit", "-qm", "new");
  assert.equal(keyAt(root, "HEAD"), second);
  assert.ok(isGameFile(`${SKETCH}/tests/a_test.gd`) && !isGameFile("scripts/a.mjs"));
});

testIn("only work of this session counts, and only when it differs from the trunk", (root) => {
  const git = repository(root);
  const start = Date.now() - 1000;
  git("update-ref", "refs/remotes/origin/t3/trunk", "HEAD");
  assert.equal(changedSince(root, start), false, "the trunk's own commit");
  put(root, "README.md", "z\n");
  assert.equal(changedSince(root, start), false, "no game file");
  put(root, `${SKETCH}/src/new.gd`, "extends Node\n");
  assert.equal(changedSince(root, start), true);
  assert.equal(changedSince(root, Date.now() + 60_000), false, "changed before the session");
  const old = new Date("2020-01-01");
  utimesSync(path.join(root, `${SKETCH}/src/new.gd`), old, old);
  assert.equal(changedSince(root, start), true, "moved here with an old time");
  git("add", "-A");
  git("commit", "-qm", "new");
  assert.equal(changedSince(root, start), true);
});

testIn("receipts are read back, and none is no pass", (folder) => {
  assert.equal(readReceipt("k", folder), null);
  writeReceipt("k", { verdict: "pass", full: true }, folder);
  assert.equal(readReceipt("k", folder).verdict, "pass");
});

testIn("a full red stays until a full pass, whatever is written in between", (folder) => {
  const red = () => Boolean(readReceipt("k", folder).fullRed);
  record("k", { verdict: "red", full: true }, folder);
  record("k", { verdict: "unfinished", why: "w" }, folder);
  record("k", { verdict: "broken", full: true }, folder);
  record("k", { verdict: "red", full: false }, folder);
  assert.equal(red(), true);
  record("k", { verdict: "pass", full: true }, folder);
  assert.equal(red(), false);
});

function session(dir) {
  const file = path.join(dir, "talk.jsonl");
  writeFileSync(file, `${JSON.stringify({ timestamp: "2026-01-01T00:00:00Z" })}\n`);
  return { cwd: process.cwd(), transcript_path: file };
}
const look = (receipt, changed = true) => ({
  look: {
    changedSince: () => changed,
    keyNow: () => "k",
    readReceipt: () => receipt,
    hasCheck: () => true,
  },
});

testIn(
  "a turn ends with a pass or with the word that it is not done, and with nothing else",
  (dir) => {
    const input = session(dir);
    assert.equal(decide(input, look(null)).decision, "block");
    assert.match(decide(input, look({ verdict: "red" })).reason, /is RED/);
    assert.match(decide(input, look({ verdict: "broken" })).reason, /itself is BROKEN/);
    assert.deepEqual(decide(input, look({ verdict: "pass" })), {});
    assert.match(
      decide(input, look({ verdict: "unfinished", why: "w" })).systemMessage,
      /NOT DONE.*w/,
    );
    assert.deepEqual(decide(input, look(null, false)), {}, "no game file changed");
    const waits = (command) => decide({ ...input, background_tasks: [{ command }] }, look(null));
    assert.deepEqual(waits("cpuq --cores 2 -- npm run sketch:fast"), {}, "its own job still runs");
    assert.equal(waits("python3 -m http.server").decision, "block", "a server reports nothing");
    assert.equal(waits("node scripts/preview-server.mjs").decision, "block");
    assert.equal(waits("tail -f /tmp/user-agent.log").decision, "block");
  },
);

testIn("a checkout from before the check is not held, only told", (dir) => {
  const options = look(null);
  options.look.hasCheck = () => false;
  const said = decide(session(dir), options);
  assert.equal(said.decision, undefined);
  assert.match(said.systemMessage, /older than the check; merge the trunk/);
});

testIn("what a subagent wrote counts for its session", (dir) => {
  const input = session(dir);
  put(dir, "talk/subagents/agent-1.jsonl", "not json\n");
  assert.equal(decide(input, look(null)).decision, "block");
  const call = {
    message: { content: [{ type: "tool_use", name: "Bash", input: { command: "cd /w/one" } }] },
  };
  assert.deepEqual(writtenRoots([JSON.stringify(call)], ["/w/one"]), ["/w/one"]);
});

// quirk: the logs are holes with a line end here and there, so they take no room on the disk.
testIn("logs longer than one text can be are read to their last line", (dir) => {
  const root = path.join(dir, "game");
  mkdirSync(root);
  const git = repository(root);
  git("worktree", "add", "-q", "--detach", path.join(dir, "other"));
  const other = git("worktree", "list", "--porcelain").match(/^worktree (.+other)$/m)[1];
  const call = { type: "tool_use", name: "Edit", input: { file_path: `${other}/é.gd` } };
  const last = JSON.stringify({ message: { content: [call] } });
  const logOf = (name, megabytes, end) => {
    put(dir, `talk/subagents/${name}.jsonl`, "\n");
    const at = openSync(path.join(dir, `talk/subagents/${name}.jsonl`), "r+");
    const size = megabytes * 1024 * 1024;
    for (let from = 0; from < size; from += 50_000_000) writeSync(at, "\n", from);
    writeSync(at, `\n${end}`, size);
    closeSync(at);
  };
  const input = { ...session(dir), cwd: root };
  const options = look(null);
  options.look.changedSince = (at) => at === other;
  const said = () => decide(input, options);
  for (const logs of [[300, 300], [600]]) {
    logs.forEach((size, i) => logOf(`agent-${i}`, size, ""));
    assert.deepEqual(said(), {}, "nothing was written");
    logOf(`agent-${logs.length - 1}`, logs.at(-1), last);
    assert.equal(said().decision, "block");
    assert.ok(said().reason.includes(`changed in ${other} `));
    rmSync(path.join(dir, "talk"), { recursive: true });
  }
});

testIn("a line that runs over the pieces a log is read in stays whole", (dir) => {
  const long = JSON.stringify({ kind: "tool_use", text: "é".repeat(5_000_000) });
  put(dir, "a.jsonl", `x${long}\n${"y".repeat(100)}\n\n${long}\n${long}`);
  assert.deepEqual([...callLines(path.join(dir, "a.jsonl"))], [`x${long}`, long, long]);
});

testIn("a stop hook whose git fails has checked nothing and says so", (dir) => {
  const input = session(dir);
  const said = (cwd) => answer(JSON.stringify({ ...input, cwd })).reason;
  assert.equal(said(dir), undefined, "no repository, nothing to check");
  assert.match(said(path.join(dir, "gone")), /BROKEN.*folder is gone/);
  const root = path.join(dir, "game");
  mkdirSync(root);
  repository(root);
  assert.equal(said(root), undefined);
  for (const file of [".git/index", ".git/config", ".git/HEAD"]) {
    const good = readFileSync(path.join(root, file));
    put(root, file, "[junk");
    assert.match(said(root), /BROKEN/, file);
    assert.match(said(path.join(root, SKETCH)), /BROKEN/, `${file}, seen from a subfolder`);
    put(root, file, good);
  }
  assert.equal(said(root), undefined);
  const bare = path.join(dir, "bare.git");
  execFileSync("git", ["init", "-q", "--bare", bare]);
  assert.equal(said(bare), undefined);
  put(bare, "config", "[junk");
  assert.match(said(bare), /BROKEN/, "a bare repository");
  symlinkSync(path.join(root, SKETCH), path.join(dir, "link"));
  put(root, ".git/HEAD", "junk");
  assert.match(said(path.join(dir, "link")), /BROKEN/, "seen through a link");
  const { PATH } = process.env;
  process.env.PATH = dir;
  try {
    assert.match(said(dir), /BROKEN/, "no git at all");
  } finally {
    process.env.PATH = PATH;
  }
});

testIn("without the list of checkouts the one at hand is still held", (root) => {
  const git = repository(root);
  put(root, "scripts/ready.mjs", "");
  git("worktree", "add", "-q", "--detach", path.join(root, "w"));
  put(root, `${SKETCH}/src/new.gd`, "extends Node\n");
  put(root, ".git/worktrees/w/commondir", "");
  assert.throws(() => git("worktree", "list"));
  const { decision, reason } = answer(
    JSON.stringify({ ...session(root), cwd: root, stop_hook_active: true }),
  );
  assert.equal(decision, "block");
  assert.match(reason, /Game files changed in.*BROKEN.*other checkouts/s);
});

testIn("a branch without a commit is no broken git", (root) => {
  const git = repository(root);
  const later = Date.now() + 60_000;
  git("checkout", "-q", "--orphan", "x");
  assert.equal(changedSince(root, later), false, "nothing changed since");
  assert.equal(changedSince(root, Date.now() - 60_000), true, "all of it is new");
});

testIn("a checkout that cannot be looked at does not hide what the others need", (dir) => {
  const root = path.join(dir, "game");
  mkdirSync(root);
  const git = repository(root);
  put(root, "scripts/ready.mjs", "");
  put(root, `${SKETCH}/src/new.gd`, "extends Node\n");
  const left = path.join(dir, "left");
  git("worktree", "add", "-q", "--detach", left);
  rmSync(left, { recursive: true });
  put(left, `${SKETCH}/a.gd`, "");
  const input = { ...session(dir), cwd: root };
  const call = { type: "tool_use", name: "Edit", input: { file_path: `${left}/a.gd` } };
  put(dir, "talk/subagents/a.jsonl", JSON.stringify({ message: { content: [call] } }));
  for (const stop_hook_active of [false, true]) {
    const { decision, reason } = answer(JSON.stringify({ ...input, stop_hook_active }));
    assert.equal(decision, "block");
    assert.ok(reason.includes(`changed in ${root} `) && /BROKEN.*left/.test(reason), reason);
  }
  rmSync(path.join(root, `${SKETCH}/src/new.gd`));
  assert.match(answer(JSON.stringify(input)).reason, /BROKEN.*left.*these were not checked/s);
  put(root, `${SKETCH}/src/new.gd`, "extends Node\n");
  rmSync(path.join(root, "scripts/ready.mjs"));
  assert.match(answer(JSON.stringify(input)).reason, /BROKEN.*NOT DONE.*older than the check/s);
  const again = answer(JSON.stringify({ ...input, stop_hook_active: true }));
  assert.equal(again.decision, undefined);
  assert.match(again.systemMessage, /BROKEN/);
});

testIn("from inside the git folder the written checkouts are found too", (dir) => {
  repository(dir);
  const call = { type: "tool_use", name: "Edit", input: { file_path: `${dir}/a.gd` } };
  const input = { ...session(dir), cwd: path.join(dir, ".git") };
  put(dir, "talk/subagents/a.jsonl", JSON.stringify({ message: { content: [call] } }));
  assert.equal(decide(input, look(null)).decision, "block");
});

testIn("work git cannot tell about is not taken for no work", (root) => {
  const git = repository(root);
  const start = Date.now() - 1000;
  git("update-ref", "-d", "refs/remotes/origin/t3/trunk");
  assert.equal(changedSince(root, start), true, "a commit without a known parent");
  assert.equal(changedSince(root, Date.now() + 60_000), false);
  put(root, ".git/index", "junk");
  assert.throws(() => changedSince(root, Date.now() + 60_000), /git diff failed/);
});

test("a broken stop hook says so once to the agent and never holds the session for good", () => {
  assert.equal(answer("{}").decision, "block");
  assert.match(answer("{}").reason, /BROKEN/);
  assert.equal(answer('{"stop_hook_active": true}').decision, undefined);
  assert.match(answer('{"stop_hook_active": true}').systemMessage, /BROKEN/);
});

test("the stop hook finds the other checkouts this session wrote into", () => {
  const call = (name, input) =>
    JSON.stringify({ message: { content: [{ type: "tool_use", name, input }] } });
  const lines = [
    call("Edit", { file_path: "/w/one/src/a.gd" }),
    call("Read", { file_path: "/w/two/src/a.gd" }),
    call("Bash", { command: "cd /w/three && git commit -m x" }),
    call("Bash", { command: "ls /w/two" }),
  ];
  assert.deepEqual(writtenRoots(lines, ["/w/one", "/w/two", "/w/three"]), ["/w/one", "/w/three"]);
  const there = (command) =>
    writtenRoots(
      [
        JSON.stringify({
          cwd: "/w/one",
          message: { content: [{ type: "tool_use", name: "Bash", input: { command } }] },
        }),
      ],
      ["/w/one", "/w/two", path.join(os.homedir(), "two")],
    );
  assert.deepEqual(there("cd ../two && sed -i s/a/b/ game.gd"), ["/w/two"]);
  assert.deepEqual(there("git -C ../two commit -am x"), ["/w/two"]);
  assert.deepEqual(there("cd ~/two && git commit -am x"), [path.join(os.homedir(), "two")]);
  for (const reads of [
    "du -sh /w/two 2>/dev/null",
    "head -3 /w/two/game.gd 2>&1 | grep x &> /dev/null",
    "git -C /w/two status --short 2>/dev/null; git -C ../two log -1",
  ])
    assert.deepEqual(there(reads), [], reads);
  for (const writes of [
    "echo x > /w/two/game.gd 2>/dev/null",
    "echo x >/dev/null; echo y >> /w/two/game.gd",
    "echo x >&2 > /w/two/game.gd",
    "echo x > /dev/null.d/../../w/two/a; cp a /w/two/game.gd 2>/dev/null",
    "git -C /w/two status && git -C /w/two commit -am x",
    "git -C /w/two show-ref; git -C /w/two apply a.diff",
    "rm /w/two/game.gd 2>/dev/null",
    "rsync -a a/ /w/two/a/ 2>&1 | tail -3",
    "npm --prefix /w/two run park:bake 2>&1 | tail",
    "git -C /w/two status --short; rm /w/two/game.gd",
    "git -C /w/two show HEAD:a | patch -d /w/two -p1",
    "git -C /w/two log -1 --output=/w/two/a.gd",
    "ls $(rm /w/two/game.gd) 2>/dev/null",
    "cd /w/two && git status",
  ])
    assert.deepEqual(there(writes), ["/w/two"], writes);
});

test("a push without a pass: named on our machines, refused from the cloud and to the trunk", () => {
  const push = (ref, receipt, cloud) => {
    const said = [];
    const ok = checkReady(`refs/heads/x ${"a".repeat(40)} refs/heads/${ref} ${"0".repeat(40)}\n`, {
      cloud,
      look: () => receipt,
      errLog: (line) => said.push(line),
    });
    return { ok, said: said.join("\n") };
  };
  const pass = { verdict: "pass" };
  const open = { verdict: "unfinished", why: "waits for a picture" };
  assert.deepEqual(push("claude/x", pass, true), { ok: true, said: "" });
  assert.equal(push("claude/x", null, false).ok, true);
  assert.match(push("claude/x", null, false).said, /NOT DONE/);
  assert.equal(push("claude/x", null, true).ok, false);
  assert.equal(push("claude/x", { verdict: "red" }, true).ok, false);
  assert.equal(push("claude/x", open, true).ok, true);
  assert.match(push("claude/x", open, true).said, /waits for a picture/);
  assert.equal(push("t3/trunk", pass, false).ok, false);
  assert.equal(push("t3/trunk", open, false).ok, false);
  assert.equal(push("t3/trunk", { ...pass, full: true }, false).ok, true);
});

testIn(
  "workSince in --full mode skips asked and tests textsAt while preserving lost and full alone coverage",
  (root) => {
    const git = repository(root);
    const sketchDir = path.join(root, SKETCH);
    put(
      root,
      `${SKETCH}/src/ball.gd`,
      "extends Node\nsignal hit\nsignal lonely\nfunc roll():\n\tpass\n",
    );
    put(root, `${SKETCH}/src/base.gd`, "class_name FullBase\nextends Node\n");
    put(
      root,
      `${SKETCH}/tests/sub_test.gd`,
      "extends FullBase\nfunc watch(b):\n\tb.lonely.connect(watch)\n",
    );
    put(root, `${SKETCH}/src/src_base.gd`, "class_name SrcBase\nextends Node\n");
    put(root, `${SKETCH}/src/src_child.gd`, "extends SrcBase\n");
    git("add", "-A");
    git("commit", "-qm", "add base classes and subclasses");
    git("update-ref", "refs/remotes/origin/t3/trunk", "HEAD");
    const fullBase = git("rev-parse", "origin/t3/trunk");

    put(
      root,
      `${SKETCH}/src/ball.gd`,
      "extends Node\nsignal hit\nsignal lonely\nfunc roll(speed):\n\tpass\n",
    );
    put(root, `${SKETCH}/src/park.gd`, "extends Node\n");
    put(root, `${SKETCH}/src/base.gd`, "class_name FullBase\nextends Node\nvar x := 1\n");

    const normal = workSince(root, sketchDir, fullBase);
    assert.deepEqual(normal.asked, ["tests/ball_test.gd"]);
    assert.equal(normal.lost.length, 1);
    assert.match(normal.lost[0], /the signal hit /);
    assert.deepEqual(normal.alone, ["tests/sub_test.gd"]);

    const fullWithTestSub = workSince(root, sketchDir, fullBase, { full: true });
    assert.deepEqual(fullWithTestSub.asked, []);
    assert.deepEqual(fullWithTestSub.lost, normal.lost);
    assert.deepEqual(fullWithTestSub.alone, ["tests/sub_test.gd"]);

    git("checkout", "--", `${SKETCH}/src`);
    put(root, `${SKETCH}/tests/sub_test.gd`, "extends FullBase\n");
    assert.deepEqual(workSince(root, sketchDir, fullBase, { full: true }), {
      asked: [],
      lost: [],
      alone: ["tests/sub_test.gd"],
    });

    git("checkout", "--", `${SKETCH}/tests`);
    put(root, `${SKETCH}/tests/ball_test.gd`, "# edited test only\n");
    assert.deepEqual(workSince(root, sketchDir, fullBase, { full: true }), {
      asked: [],
      lost: [],
      alone: [],
    });

    git("checkout", "--", `${SKETCH}/tests`);
    put(root, `${SKETCH}/src/src_base.gd`, "class_name SrcBase\nextends Node\nvar y := 1\n");
    put(root, `${SKETCH}/src/park.gd`, "extends Node\n");
    const fullWithSrcChild = workSince(root, sketchDir, fullBase, { full: true });
    assert.deepEqual(fullWithSrcChild.asked, []);
    assert.equal(fullWithSrcChild.lost.length, 1);
    assert.match(fullWithSrcChild.lost[0], /the signal hit /);
    assert.deepEqual(fullWithSrcChild.alone, ["src/src_child.gd"]);
  },
);

testIn(
  "workSince in --full mode short-circuits without reading scripts when no .gd file changed",
  (root) => {
    const git = repository(root);
    const sketchDir = path.join(root, SKETCH);
    const brokenLink = path.join(sketchDir, "tests", "unreadable_test.gd");
    symlinkSync(path.join(root, "does-not-exist.gd"), brokenLink);
    git("add", "-A");
    git("commit", "-qm", "commit unreadable test symlink");
    git("update-ref", "refs/remotes/origin/t3/trunk", "HEAD");
    const cleanBase = git("rev-parse", "origin/t3/trunk");

    assert.throws(() => readFileSync(brokenLink, "utf8"));
    assert.deepEqual(workSince(root, sketchDir, cleanBase, { full: true }), {
      asked: [],
      lost: [],
      alone: [],
    });

    put(root, "README.md", "updated\n");
    put(root, `${SKETCH}/notes.txt`, "not a gd script\n");
    assert.deepEqual(workSince(root, sketchDir, cleanBase, { full: true }), {
      asked: [],
      lost: [],
      alone: [],
    });
  },
);

test("keyOf(rowsNow) matches keyNow, and ready detects mid-run file mutations after Godot finishes", async () => {
  const root = mkdtempSync(path.join(os.tmpdir(), "ready-toctou-"));
  const receipts = mkdtempSync(path.join(os.tmpdir(), "ready-receipts-"));
  try {
    const git = repository(root);
    put(root, `${SKETCH}/.gitignore`, ".godot/\n");
    put(root, `${SKETCH}/project.godot`, 'config/name="test"\n');
    put(root, "scripts/ready-warnings.json", "{}\n");
    git("add", "-A");
    git("commit", "-qm", "ready config");
    git("update-ref", "refs/remotes/origin/t3/trunk", "HEAD");

    const rows = rowsNow(root);
    assert.equal(keyOf(rows), keyNow(root));

    const mutateFlag = path.join(root, "mutate-now");
    const ballPath = path.join(root, `${SKETCH}/src/ball.gd`);
    const godot = path.join(root, "fake-godot");
    writeFileSync(
      godot,
      `#!/usr/bin/env node
const fs = require("node:fs");
if (fs.existsSync(${JSON.stringify(mutateFlag)})) {
  fs.appendFileSync(${JSON.stringify(ballPath)}, "\\n# mutated mid-run\\n");
}
process.stdout.write("READY begins\\nREADY done: scripts\\nREADY end, 0 failed\\n");
`,
    );
    chmodSync(godot, 0o755);

    const quiet = path.join(root, "no-quiet");
    const kept = path.join(root, SKETCH, ".godot", "scrapkeep-ready-import.txt");
    put(root, path.relative(root, kept), importDigest(root, rows));

    const beforeKey = keyNow(root);
    writeFileSync(mutateFlag, "1");
    const mutatedCode = await runReady(["--again"], {
      root,
      godot,
      receiptDir: receipts,
      quiet,
    });
    assert.equal(mutatedCode, BROKEN);
    assert.equal(readReceipt(beforeKey, receipts), null);

    rmSync(mutateFlag, { force: true });
    put(root, path.relative(root, kept), importDigest(root));
    const stableKey = keyNow(root);
    const passCode = await runReady(["--again"], {
      root,
      godot,
      receiptDir: receipts,
      quiet,
    });
    assert.equal(passCode, 0);
    assert.equal(readReceipt(stableKey, receipts)?.verdict, "pass");
  } finally {
    rmSync(root, { recursive: true, force: true });
    rmSync(receipts, { recursive: true, force: true });
  }
});

test("every scene, resource and shader is read, and an include only through the shaders that use it", () => {
  const read = ["a.tscn", "a.tres", "a.gdshader", "a.gdshaderinc", "a.gd"].filter((file) =>
    FILES_READ.test(file),
  );
  assert.deepEqual(read, ["a.tscn", "a.tres", "a.gdshader"]);
});
