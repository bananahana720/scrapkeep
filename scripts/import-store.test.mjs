import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  rmSync,
  utimesSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { give, heal, pictures, settingsOf, sweep, take, unpacks } from "./import-store.mjs";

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
    assert.deepEqual(take(two, shelf), { here: 0, taken: 1, unknown: 0 });
    assert.equal(read(two, `${BASE}.ctex`), "packed");
    assert.equal(read(two, `${REL}.import`), sidecar());
    assert.match(read(two, `${BASE}.md5`), new RegExp(md5("png")));
    assert.equal(take(two, shelf).taken, 0, "what is there is not taken again");
  }));

test("another source or other settings take nothing", () =>
  world(({ checkout, shelf }) => {
    give(checkout("one", { result: "packed" }), shelf);
    const changed = checkout("changed", { source: "other png" });
    assert.deepEqual(take(changed, shelf), { here: 0, taken: 0, unknown: 1 });
    assert.ok(!existsSync(path.join(changed, `${REL}.import`)));
    const settings = checkout("settings", { settings: true, quality: "0.9" });
    assert.deepEqual(take(settings, shelf), { here: 0, taken: 0, unknown: 1 });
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

const GLB = "assets/m.glb";
const GLB_BASE = `.godot/imported/m.glb-${md5(`res://${GLB}`)}`;
const OAK = "picture of oak";
const glbSettings = (handling = 1) =>
  `[remap]\n\nimporter="scene"\nimporter_version=1\npath="res://${GLB_BASE}.scn"\n\n[deps]\n\nsource_file="res://${GLB}"\ndest_files=["res://${GLB_BASE}.scn"]\n\n[params]\n\ngltf/embedded_image_handling=${handling}\n`;

function glb(picture) {
  const json = JSON.stringify({
    images: [{ name: "oak", mimeType: "image/png", bufferView: 0 }],
    bufferViews: [{ buffer: 0, byteOffset: 4, byteLength: picture.length }],
  });
  const head = Buffer.alloc(20);
  head.write("glTF", "latin1");
  head.writeUInt32LE(json.length, 12);
  return Buffer.concat([head, Buffer.from(json), Buffer.alloc(8), Buffer.from(`geom${picture}`)]);
}

function addModel(at, { imported = false, picture = imported } = {}) {
  writeFileSync(path.join(at, GLB), glb(OAK));
  if (picture) writeFileSync(path.join(at, "assets/m_oak.png"), OAK);
  if (!imported) return at;
  writeFileSync(path.join(at, `${GLB}.import`), glbSettings());
  writeFileSync(path.join(at, `${GLB_BASE}.scn`), "scene");
  writeFileSync(
    path.join(at, `${GLB_BASE}.md5`),
    `source_md5="${md5(glb(OAK))}"\ndest_md5="${md5("scene")}"\n`,
  );
  return at;
}

test("a model brings the pictures its import unpacked", () =>
  world(({ checkout, shelf }) => {
    assert.equal(give(addModel(checkout("one"), { imported: true }), shelf), 1);
    const two = addModel(checkout("two"));
    assert.equal(take(two, shelf).taken, 1);
    assert.equal(read(two, "assets/m_oak.png"), OAK);
    assert.equal(read(two, `${GLB_BASE}.scn`), "scene");
  }));

test("a model whose pictures were deleted gets them back, one without is not shared", () =>
  world(({ checkout, shelf }) => {
    const bare = addModel(checkout("bare"), { imported: true, picture: false });
    assert.equal(give(bare, shelf), 0);
    give(addModel(checkout("whole"), { imported: true }), shelf);
    assert.equal(take(bare, shelf).taken, 1);
    assert.equal(read(bare, "assets/m_oak.png"), OAK);
    assert.equal(take(bare, shelf).taken, 0);
  }));

test("a picture with other bytes leaves the model to Godot", () =>
  world(({ checkout, shelf }) => {
    give(addModel(checkout("one"), { imported: true }), shelf);
    const two = addModel(checkout("two"));
    writeFileSync(path.join(two, "assets/m_oak.png"), "an older picture");
    assert.equal(take(two, shelf).unknown, 1);
    assert.equal(read(two, "assets/m_oak.png"), "an older picture");
    assert.ok(!existsSync(path.join(two, `${GLB}.import`)));
  }));

test("only pictures inside a model, with the setting that unpacks them, count", () => {
  const inside = { json: { images: [{ bufferView: 0 }] } };
  assert.ok(unpacks(inside, null));
  assert.ok(unpacks(inside, glbSettings(1)));
  assert.ok(!unpacks(inside, glbSettings(3)));
  assert.ok(!unpacks({ json: { images: [{ uri: "a.png" }] } }, null));
});

test("a model without its pictures loses its result and keeps its settings", () =>
  world(({ checkout }) => {
    const whole = addModel(checkout("whole"), { imported: true });
    assert.deepEqual(heal(whole), []);
    assert.deepEqual(pictures(whole), ["assets/m_oak.png"]);
    rmSync(path.join(whole, "assets/m_oak.png"));
    writeFileSync(path.join(whole, "assets/m_oak.png.import"), "left behind");
    writeFileSync(path.join(whole, "assets/m_ash.png"), "a picture that is there");
    writeFileSync(path.join(whole, "assets/m_ash.png.import"), "its settings");
    assert.deepEqual(heal(whole), [GLB]);
    assert.ok(!existsSync(path.join(whole, "assets/m_oak.png.import")));
    assert.equal(read(whole, "assets/m_ash.png.import"), "its settings");
    assert.ok(!existsSync(path.join(whole, `${GLB_BASE}.scn`)));
    assert.equal(read(whole, `${GLB}.import`), glbSettings());
  }));

test("a picture that was packed smaller by hand is not missing", () =>
  world(({ checkout }) => {
    const at = addModel(checkout("one"), { imported: true });
    writeFileSync(path.join(at, "assets/m_oak.png"), "smaller");
    assert.deepEqual(heal(at), []);
  }));

const texBase = (rel) => `.godot/imported/${path.basename(rel)}-${md5(`res://${rel}`)}`;
const texSidecar = (rel) => {
  const base = texBase(rel);
  return `[remap]\n\nimporter="texture"\nuid="uid://x"\npath="res://${base}.ctex"\n\n[deps]\n\nsource_file="res://${rel}"\ndest_files=["res://${base}.ctex"]\n\n[params]\n\ncompress/lossy_quality=0.7\n`;
};
const modelSidecar = (rel, handling = 1) => {
  const base = texBase(rel);
  const params = handling === null ? "malformed_param" : `gltf/embedded_image_handling=${handling}`;
  return `[remap]\n\nimporter="scene"\nimporter_version=1\npath="res://${base}.scn"\n\n[deps]\n\nsource_file="res://${rel}"\ndest_files=["res://${base}.scn"]\n\n[params]\n\n${params}\n`;
};

function badJsonGlb() {
  const bad = Buffer.from("{{{");
  const head = Buffer.alloc(20);
  head.write("glTF", "latin1");
  head.writeUInt32LE(bad.length, 12);
  return Buffer.concat([head, bad]);
}

function writeImportedTexture(at, rel, bytes, packed) {
  const base = texBase(rel);
  mkdirSync(path.dirname(path.join(at, rel)), { recursive: true });
  writeFileSync(path.join(at, rel), bytes);
  if (!packed) return base;
  writeFileSync(path.join(at, `${rel}.import`), texSidecar(rel));
  writeFileSync(path.join(at, `${base}.ctex`), packed);
  writeFileSync(
    path.join(at, `${base}.md5`),
    `source_md5="${md5(bytes)}"\ndest_md5="${md5(packed)}"\n`,
  );
  return base;
}

function writeImportedModel(at, rel, { bytes = glb(OAK), handling = 1, imported = false } = {}) {
  const base = texBase(rel);
  mkdirSync(path.dirname(path.join(at, rel)), { recursive: true });
  writeFileSync(path.join(at, rel), bytes);
  if (!imported) return base;
  writeFileSync(path.join(at, `${rel}.import`), modelSidecar(rel, handling));
  writeFileSync(path.join(at, `${base}.scn`), `scene:${rel}`);
  writeFileSync(
    path.join(at, `${base}.md5`),
    `source_md5="${md5(bytes)}"\ndest_md5="${md5(`scene:${rel}`)}"\n`,
  );
  return base;
}

test("single take restores unpacked picture in Pass 1 and takes its own import artifacts in Pass 2", () =>
  world(({ checkout, shelf }) => {
    const one = addModel(checkout("one"), { imported: true });
    const picBase = writeImportedTexture(one, "assets/m_oak.png", OAK, "oak-ctex");
    assert.equal(give(one, shelf), 2);

    const two = addModel(checkout("two"), { imported: false, picture: false });
    assert.ok(!existsSync(path.join(two, "assets/m_oak.png")));
    assert.deepEqual(take(two, shelf), { here: 0, taken: 2, unknown: 0 });
    assert.equal(read(two, "assets/m_oak.png"), OAK);
    assert.equal(read(two, "assets/m_oak.png.import"), texSidecar("assets/m_oak.png"));
    assert.equal(read(two, `${picBase}.ctex`), "oak-ctex");
    assert.match(read(two, `${picBase}.md5`), new RegExp(md5(OAK)));
    assert.deepEqual(take(two, shelf), { here: 2, taken: 0, unknown: 0 });

    const currentModelMissingPic = addModel(checkout("bare-current"), {
      imported: true,
      picture: false,
    });
    assert.deepEqual(take(currentModelMissingPic, shelf), { here: 0, taken: 2, unknown: 0 });
    assert.equal(read(currentModelMissingPic, "assets/m_oak.png"), OAK);
    assert.equal(read(currentModelMissingPic, `${picBase}.ctex`), "oak-ctex");
    assert.equal(
      read(currentModelMissingPic, "assets/m_oak.png.import"),
      texSidecar("assets/m_oak.png"),
    );
  }));

test("root-level models, models outside assets, dot/import picture filtering, and .import dirs work", () =>
  world(({ checkout, shelf }) => {
    const one = checkout("one");
    writeImportedModel(one, "root.glb", { imported: true });
    const rootPicBase = writeImportedTexture(one, "root_oak.png", OAK, "root-ctex");
    writeImportedModel(one, "fixtures/side.glb", { imported: true });
    const sidePicBase = writeImportedTexture(one, "fixtures/side_oak.png", OAK, "side-ctex");
    const dirImpBase = writeImportedTexture(one, "dir.import/inside.png", "inside", "inside-ctex");

    assert.equal(give(one, shelf), 5);
    assert.deepEqual(pictures(one).sort(), ["fixtures/side_oak.png", "root_oak.png"]);
    assert.deepEqual(heal(one), []);

    const rootSourceDir = path.join(shelf, md5("root.glb"), md5(glb(OAK)));
    const [entryName] = readdirSync(rootSourceDir);
    const picDir = path.join(rootSourceDir, entryName, "pictures");
    writeFileSync(path.join(picDir, ".hidden.png"), "hidden");
    writeFileSync(path.join(picDir, "ghost.png.import"), "ghost");
    mkdirSync(path.join(shelf, md5(".hidden.png")), { recursive: true });
    mkdirSync(path.join(shelf, md5("ghost.png.import")), { recursive: true });

    const two = checkout("two");
    writeImportedModel(two, "root.glb", { imported: false });
    writeImportedModel(two, "fixtures/side.glb", { imported: false });
    writeImportedTexture(two, "dir.import/inside.png", "inside", null);

    assert.deepEqual(take(two, shelf), { here: 0, taken: 5, unknown: 0 });
    assert.equal(read(two, "root_oak.png"), OAK);
    assert.equal(read(two, `${rootPicBase}.ctex`), "root-ctex");
    assert.equal(read(two, "root_oak.png.import"), texSidecar("root_oak.png"));
    assert.equal(read(two, "fixtures/side_oak.png"), OAK);
    assert.equal(read(two, `${sidePicBase}.ctex`), "side-ctex");
    assert.equal(read(two, "fixtures/side_oak.png.import"), texSidecar("fixtures/side_oak.png"));
    assert.equal(read(two, `${dirImpBase}.ctex`), "inside-ctex");
    assert.equal(read(two, "dir.import/inside.png.import"), texSidecar("dir.import/inside.png"));
  }));

test("glbHead short-circuit matches unpacks for handling 0, 1, 2, missing, and malformed sidecars", () =>
  world(({ checkout, shelf }) => {
    const inside = { json: { images: [{ bufferView: 0 }] } };
    assert.ok(!unpacks(inside, modelSidecar(GLB, 0)));
    assert.ok(unpacks(inside, modelSidecar(GLB, 1)));
    assert.ok(!unpacks(inside, modelSidecar(GLB, 2)));
    assert.ok(unpacks(inside, null));
    assert.ok(unpacks(inside, modelSidecar(GLB, null)));
    assert.ok(unpacks(inside, "malformed garbage without params"));

    for (const handling of [0, 2]) {
      const ok = checkout(`valid-${handling}`);
      writeImportedModel(ok, GLB, { handling, imported: true });
      writeFileSync(path.join(ok, "assets/m_oak.png"), OAK);
      assert.deepEqual(pictures(ok), []);
      assert.deepEqual(heal(ok), []);

      const bad = checkout(`bad-${handling}`);
      writeImportedModel(bad, GLB, { bytes: badJsonGlb(), handling, imported: true });
      assert.deepEqual(pictures(bad), []);
      assert.deepEqual(heal(bad), []);
      const s = path.join(shelf, `h-${handling}`);
      assert.equal(give(bad, s), 1);
      const recv = checkout(`recv-${handling}`);
      writeImportedModel(recv, GLB, { bytes: badJsonGlb(), handling, imported: false });
      writeFileSync(path.join(recv, `${GLB}.import`), modelSidecar(GLB, handling));
      assert.deepEqual(take(recv, s), { here: 0, taken: 1, unknown: 0 });
    }

    const badOne = checkout("bad-1");
    writeImportedModel(badOne, GLB, { bytes: badJsonGlb(), handling: 1, imported: true });
    assert.throws(() => pictures(badOne), SyntaxError);
    assert.throws(() => heal(badOne), SyntaxError);
    assert.throws(() => give(badOne, path.join(shelf, "h-1")), SyntaxError);
    const sOne = path.join(shelf, "take-1");
    mkdirSync(path.join(sOne, md5(GLB)), { recursive: true });
    assert.throws(() => take(badOne, sOne), SyntaxError);

    const badMissing = checkout("bad-missing");
    writeImportedModel(badMissing, GLB, { bytes: badJsonGlb(), imported: false });
    assert.deepEqual(pictures(badMissing), []);
    assert.deepEqual(heal(badMissing), []);
    assert.equal(give(badMissing, path.join(shelf, "h-missing")), 0);
    assert.throws(() => take(badMissing, sOne), SyntaxError);

    const badMalformed = checkout("bad-malformed");
    writeImportedModel(badMalformed, GLB, { bytes: badJsonGlb(), handling: null, imported: true });
    assert.throws(() => pictures(badMalformed), SyntaxError);
    assert.throws(() => heal(badMalformed), SyntaxError);
    assert.throws(() => give(badMalformed, path.join(shelf, "h-malformed")), SyntaxError);
    assert.throws(() => take(badMalformed, sOne), SyntaxError);

    const validMalformed = checkout("valid-malformed");
    writeImportedModel(validMalformed, GLB, { handling: null, imported: true });
    writeFileSync(path.join(validMalformed, "assets/m_oak.png"), OAK);
    assert.deepEqual(pictures(validMalformed), ["assets/m_oak.png"]);
    assert.deepEqual(heal(validMalformed), []);
    const sMalformed = path.join(shelf, "valid-malformed");
    assert.equal(give(validMalformed, sMalformed), 1);
    const recvMalformed = checkout("recv-malformed");
    writeImportedModel(recvMalformed, GLB, { imported: false });
    writeFileSync(path.join(recvMalformed, `${GLB}.import`), modelSidecar(GLB, null));
    assert.deepEqual(take(recvMalformed, sMalformed), { here: 0, taken: 1, unknown: 0 });
    assert.equal(read(recvMalformed, "assets/m_oak.png"), OAK);
  }));
