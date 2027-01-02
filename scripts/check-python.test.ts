import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import {
  checkPython,
  checkPythonAsync,
  checkPythonBatch,
  checkPythonSource,
  checkPythonStrict,
  formatPythonFindings,
} from "./check-python.ts";
import { REPO_ROOT } from "./lib/cli.mjs";

type CaseTuple = readonly [label: string, source: string];

const P1_CASES: readonly CaseTuple[] = [
  ["syntax", "def broken(:\n    pass\n"],
  ["indent", "def f():\n    x = 1\n  y = 2\n"],
  ["return outside function", "return 1\n"],
  ["break outside loop", "break\n"],
  ["continue outside loop", "continue\n"],
  ["duplicate param", "def f(a, a):\n    return a\n"],
];

const P2_CASES: readonly CaseTuple[] = [
  ["undefined global", "def f():\n    return missing_var + 1\n"],
  ["undefined module name", "x = not_defined + 1\n"],
  ["module forward use-before-def", "x = later + 1\nlater = 2\n"],
  ["undefined in class body", "class C:\n    val = missing_cls_var\n"],
  ["class body local used in method", "class C:\n    k = 1\n    def m(self):\n        return k\n"],
  [
    "skyislands loop use-before-assignment",
    "def spill(ring_fn):\n    for k in range(3):\n        ring = k\n        if k:\n            ring_fn(prev, ring)\n        prev = ring\n",
  ],
  [
    "pilots/body branch use-before-assignment",
    "def split(ob, names):\n    for value, _ in enumerate(['', *names]):\n        if value:\n            _ = source.copy()\n        else:\n            source = ob.copy()\n    return source\n",
  ],
  [
    "shadowing global UnboundLocalError",
    "x = 1\ndef f():\n    y = x + 1\n    x = 2\n    return y\n",
  ],
  ["undefined annotation param/return", "def f(x: MissingType) -> MissingRet:\n    return 1\n"],
  ["undefined variable annotation", "x: MissingVarType = 1\n"],
  ["undefined class field annotation", "class C:\n    a: MissingFieldType\n"],
  [
    "closure-captured local used before assignment (LOAD_DEREF)",
    "def outer():\n    print(x)\n    x = 1\n    def inner():\n        return x\n    return inner\n",
  ],
  [
    "STORE_DEREF does not mask unbound local (Python 3.10 cell/fast separation)",
    "def outer():\n    cell_var = 1\n    if False:\n        return (lambda: cell_var)()\n    return unbound_local\n    unbound_local = 2\n",
  ],
  [
    "nested class with freevar still catches undefined LOAD_NAME",
    "def f():\n    a = 1\n    class C:\n        x = a\n        y = COMPLETELY_UNDEFINED\n    return C\n",
  ],
  ["use-after-del local (DELETE_FAST)", "def f():\n    x = 1\n    del x\n    return x\n"],
  [
    "use-after-del closure var (DELETE_DEREF)",
    "def outer():\n    x = 1\n    del x\n    def inner():\n        return x\n    return x\n",
  ],
  [
    "use-after-del nonlocal freevar (DELETE_DEREF)",
    "def outer():\n    x = 1\n    def inner():\n        nonlocal x\n        del x\n        return x\n    return inner\n",
  ],
];

const P3_CASES: readonly CaseTuple[] = [
  ["dup string const map", 'd = {"a": 1, "b": 2, "a": 3}\n'],
  ["dup string with dynamic values", 'def f(g):\n    return {"a": g(), "a": g()}\n'],
  ["dup int keys", 'd = {1: "a", 1: "b"}\n'],
  ["dup bool/int keys", 'd = {True: "a", 1: "b"}\n'],
  ["dup tuple keys", 'd = {(1, 2): "a", (1, 2): "b"}\n'],
  ["dup int with dynamic values", "def f(g):\n    return {1: g(), 1: g()}\n"],
  ["dup across single **unpack", 'other = {}\nd = {"a": 1, **other, "a": 2}\n'],
  [
    "dup across **unpack with const key maps",
    'other = {}\nd = {"a": 1, "b": 2, **other, "a": 3, "c": 4}\n',
  ],
  ["dup across multiple **unpacks", 'def f(a, b):\n    return {**a, "x": 1, **b, "x": 2}\n'],
];

const CLEAN_CASES: readonly CaseTuple[] = [
  [
    "forward function + module const",
    "def a():\n    return b() + LATER\ndef b():\n    return 1\nLATER = 2\n",
  ],
  [
    "class methods and self",
    "class C:\n    x = 1\n    def m(self):\n        return self.x + C.x\n",
  ],
  ["walrus and comprehension", "ys = [y for x in [1, 2] if (y := x * 2) > 1]\n"],
  [
    "if/else binding",
    "def f(c):\n    if c:\n        v = 1\n    else:\n        v = 2\n    return v\n",
  ],
  [
    "try/except as",
    "def f():\n    try:\n        return 1\n    except Exception as err:\n        return str(err)\n",
  ],
  ["with as", "def f(ctx):\n    with ctx as h:\n        return h\n"],
  [
    "match/case",
    "def f(x):\n    match x:\n        case (a, b):\n            return a + b\n        case _:\n            return 0\n",
  ],
  [
    "global assigned in function",
    "def init():\n    global G\n    G = 1\ndef read():\n    return G\n",
  ],
  [
    "nonlocal",
    "def outer():\n    v = 0\n    def inner():\n        nonlocal v\n        v += 1\n    inner()\n    return v\n",
  ],
  [
    "nonlocal del then reassign",
    "def outer():\n    v = 0\n    def inner():\n        nonlocal v\n        del v\n        v = 2\n        return v\n    return inner\n",
  ],
  ["closure parameter cell", "def outer(x):\n    def inner():\n        return x\n    return x\n"],
  [
    "nested class using freevar",
    "def f():\n    a = 1\n    class C:\n        x = a\n    return C\n",
  ],
  ["dict unpack distinct keys", 'def f(a):\n    return {**a, "x": 1, "y": 2}\n'],
  ["star import", "from math import *\nx = sin(0)\n"],
  [
    "TYPE_CHECKING import",
    "from typing import TYPE_CHECKING\nif TYPE_CHECKING:\n    from pathlib import Path\ndef f(p: 'Path'):\n    return p\n",
  ],
  [
    "future annotations",
    "from __future__ import annotations\ndef f(x: ForwardType) -> ForwardType:\n    return x\nclass ForwardType:\n    pass\n",
  ],
  ["is None/True/False", "def f(x):\n    return x is None or x is True or x is not False\n"],
  ["PEP 695 generic", "def ident[T](x: T) -> T:\n    return x\n"],
  [
    "posonly + kwonly + varargs",
    "def f(a, /, b, *args, c=1, **kwargs):\n    return (a, b, args, c, kwargs)\n",
  ],
  [
    "fixed skyislands pattern",
    "def spill(ring_fn):\n    prev = None\n    for k in range(3):\n        ring = k\n        if prev is not None:\n            ring_fn(prev, ring)\n        prev = ring\n",
  ],
  [
    "fixed pilots/body pattern",
    "def split(ob, names):\n    source = ob.copy()\n    for value, _ in enumerate(['', *names]):\n        if value:\n            _ = source.copy()\n    return source\n",
  ],
];

function assertRuleCases(cases: readonly CaseTuple[], expectedRule: string): void {
  const results = checkPythonBatch(cases.map(([, source]) => ({ relPath: "planted.py", source })));
  cases.forEach(([label], idx) => {
    const hits = results[idx] ?? [];
    assert.ok(
      hits.some((f) => f.rule === expectedRule),
      `${label}: expected ${expectedRule} finding, got ${JSON.stringify(hits)}`,
    );
  });
}

test("live repository passes checkPython and checkPythonAsync (P1-P5) with zero findings", async (): Promise<void> => {
  const syncRes = checkPython(REPO_ROOT);
  assert.equal(
    syncRes.findings.length,
    0,
    `Unexpected Python findings:\n${formatPythonFindings(syncRes.findings)}`,
  );
  assert.ok(syncRes.checkedFiles > 0, `Expected >0 .py files, got ${syncRes.checkedFiles}`);

  const asyncRes = await checkPythonAsync(REPO_ROOT);
  assert.equal(asyncRes.checkedFiles, syncRes.checkedFiles);
  assert.deepEqual(asyncRes.findings, []);
});

test("checkPythonSource catches a single snippet via stdin", (): void => {
  const hits = checkPythonSource("def f():\n    return missing_name\n", "single.py");
  assert.deepEqual(
    hits.map((f) => [f.rule, f.file, f.line]),
    [["P2", "single.py", 2]],
  );
});

test("P1, P2, and P3 catch syntax, name, and duplicate-key faults", (): void => {
  assertRuleCases(P1_CASES, "P1");
  assertRuleCases(P2_CASES, "P2");
  assertRuleCases(P3_CASES, "P3");
});

test("P4 and P5 catch always-true tuple assertions and is/is not with literals", (): void => {
  const [p4 = [], p5a = [], p5b = []] = checkPythonBatch([
    { relPath: "planted.py", source: 'assert (False, "oops")\n' },
    { relPath: "planted.py", source: "x = 1\ny = x is 1\n" },
    { relPath: "planted.py", source: 'x = "a"\ny = x is not "a"\n' },
  ]);
  assert.ok(p4.some((f) => f.rule === "P4"));
  assert.ok(p5a.some((f) => f.rule === "P5"));
  assert.ok(p5b.some((f) => f.rule === "P5"));
});

test("P1-P5 produce zero false positives on valid Python idioms", (): void => {
  const results = checkPythonBatch(
    CLEAN_CASES.map(([, source]) => ({ relPath: "clean.py", source })),
  );
  CLEAN_CASES.forEach(([label], idx) => {
    assert.deepEqual(
      results[idx],
      [],
      `${label}: unexpected findings ${JSON.stringify(results[idx])}`,
    );
  });
});

test("checkPython scans directory fixtures cleanly and checkPythonStrict enforces ruff.toml", (): void => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "check-python-"));
  try {
    mkdirSync(path.join(tmp, "pkg"), { recursive: true });
    writeFileSync(
      path.join(tmp, "pkg", "ok.py"),
      "def add(a: int, b: int) -> int:\n    return a + b\n",
    );
    const clean = checkPython(tmp);
    assert.equal(clean.checkedFiles, 1);
    assert.deepEqual(clean.findings, []);

    const strictClean = checkPythonStrict(["pkg/ok.py"], {
      root: tmp,
      configPath: path.join(REPO_ROOT, "scripts", "ci", "ruff.toml"),
    });
    assert.equal(strictClean.checkedFiles, 1);
    assert.deepEqual(strictClean.findings, []);

    writeFileSync(
      path.join(tmp, "pkg", "bad.py"),
      "import os\ndef bad(x):\n    return x == None or nope\n",
    );
    const dirty = checkPython(tmp);
    assert.equal(dirty.checkedFiles, 2);
    assert.deepEqual(
      dirty.findings.map((f) => [f.rule, f.file, f.line]),
      [["P2", "pkg/bad.py", 3]],
    );

    const strictDirty = checkPythonStrict(["pkg/bad.py"], {
      root: tmp,
      configPath: path.join(REPO_ROOT, "scripts", "ci", "ruff.toml"),
    });
    const strictRules = new Set(strictDirty.findings.map((f) => f.rule));
    assert.ok(strictRules.has("F401"), JSON.stringify(strictDirty.findings));
    assert.ok(strictRules.has("E711"), JSON.stringify(strictDirty.findings));

    mkdirSync(path.join(tmp, "scripts", "ci"), { recursive: true });
    writeFileSync(
      path.join(tmp, "scripts", "ci", "ruff.toml"),
      readFileSync(path.join(REPO_ROOT, "scripts", "ci", "ruff.toml"), "utf8"),
    );
    const strictDefaultConfig = checkPythonStrict(["pkg/bad.py"], { root: tmp });
    const defaultRules = new Set(strictDefaultConfig.findings.map((f) => f.rule));
    assert.ok(defaultRules.has("F401"), JSON.stringify(strictDefaultConfig.findings));
    assert.ok(defaultRules.has("E711"), JSON.stringify(strictDefaultConfig.findings));
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("checkPython excludes SKIP_DIRS and artifacts/local regardless of cwd and checks extensionless batch paths", async (): Promise<void> => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "check-python-skip-"));
  try {
    const skipped = [".venv/lib", "venv/lib", "node_modules/pkg", "artifacts/local/sub", ".godot"];
    for (const rel of ["pkg", ...skipped]) {
      mkdirSync(path.join(tmp, rel), { recursive: true });
    }
    writeFileSync(path.join(tmp, "pkg", "ok.py"), "x = 1\n");
    for (const rel of skipped) {
      writeFileSync(path.join(tmp, rel, "bad.py"), "print(undef_ignored)\n");
    }
    const syncRes = checkPython(tmp);
    assert.equal(syncRes.checkedFiles, 1);
    assert.deepEqual(syncRes.findings, []);
    const asyncRes = await checkPythonAsync(tmp);
    assert.equal(asyncRes.checkedFiles, 1);
    assert.deepEqual(asyncRes.findings, []);

    const [noExt = []] = checkPythonBatch([
      { relPath: "tools/no_extension", source: "print(undef_var)\n" },
    ]);
    assert.deepEqual(
      noExt.map((f) => [f.rule, f.file, f.line]),
      [["P2", "tools/no_extension", 1]],
    );
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});
