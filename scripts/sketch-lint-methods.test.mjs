import assert from "node:assert/strict";
import test from "node:test";
import { maskGdStringsAndComments } from "./sketch-lint.mjs";
import {
  askedMethods,
  definedMethods,
  definedMethodsAndSignals,
  definedSignals,
  methodFindings,
  signalFindings,
} from "./sketch-lint-methods.mjs";

const file = (rel, text) => ({ rel, path: `sketches/x/${rel}`, text });
const tables = { engine: new Set(["get_faces"]), onPurpose: {}, waiting: [] };
const findings = (files, options = {}) =>
  methodFindings(files, definedMethods(files), maskGdStringsAndComments, {
    ...tables,
    ...options,
  });

test("a has_method name with no func anywhere is named where it is asked", () => {
  const files = [
    file(
      "src/a.gd",
      'func go(o):\n\t# o.has_method("in_a_comment")\n\tif o.has_method(&"nobody"):\n\t\to.nobody()\n',
    ),
  ];
  assert.deepEqual(
    findings(files).map((item) => [item.file, item.line]),
    [["sketches/x/src/a.gd", 3]],
  );
  assert.match(findings(files)[0].message, /no func "nobody"/);
});

test("a func in any script, static or in an inner class, or an engine method, answers", () => {
  const files = [
    file(
      "src/a.gd",
      'func go(o):\n\tif o.has_method("open") and o.has_method( "shut") and o.has_method("get_faces"):\n\t\tpass\n',
    ),
    file("tests/b.gd", "static func open():\n\tpass\nclass C:\n\t@abstract func shut()\n"),
  ];
  assert.deepEqual(findings(files), []);
});

test("a waiting row covers only as many asks as it lists, and goes when they do", () => {
  const ask = '\tif o.has_method("late"):\n\t\tpass\n';
  const waiting = [["src/a.gd", "late", 1, "somebody"]];
  assert.deepEqual(findings([file("src/a.gd", ask)], { waiting }), []);
  assert.equal(findings([file("src/a.gd", ask + ask)], { waiting }).length, 2);
  assert.match(findings([file("src/a.gd", "")], { waiting })[0].message, /take the row out/);
});

test("a row asked on purpose is stale once the name is defined or nobody asks", () => {
  const onPurpose = { gone: "a test asserts that it is gone" };
  const ask = 'func t(o):\n\tassert(not o.has_method("gone"))\n';
  assert.deepEqual(findings([file("tests/a.gd", ask)], { onPurpose }), []);
  assert.match(findings([file("tests/a.gd", "")], { onPurpose })[0].message, /nothing asks/);
  assert.match(
    findings([file("tests/a.gd", `${ask}func gone():\n\tpass\n`)], { onPurpose })[0].message,
    /is defined now/,
  );
});

test("a has_signal name nobody declares is named, one made with add_user_signal is not", () => {
  const files = [
    file(
      "src/a.gd",
      'signal told(at: Vector3)\nfunc go(o):\n\to.add_user_signal("made")\n\tif o.has_signal("told") and o.has_signal(&"made"):\n\t\tpass\n\t# has_signal("in_a_comment")\n\tif o.has_signal("nobody"):\n\t\tpass\n',
    ),
  ];
  const found = (onPurpose) =>
    signalFindings(files, definedSignals(files), maskGdStringsAndComments, onPurpose);
  assert.deepEqual(
    found({}).map((item) => [item.file, item.line]),
    [["sketches/x/src/a.gd", 7]],
  );
  assert.deepEqual(found({ nobody: "a test asserts that it is gone" }), []);
  assert.match(found({ nobody: "", other: "" })[0].message, /nothing asks/);
  assert.match(found({ nobody: "", told: "" })[0].message, /is declared now/);
});

test("askedMethods honors custom caller regexes without hitting the default fast-path", () => {
  const text =
    'func go(o):\n\to.probe_custom("alpha")\n\t# o.probe_custom("ignored")\n\to.has_custom(&"beta")\n';
  assert.deepEqual(askedMethods(text, maskGdStringsAndComments, /\bprobe_custom\(/g), [
    { name: "alpha", line: 2 },
  ]);
  assert.deepEqual(askedMethods(text, maskGdStringsAndComments, /\bhas_custom\(/g), [
    { name: "beta", line: 4 },
  ]);
});

test("definedMethodsAndSignals matches definedMethods and definedSignals identically", () => {
  const files = [
    file(
      "src/a.gd",
      [
        "signal plain_sig(v)",
        '@rpc("any_peer") func rpc_fn():',
        "\tpass",
        "static func helper():",
        '\tadd_user_signal("made_one")',
        '\tadd_user_signal(&"made_two")',
        "class Inner:",
        "\t@abstract func inner_fn()",
      ].join("\n"),
    ),
    file("src/b.gd", "func crlf_fn():\r\n\tpass\r\nsignal crlf_sig\r\n"),
    file("src/c.gd", "# no definitions here\nvar x := 1\n"),
  ];
  const combined = definedMethodsAndSignals(files);
  assert.deepEqual(combined.methods, definedMethods(files));
  assert.deepEqual(combined.signals, definedSignals(files));
  assert.deepEqual([...combined.methods].sort(), ["crlf_fn", "helper", "inner_fn", "rpc_fn"]);
  assert.deepEqual([...combined.signals].sort(), ["crlf_sig", "made_one", "made_two", "plain_sig"]);
});
