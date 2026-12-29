import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import {
  checkPython,
  checkPythonBatch,
  checkPythonSource,
  formatPythonFindings,
} from "./check-python.mjs";
import { REPO_ROOT } from "./lib/cli.mjs";

test("live repository passes checkPython (P1-P5) with zero findings", () => {
  const { findings, checkedFiles } = checkPython(REPO_ROOT);
  assert.equal(
    findings.length,
    0,
    `Unexpected Python findings:\n${formatPythonFindings(findings)}`,
  );
  assert.ok(checkedFiles >= 800, `Expected >=800 .py files, got ${checkedFiles}`);
});

test("checkPythonSource catches a single snippet via stdin", () => {
  const hits = checkPythonSource("def f():\n    return missing_name\n", "single.py");
  assert.deepEqual(
    hits.map((f) => [f.rule, f.file, f.line]),
    [["P2", "single.py", 2]],
  );
});

test("P1 catches syntax, indentation, control-flow, and duplicate-parameter errors", () => {
  const cases = [
    ["syntax", "def broken(:\n    pass\n"],
    ["indent", "def f():\n    x = 1\n  y = 2\n"],
    ["return outside function", "return 1\n"],
    ["break outside loop", "break\n"],
    ["continue outside loop", "continue\n"],
    ["duplicate param", "def f(a, a):\n    return a\n"],
  ];
  const results = checkPythonBatch(cases.map(([, source]) => ({ relPath: "planted.py", source })));
  cases.forEach(([label], idx) => {
    const hits = results[idx];
    assert.ok(
      hits.some((f) => f.rule === "P1"),
      `${label}: expected P1 finding, got ${JSON.stringify(hits)}`,
    );
  });
});

test("P2 catches undefined names and local use-before-assignment (including skyislands and body patterns)", () => {
  const cases = [
    ["undefined global", "def f():\n    return missing_var + 1\n"],
    ["undefined module name", "x = not_defined + 1\n"],
    ["module forward use-before-def", "x = later + 1\nlater = 2\n"],
    ["undefined in class body", "class C:\n    val = missing_cls_var\n"],
    [
      "class body local used in method",
      "class C:\n    k = 1\n    def m(self):\n        return k\n",
    ],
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
  const results = checkPythonBatch(cases.map(([, source]) => ({ relPath: "planted.py", source })));
  cases.forEach(([label], idx) => {
    const hits = results[idx];
    assert.ok(
      hits.some((f) => f.rule === "P2"),
      `${label}: expected P2 finding, got ${JSON.stringify(hits)}`,
    );
  });
});

test("P3 catches duplicate literal dict keys across string, int, bool/int, tuple, and **unpack keys", () => {
  const cases = [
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
  const results = checkPythonBatch(cases.map(([, source]) => ({ relPath: "planted.py", source })));
  cases.forEach(([label], idx) => {
    const hits = results[idx];
    assert.ok(
      hits.some((f) => f.rule === "P3"),
      `${label}: expected P3 finding, got ${JSON.stringify(hits)}`,
    );
  });
});

test("P4 and P5 catch always-true tuple assertions and is/is not with literals", () => {
  const [p4, p5a, p5b] = checkPythonBatch([
    { relPath: "planted.py", source: 'assert (False, "oops")\n' },
    { relPath: "planted.py", source: "x = 1\ny = x is 1\n" },
    { relPath: "planted.py", source: 'x = "a"\ny = x is not "a"\n' },
  ]);
  assert.ok(p4.some((f) => f.rule === "P4"));
  assert.ok(p5a.some((f) => f.rule === "P5"));
  assert.ok(p5b.some((f) => f.rule === "P5"));
});

test("P1-P5 produce zero false positives on valid Python idioms", () => {
  const cleanCases = [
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
    [
      "del in returning branch (valid CFG)",
      "def f(flag):\n    x = 1\n    if flag:\n        del x\n        return 0\n    return x\n",
    ],
    [
      "del closure var in returning branch (valid CFG)",
      "def outer(flag):\n    x = 1\n    def inner():\n        return x\n    if flag:\n        del x\n        return 0\n    return x\n",
    ],
    ["shadowed print with right shift", "def f(print):\n    return print >> 1\n"],
    ["empty tuple if test", "if ():\n    pass\n"],
    [
      "PEP 563 Literal and Annotated strings",
      'from __future__ import annotations\nfrom typing import Annotated, Literal\nx: Literal["not_a_symbol", "a + b"] = "not_a_symbol"\ny: Annotated[int, "doc string"] = 1\n',
    ],
    [
      "PEP 563 self-referencing class annotation",
      "from __future__ import annotations\nclass Node:\n    parent: Node | None = None\n    def clone(self) -> Node:\n        return self\n",
    ],
    ["valid __all__ exports", 'present = 1\n__all__ = ["present"]\n'],
  ];
  const results = checkPythonBatch(
    cleanCases.map(([, source]) => ({ relPath: "clean.py", source })),
  );
  cleanCases.forEach(([label], idx) => {
    assert.deepEqual(
      results[idx],
      [],
      `${label}: unexpected findings ${JSON.stringify(results[idx])}`,
    );
  });
});

test("stdlib python-check catches F633, F634, F722, F822, string forward-ref F821, and PEP 563 F821 across funcs/classes/module", () => {
  const cases = [
    ["F633 print >>", "P4", 'import sys\nprint >> sys.stderr, "err"\n'],
    ["F634 if non-empty tuple", "P4", "if (1, 2):\n    pass\n"],
    ["F722 bad forward annotation syntax", "P1", 'def f(x: "int +") -> None:\n    pass\n'],
    [
      "F822 undefined name in __all__",
      "P2",
      'present = 1\n__all__ = ["present", "missing_export"]\n',
    ],
    [
      "F822 undefined name appended to __all__",
      "P2",
      'present = 1\n__all__ = ["present"]\n__all__ += ["missing_export"]\n',
    ],
    ["F821 string forward annotation", "P2", 'def f(a: "MissingStrType"):\n    return a\n'],
    [
      "F821 string forward annotation inside generic",
      "P2",
      'def f(a: list["MissingSubType"]):\n    return a\n',
    ],
    [
      "F821 PEP 563 func param and return",
      "P2",
      "from __future__ import annotations\ndef f(x: MissingParam) -> MissingReturn:\n    return x\n",
    ],
    [
      "F821 PEP 563 class body annotation",
      "P2",
      "from __future__ import annotations\nclass C:\n    field: MissingClassField\n",
    ],
    [
      "F821 PEP 563 module annotation",
      "P2",
      "from __future__ import annotations\nx: MissingModType = 1\n",
    ],
  ];
  const results = checkPythonBatch(
    cases.map(([, , source]) => ({ relPath: "planted.py", source })),
  );
  cases.forEach(([label, expectedRule], idx) => {
    const hits = results[idx];
    assert.ok(
      hits.some((f) => f.rule === expectedRule),
      `${label}: expected ${expectedRule}, got ${JSON.stringify(hits)}`,
    );
  });
  const pep563FnHits = results[7];
  assert.equal(
    pep563FnHits.length,
    2,
    `expected both param and return findings, got ${JSON.stringify(pep563FnHits)}`,
  );
});

test("checkPython scans directory fixtures cleanly and flags faults across auto and stdlib backends", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "check-python-"));
  try {
    mkdirSync(path.join(tmp, "pkg"), { recursive: true });
    writeFileSync(path.join(tmp, "pkg", "ok.py"), "def add(a, b):\n    return a + b\n");
    for (const backend of ["auto", "stdlib"]) {
      const clean = checkPython(tmp, { backend });
      assert.equal(clean.checkedFiles, 1, backend);
      assert.deepEqual(clean.findings, [], backend);
    }

    writeFileSync(
      path.join(tmp, "pkg", "bad.py"),
      "from __future__ import annotations\ndef bad(x: MissingType) -> None:\n    return nope\n",
    );
    for (const backend of ["auto", "stdlib"]) {
      const dirty = checkPython(tmp, { backend });
      assert.equal(dirty.checkedFiles, 2, backend);
      assert.deepEqual(
        dirty.findings.map((f) => [f.rule, f.file, f.line]),
        [
          ["P2", "pkg/bad.py", 2],
          ["P2", "pkg/bad.py", 3],
        ],
        backend,
      );
    }
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});
