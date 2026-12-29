import assert from "node:assert/strict";
import test from "node:test";
import { lintMetaSymmetry } from "./meta-symmetry-check.mjs";

test("L66 catches unwritten literal, StringName, and const meta keys read in src/", () => {
  const findings = lintMetaSymmetry({
    srcFiles: [
      {
        path: "sketches/core-loop/src/combat/a.gd",
        rel: "src/combat/a.gd",
        text: [
          'const DEAD := "dead_const_key"',
          "func f(root, node):",
          '\tvar a = root.get_meta("horde_active_typo", false)',
          '\tvar b = node.has_meta(&"never_set_sn")',
          "\tvar c = node.get_meta(DEAD)",
          '\tvar d = node.get_meta(StringName("ghost_sn"))',
          '\tvar e = node.has_meta(StringName(&"ghost_sn_amp"))',
        ].join("\n"),
      },
    ],
  });
  assert.deepEqual(
    findings.map((f) => [f.rule, f.line]),
    [
      ["L66", 3],
      ["L66", 4],
      ["L66", 5],
      ["L66", 6],
      ["L66", 7],
    ],
  );
});

test("L66 resolves cross-file consts, tools writers, resource metadata, engine keys, StringName writers, and dynamic variables cleanly", () => {
  const findings = lintMetaSymmetry({
    srcFiles: [
      {
        path: "sketches/core-loop/src/core/keys.gd",
        rel: "src/core/keys.gd",
        text: 'class_name Keys\nconst K := &"shared_key"\n',
      },
      {
        path: "sketches/core-loop/src/combat/writer.gd",
        rel: "src/combat/writer.gd",
        text: 'const KeysRef := preload("res://src/core/keys.gd")\nfunc w(n):\n\tn.set_meta(KeysRef.K, 1)\n\tn.set_meta(StringName("ok_sn"), true)\n',
      },
      {
        path: "sketches/core-loop/src/combat/reader.gd",
        rel: "src/combat/reader.gd",
        text: [
          "func r(n, dynamic_var):",
          '\tvar a = n.get_meta("shared_key")',
          '\tvar b = n.get_meta("socket_id")',
          '\tvar c = n.get_meta("tool_key")',
          '\tvar d = n.get_meta("_import_path")',
          '\tvar e = n.get_meta("_edit_group_")',
          "\tvar f = n.get_meta(dynamic_var)",
          '\tvar g = n.get_meta(StringName("ok_sn"))',
        ].join("\n"),
      },
    ],
    toolFiles: [
      {
        path: "sketches/core-loop/tools/baker.gd",
        rel: "tools/baker.gd",
        text: 'func bake(n):\n\tn.set_meta(&"tool_key", true)\n',
      },
    ],
    resourceTexts: ['[node name="Root"]\nmetadata/socket_id = "s1"\n'],
  });
  assert.deepEqual(findings, []);
});

test("L66 handles multiline get_meta/has_meta/set_meta calls with comments and space before paren", () => {
  const findings = lintMetaSymmetry({
    srcFiles: [
      {
        path: "sketches/core-loop/src/combat/writer.gd",
        rel: "src/combat/writer.gd",
        text: ["func w(n):", "\tn.set_meta(", '\t\t"written_multiline",', "\t\ttrue", "\t)"].join(
          "\n",
        ),
      },
      {
        path: "sketches/core-loop/src/combat/reader.gd",
        rel: "src/combat/reader.gd",
        text: [
          "func r(n):",
          "\tvar ok = n.get_meta(",
          '\t\t"written_multiline"',
          "\t)",
          "\tvar bad1 = n.get_meta(",
          '\t\t"ghost_multiline"',
          "\t)",
          "\tvar bad2 = n.has_meta(",
          "\t\t# comment",
          '\t\t"ghost_commented"',
          "\t)",
          '\tvar bad3 = n.get_meta ("ghost_spaced")',
        ].join("\n"),
      },
    ],
  });
  assert.deepEqual(
    findings.map((f) => [f.rule, f.line]),
    [
      ["L66", 5],
      ["L66", 8],
      ["L66", 12],
    ],
  );
});
