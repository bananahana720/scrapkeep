import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  utimesSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { give, settingsOf, sweep, take } from "./import-store.mjs";

const md5 = (data) => createHash("md5").update(data).digest("hex");
const REL = "assets/a.png";
const BASE = `.godot/imported/a.png-${md5(`res://${REL}`)}`;
const sidecar = (quality = "0.7") =>
  `[remap]\n\nimporter="texture"\nuid="uid://x"\npath="res://${BASE}.ctex"\n\n[deps]\n\nsource_file="res://${REL}"\ndest_files=["res://${BASE}.ctex"]\n\n[params]\n\ncompress/lossy_quality=${quality}\n`;

function world(run) {
  const root = mkdtempSync(path.join(os.tmpdir(), "import-store-"));
  const checkout = (name, { source = "png", result, quality, settings = Boolean(result) } = {}) => {
    const at = path.join(root, name);
    mkdirSync(path.join(at, "assets"), { recursive: true });
    mkdirSync(path.join(at, ".godot/imported"), { recursive: true });
    writeFileSync(path.join(at, REL), source);
    if (settings) writeFileSync(path.join(at, `${REL}.import`), sidecar(quality));
    if (result) {
      writeFileSync(path.join(at, `${BASE}.ctex`), result);
      writeFileSync(
        path.join(at, `${BASE}.md5`),
        `source_md5="${md5(source)}"\ndest_md5="${md5(result)}"\n`,
      );
    }
    return at;
  };
  try {
    run({ checkout, shelf: path.join(root, "store") });
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
}
const read = (at, file) => readFileSync(path.join(at, file), "utf8");

test("a fresh checkout gets the result, its mark and its settings", () =>
  world(({ checkout, shelf }) => {
    assert.equal(give(checkout("one", { result: "packed" }), shelf), 1);
    const two = checkout("two");
    assert.deepEqual(take(two, shelf), { taken: 1, unknown: 0 });
    assert.equal(read(two, `${BASE}.ctex`), "packed");
    assert.equal(read(two, `${REL}.import`), sidecar());
    assert.match(read(two, `${BASE}.md5`), new RegExp(md5("png")));
    assert.equal(take(two, shelf).taken, 0, "what is there is not taken again");
  }));

test("another source or other settings take nothing", () =>
  world(({ checkout, shelf }) => {
    give(checkout("one", { result: "packed" }), shelf);
    const changed = checkout("changed", { source: "other png" });
    assert.deepEqual(take(changed, shelf), { taken: 0, unknown: 1 });
    assert.ok(!existsSync(path.join(changed, `${REL}.import`)));
    const settings = checkout("settings", { settings: true, quality: "0.9" });
    assert.deepEqual(take(settings, shelf), { taken: 0, unknown: 1 });
    assert.equal(read(settings, `${REL}.import`), sidecar("0.9"));
  }));

test("a source that moved on is brought up to date", () =>
  world(({ checkout, shelf }) => {
    give(checkout("new", { source: "v2", result: "packed v2" }), shelf);
    const old = checkout("old", { source: "v1", result: "packed v1" });
    writeFileSync(path.join(old, REL), "v2");
    const later = new Date(Date.now() + 5000);
    utimesSync(path.join(old, REL), later, later);
    assert.equal(take(old, shelf).taken, 1);
    assert.equal(read(old, `${BASE}.ctex`), "packed v2");
  }));

test("a result that is not what Godot wrote never enters the store", () =>
  world(({ checkout, shelf }) => {
    const torn = checkout("torn", { result: "packed" });
    writeFileSync(path.join(torn, `${BASE}.ctex`), "half");
    assert.equal(give(torn, shelf), 0);
    const edited = checkout("edited", { result: "packed" });
    writeFileSync(path.join(edited, REL), "edited since");
    assert.equal(give(edited, shelf), 0);
  }));

test("settings are the importer and its parameters, not the id", () => {
  assert.equal(settingsOf(sidecar()), settingsOf(sidecar().replace("uid://x", "uid://y")));
  assert.notEqual(settingsOf(sidecar()), settingsOf(sidecar("0.8")));
});

test("only results nobody used for a long time are removed", () =>
  world(({ checkout, shelf }) => {
    give(checkout("one", { result: "packed" }), shelf);
    assert.equal(sweep(shelf), 0);
    assert.equal(sweep(shelf, Date.now() + 15 * 86400e3), 1);
    assert.equal(take(checkout("two"), shelf).taken, 0);
  }));
