import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

const script = fileURLToPath(
  new URL("../sketches/core-loop/tools/fold_registry.py", import.meta.url),
);
const row = (id) => ({ id, path: `res://assets/models/${id}.glb`, class: "chunk", ships: true });

function withFixture(fn) {
  const root = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-fold-"));
  try {
    mkdirSync(path.join(root, "assets/models"), { recursive: true });
    mkdirSync(path.join(root, "assets/registry.d"));
    const registry = path.join(root, "assets/registry.json");
    writeFileSync(
      registry,
      JSON.stringify({ assets: [row("base")], note: "preserved" }, null, 1) + "\n",
    );
    const fragment = (name, assets) =>
      writeFileSync(path.join(root, "assets/registry.d", name), JSON.stringify({ assets }));
    const model = (id) => writeFileSync(path.join(root, "assets/models", `${id}.glb`), "fixture");
    const run = () => spawnSync("python3", [script, "--root", root], { encoding: "utf8" });
    return fn({ root, registry, fragment, model, run });
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
}

test("folds all fragments in path order, preserves metadata, and is byte-idempotent", () => {
  withFixture((f) => {
    f.fragment("z.json", [row("a")]);
    f.fragment("a.json", [row("z")]);
    f.model("a");
    f.model("z");
    assert.equal(f.run().status, 0);
    const first = readFileSync(f.registry, "utf8");
    assert.deepEqual(
      JSON.parse(first).assets.map((r) => r.id),
      ["a", "base", "z"],
    );
    assert.equal(JSON.parse(first).note, "preserved");
    assert.equal(f.run().status, 0);
    assert.equal(readFileSync(f.registry, "utf8"), first);
    console.log("fold idempotence: PASS (two runs, no diff)");
  });
});

test("rejects duplicate IDs across fragments and against the base without changing output", () => {
  withFixture((f) => {
    f.model("new");
    f.model("other");
    f.fragment("a.json", [row("new")]);
    f.fragment("b.json", [{ ...row("other"), id: "new" }]);
    const before = readFileSync(f.registry, "utf8");
    const duplicate = f.run();
    assert.equal(duplicate.status, 1);
    assert.match(duplicate.stderr, /duplicate id: new/);
    assert.equal(readFileSync(f.registry, "utf8"), before);
    console.log(duplicate.stderr.trim());
    rmSync(path.join(f.root, "assets/registry.d/b.json"));
    f.fragment("a.json", [row("base")]);
    assert.match(f.run().stderr, /duplicate id: base/);
  });
});

test("path is the legacy ID and duplicate paths also fail with distinct explicit IDs", () => {
  withFixture((f) => {
    const legacy = { ...row("new") };
    delete legacy.id;
    f.model("new");
    f.fragment("a.json", [legacy]);
    assert.equal(f.run().status, 0);
    f.fragment("b.json", [legacy]);
    assert.match(f.run().stderr, /duplicate id: res:\/\/assets\/models\/new.glb/);
    f.fragment("b.json", [{ ...legacy, id: "different" }]);
    assert.match(f.run().stderr, /duplicate path:/);
  });
});

test("rejects missing GLBs, invalid documents, and paths outside assets before writing", () => {
  withFixture((f) => {
    const before = readFileSync(f.registry, "utf8");
    f.fragment("a.json", [row("missing")]);
    assert.match(f.run().stderr, /GLB does not exist:/);
    assert.equal(readFileSync(f.registry, "utf8"), before);
    f.fragment("a.json", [{ ...row("escape"), path: "res://assets/../../escape.glb" }]);
    assert.match(f.run().stderr, /escapes assets/);
    writeFileSync(path.join(f.root, "assets/registry.d/a.json"), "{}");
    assert.match(f.run().stderr, /expected an object with an assets array/);
    assert.equal(readFileSync(f.registry, "utf8"), before);
  });
});

test("updated and removed fragments replace prior generated rows", () => {
  withFixture((f) => {
    f.model("new");
    f.fragment("a.json", [row("new")]);
    assert.equal(f.run().status, 0);
    f.fragment("a.json", [{ ...row("new"), ships: false }]);
    assert.equal(f.run().status, 0);
    assert.equal(
      JSON.parse(readFileSync(f.registry)).assets.find((r) => r.id === "new").ships,
      false,
    );
    rmSync(path.join(f.root, "assets/registry.d/a.json"));
    assert.equal(f.run().status, 0);
    assert.deepEqual(JSON.parse(readFileSync(f.registry)).assets, [row("base")]);
  });
});

test("a key written into registry.json alone stops the fold instead of being lost", () => {
  withFixture((f) => {
    f.model("new");
    f.fragment("a.json", [row("new")]);
    assert.equal(f.run().status, 0);
    const list = JSON.parse(readFileSync(f.registry, "utf8"));
    list.assets.find((r) => r.id === "new").exception = { draws: 4 };
    writeFileSync(f.registry, JSON.stringify(list, null, 1) + "\n");
    const kept = readFileSync(f.registry, "utf8");
    const refused = f.run();
    assert.equal(refused.status, 1);
    assert.match(refused.stderr, /new: exception stands in registry.json only .* a.json/);
    assert.equal(readFileSync(f.registry, "utf8"), kept);
    f.fragment("a.json", [{ ...row("new"), exception: { draws: 4 } }]);
    assert.equal(f.run().status, 0);
  });
});

test("registry.json is what the fragments of this checkout say", () => {
  const checked = spawnSync("python3", [script, "--check"], { encoding: "utf8" });
  assert.equal(checked.status, 0, checked.stderr);
});

test("refuses ids and plans of an account before writing, and keeps the licence", () => {
  withFixture((f) => {
    f.model("new");
    const note = (text) => f.fragment("a.json", [{ ...row("new"), provenance: { note: text } }]);
    const before = readFileSync(f.registry, "utf8");
    for (const text of [
      "Workspace id 01234567-89ab-4cde-8f01-23456789abcd",
      "made on a paid Pro account",
      "on a paid plan",
      "one of four, 120 Studio credits",
    ]) {
      note(text);
      const told = f.run();
      assert.equal(told.status, 1, text);
      assert.match(told.stderr, /new tells of an account/);
      assert.equal(readFileSync(f.registry, "utf8"), before);
    }
    note("Made under the tool's paid terms (5.2: the outputs belong to whoever made them)");
    assert.equal(f.run().status, 0);
  });
});
