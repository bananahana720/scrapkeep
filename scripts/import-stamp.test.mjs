import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  statSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { pathToFileURL } from "node:url";
import {
  MAX_INCREMENTAL_IMPORTS,
  checkImportStamp,
  ciImport,
  computeImportDigest,
  extractGdImportHeaders,
  fetchStampCommit,
  hasValidUidCache,
  importSketch,
  isCleanImportPass,
  isNonGodotDigestFile,
  restoreSidecarImports,
  sidecarsPath,
  sketchState,
  stampPath,
  unreferencedImports,
  writeImportStamp,
} from "./import-stamp.mjs";
import { walkFiles } from "./lib/fs-walk.mjs";

function repo() {
  const dir = mkdtempSync(path.join(os.tmpdir(), "import-stamp-"));
  const git = (...args) =>
    execFileSync("git", ["-C", dir, "-c", "user.name=t", "-c", "user.email=t@t", ...args], {
      stdio: "ignore",
    });
  mkdirSync(path.join(dir, "sk"), { recursive: true });
  writeFileSync(path.join(dir, "sk", "a.gd"), "1\n");
  writeFileSync(path.join(dir, ".gitignore"), ".godot/\n");
  git("init", "-q");
  git("add", ".");
  git("commit", "-qm", "one");
  const commit = (file, text) => {
    mkdirSync(path.dirname(path.join(dir, file)), { recursive: true });
    writeFileSync(path.join(dir, file), text);
    git("add", ".");
    git("commit", "-qm", file);
  };
  return { dir, commit };
}

test("a .godot never imported, or imported with no stamp, is refused", () => {
  const { dir } = repo();
  assert.equal(checkImportStamp(dir, "sk").ok, false);
  mkdirSync(path.join(dir, "sk", ".godot"));
  assert.match(checkImportStamp(dir, "sk").reason, /no import stamp/);
  rmSync(dir, { recursive: true });
});

test("the stamp holds across commits outside the sketch and breaks on a sketch change", () => {
  const { dir, commit } = repo();
  writeImportStamp(dir, "sk");
  assert.equal(checkImportStamp(dir, "sk").ok, true);
  commit("docs/x.md", "doc\n");
  assert.equal(checkImportStamp(dir, "sk").ok, true);
  commit("sk/b.gd", "2\n");
  const result = checkImportStamp(dir, "sk");
  assert.equal(result.ok, false);
  assert.match(result.reason, /imported at commit/);
  writeImportStamp(dir, "sk");
  assert.equal(checkImportStamp(dir, "sk").ok, true);
  rmSync(dir, { recursive: true });
});

test("uncommitted sketch edits refuse, at the import or after it", () => {
  const { dir, commit } = repo();
  try {
    writeImportStamp(dir, "sk");
    writeFileSync(path.join(dir, "sk", "a.gd"), "edited\n");
    assert.match(checkImportStamp(dir, "sk").reason, /uncommitted edits/);
    writeImportStamp(dir, "sk");
    commit("sk/a.gd", "edited\n");
    assert.match(checkImportStamp(dir, "sk").reason, /imported with uncommitted/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("untracked Godot project and asset files invalidate the stamp while temp output files do not", () => {
  const { dir } = repo();
  try {
    writeImportStamp(dir, "sk");
    assert.equal(checkImportStamp(dir, "sk").ok, true);
    writeFileSync(path.join(dir, "sk", "run.log"), "ok\n");
    writeFileSync(path.join(dir, "sk", "bots.ndjson"), "{}\n");
    writeFileSync(path.join(dir, "sk", "notes.txt"), "note\n");
    assert.equal(checkImportStamp(dir, "sk").ok, true);
    for (const file of [
      "new_script.gd",
      "scene.tscn",
      "mat.tres",
      "mesh.glb",
      "tex.png",
      "sfx.ogg",
      "hit.wav",
      "font.ttf",
      "disp.otf",
      "fx.gdshader",
      "data.json",
      "cache.bin",
      "tex.png.import",
      "a.gd.uid",
      "project.godot",
    ]) {
      const full = path.join(dir, "sk", file);
      writeFileSync(full, "x\n");
      const res = checkImportStamp(dir, "sk");
      assert.equal(res.ok, false, `untracked ${file} must invalidate stamp`);
      assert.match(res.reason, /uncommitted edits/);
      rmSync(full);
    }
    assert.equal(checkImportStamp(dir, "sk").ok, true);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("Godot binary identity mismatch invalidates the stamp while legacy stamps stay compatible", () => {
  const { dir } = repo();
  try {
    writeImportStamp(dir, "sk", { godot: "Godot_v4.7.2:100" });
    assert.equal(checkImportStamp(dir, "sk", { godot: "Godot_v4.7.2:100" }).ok, true);
    const diff = checkImportStamp(dir, "sk", { godot: "Godot_v4.7.3:200" });
    assert.equal(diff.ok, false);
    assert.match(diff.reason, /imported with Godot Godot_v4\.7\.2:100/);
    writeImportStamp(dir, "sk", { godot: null });
    assert.equal(checkImportStamp(dir, "sk", { godot: "Godot_v4.7.2:100" }).ok, true);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("importSketch skips pass 2 when pass 1 is clean with a valid uid_cache.bin", () => {
  const { dir } = repo();
  try {
    mkdirSync(path.join(dir, "sk", ".godot"), { recursive: true });
    writeFileSync(path.join(dir, "sk", ".godot", "uid_cache.bin"), "uid-data");
    assert.equal(hasValidUidCache(dir, "sk"), true);
    const calls = [];
    const result = importSketch(dir, "sk", {
      runPass: (_root, _sketch, pass) => {
        calls.push(pass);
        return { status: 0, signal: null, stdout: "Godot Engine v4.7.2\n", stderr: "" };
      },
    });
    assert.deepEqual(calls, [1]);
    assert.deepEqual(result, { passes: 1, skippedSecond: true });
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("importSketch runs pass 2 when --double is requested or pass 1 has errors, warnings, or missing uid cache", () => {
  const { dir } = repo();
  try {
    mkdirSync(path.join(dir, "sk", ".godot"), { recursive: true });
    const uidCalls = [];
    const rMissing = importSketch(dir, "sk", {
      runPass: (_root, _sketch, pass) => {
        uidCalls.push(pass);
        if (pass === 2) writeFileSync(path.join(dir, "sk", ".godot", "uid_cache.bin"), "ok");
        return { status: 0, signal: null, stdout: "", stderr: "" };
      },
    });
    assert.deepEqual(uidCalls, [1, 2]);
    assert.deepEqual(rMissing, { passes: 2, skippedSecond: false });

    const doubleCalls = [];
    const rDouble = importSketch(dir, "sk", {
      doublePass: true,
      runPass: (_root, _sketch, pass) => {
        doubleCalls.push(pass);
        return { status: 0, signal: null, stdout: "", stderr: "" };
      },
    });
    assert.deepEqual(doubleCalls, [1, 2]);
    assert.deepEqual(rDouble, { passes: 2, skippedSecond: false });

    for (const bad of [
      { status: 0, stdout: "SCRIPT ERROR: could not preload\n", stderr: "" },
      { status: 0, stdout: "", stderr: "WARNING: Failed to import font.ttf\n" },
      { status: null, signal: "SIGSEGV", stdout: "", stderr: "" },
    ]) {
      const fallbackCalls = [];
      const res = importSketch(dir, "sk", {
        runPass: (_root, _sketch, pass) => {
          fallbackCalls.push(pass);
          return pass === 1 ? bad : { status: 0, signal: null, stdout: "", stderr: "" };
        },
      });
      assert.deepEqual(fallbackCalls, [1, 2]);
      assert.equal(res.passes, 2);
    }

    assert.throws(
      () =>
        importSketch(dir, "sk", {
          runPass: () => ({ status: 0, signal: null, stdout: "SCRIPT ERROR: bad\n", stderr: "" }),
        }),
      /second import was not clean/,
    );
    assert.equal(isCleanImportPass({ status: 0, output: "ok", uidCacheValid: false }), false);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("importDigest preserves a valid stamp across pure GDScript body edits and busts on headers, paths, assets, or missing uid_cache", () => {
  const { dir, commit } = repo();
  try {
    commit("sk/a.gd", "extends RefCounted\nclass_name Alpha\nfunc f() -> int:\n\treturn 1\n");
    commit("sk/a.gd.uid", "uid://alpha1\n");
    commit("sk/project.godot", "[application]\n");
    mkdirSync(path.join(dir, "sk", ".godot"), { recursive: true });
    writeFileSync(path.join(dir, "sk", ".godot", "uid_cache.bin"), "uid-cache");
    writeImportStamp(dir, "sk");

    const before = computeImportDigest(dir, "sk");
    assert.equal(typeof before, "string");
    assert.equal(before.length, 64);

    commit("sk/a.gd", "extends RefCounted\nclass_name Alpha\nfunc f() -> int:\n\treturn 42\n");
    assert.equal(computeImportDigest(dir, "sk"), before);
    assert.equal(checkImportStamp(dir, "sk").ok, true);

    rmSync(path.join(dir, "sk", ".godot", "uid_cache.bin"));
    assert.equal(checkImportStamp(dir, "sk").ok, false);
    writeFileSync(path.join(dir, "sk", ".godot", "uid_cache.bin"), "uid-cache");
    assert.equal(checkImportStamp(dir, "sk").ok, true);

    for (const [label, file, content] of [
      [
        "class_name",
        "sk/a.gd",
        "extends RefCounted\nclass_name Beta\nfunc f() -> int:\n\treturn 42\n",
      ],
      ["extends", "sk/a.gd", "extends Node\nclass_name Beta\nfunc f() -> int:\n\treturn 42\n"],
      ["@tool", "sk/a.gd", "@tool\nextends Node\nclass_name Beta\nfunc f() -> int:\n\treturn 42\n"],
      [
        "@abstract",
        "sk/a.gd",
        "@tool\n@abstract\nextends Node\nclass_name Beta\nfunc f() -> int:\n\treturn 42\n",
      ],
      [
        "@icon",
        "sk/a.gd",
        '@tool\n@abstract\n@icon("res://a.svg")\nextends Node\nclass_name Beta\nfunc f() -> int:\n\treturn 42\n',
      ],
      ["uid", "sk/a.gd.uid", "uid://alpha2\n"],
      ["project.godot", "sk/project.godot", '[application]\nconfig/name="x"\n'],
      ["new script", "sk/c.gd", "extends RefCounted\n"],
    ]) {
      commit(file, content);
      const res = checkImportStamp(dir, "sk");
      assert.equal(res.ok, false, `${label} edit must invalidate stamp`);
      writeImportStamp(dir, "sk");
      assert.equal(checkImportStamp(dir, "sk").ok, true);
    }

    const legacy = JSON.parse(
      `{"tree":"deadbeef","head":"deadbeef","dirty":false,"at":"2026-01-01T00:00:00.000Z"}`,
    );
    writeFileSync(stampPath(dir, "sk"), JSON.stringify(legacy));
    assert.equal(checkImportStamp(dir, "sk").ok, false);

    assert.equal(
      extractGdImportHeaders(
        '@icon(\n  "res://x.svg"\n)\nextends Node\nclass_name X\nvar y := 1\n',
      ),
      '@icon( "res://x.svg" )\nextends Node\nclass_name X',
    );
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("sidecar .import manifest captures gitignored sidecars, restores missing ones without overwriting tracked files, and fails closed", () => {
  const { dir, commit } = repo();
  try {
    commit("sk/.gitignore", ".godot/\n*.import\n!assets/tracked.glb.import\n");
    commit("sk/assets/ignored.glb", "glb-bytes");
    commit("sk/assets/tracked.glb", "glb-bytes-2");
    commit("sk/assets/tracked.glb.import", "[remap]\ntracked=1\n");
    writeFileSync(path.join(dir, "sk", "assets", "ignored.glb.import"), "[remap]\nignored=1\n");
    writeFileSync(path.join(dir, "sk", "assets", "orphan.jpg.import"), "[remap]\norphan=1\n");
    mkdirSync(path.join(dir, "sk", ".godot"), { recursive: true });
    writeFileSync(path.join(dir, "sk", ".godot", "uid_cache.bin"), "uid-cache");

    writeImportStamp(dir, "sk");
    const manifest = JSON.parse(readFileSync(sidecarsPath(dir, "sk"), "utf8"));
    assert.deepEqual(Object.keys(manifest.files), ["assets/ignored.glb.import"]);
    assert.equal(checkImportStamp(dir, "sk").ok, true);

    commit("sk/a.gd", "2\n");
    rmSync(path.join(dir, "sk", "assets", "ignored.glb.import"));
    assert.equal(checkImportStamp(dir, "sk").ok, false);

    const restored = checkImportStamp(dir, "sk", { restoreSidecars: true });
    assert.equal(restored.ok, true);
    assert.equal(restored.restoredSidecars, 1);
    assert.equal(
      readFileSync(path.join(dir, "sk", "assets", "ignored.glb.import"), "utf8"),
      "[remap]\nignored=1\n",
    );
    assert.equal(
      readFileSync(path.join(dir, "sk", "assets", "tracked.glb.import"), "utf8"),
      "[remap]\ntracked=1\n",
    );

    const legacyStamp = JSON.parse(readFileSync(stampPath(dir, "sk"), "utf8"));
    delete legacyStamp.sidecarCount;
    writeFileSync(stampPath(dir, "sk"), JSON.stringify(legacyStamp));
    assert.equal(checkImportStamp(dir, "sk", { restoreSidecars: true }).ok, false);

    writeImportStamp(dir, "sk");
    writeFileSync(
      sidecarsPath(dir, "sk"),
      JSON.stringify({ version: 1, files: { "../escape.import": "bad" } }),
    );
    assert.equal(checkImportStamp(dir, "sk", { restoreSidecars: true }).ok, false);
    assert.equal(existsSync(path.join(dir, "escape.import")), false);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

const md5 = (data) => createHash("md5").update(data).digest("hex");
const seconds = (file) => (existsSync(file) ? Math.floor(statSync(file).mtimeMs / 1000) : 0);
const assetPath = (dir, name) => path.join(dir, "sk", "assets", name);
const sidecarPath = (dir, name) => assetPath(dir, `${name}.import`);
const readJson = (file) => JSON.parse(readFileSync(file, "utf8"));
const editJson = (file, edit) => writeFileSync(file, JSON.stringify(edit(readJson(file))));

// quirk: Godot 4.7.2 EditorFileSystem trusts equal mtimes unread and md5-tests any other file.
function fakeGodot(dir) {
  const sketch = path.join(dir, "sk");
  const imported = [];
  const runPass = () => {
    const outDir = path.join(sketch, ".godot", "imported");
    const recordFile = path.join(sketch, ".godot", "filesystem_cache.json");
    mkdirSync(outDir, { recursive: true });
    const old = existsSync(recordFile) ? readJson(recordFile) : {};
    const record = {};
    const assets = walkFiles(path.join(sketch, "assets"), { extensions: new Set([".glb"]) });
    for (const { rel, full } of assets) {
      const sidecar = `${full}.import`;
      const base = `${path.basename(rel)}-${md5(`res://assets/${rel}`)}`;
      const out = path.join(outDir, `${base}.scn`);
      const sums = path.join(outDir, `${base}.md5`);
      const text = existsSync(sidecar) ? readFileSync(sidecar, "utf8") : "";
      const source = readFileSync(full, "utf8");
      const known = old[rel];
      const trusted =
        known?.source === seconds(full) && known.sidecar === seconds(sidecar) && existsSync(out);
      const upToDate =
        text &&
        (known?.md5 ?? md5(text)) === md5(text) &&
        (text.includes("valid=false") ||
          (existsSync(out) &&
            existsSync(sums) &&
            readFileSync(sums, "utf8") === `source_md5="${md5(source)}"\n`));
      if (!trusted && !upToDate) {
        imported.push(rel);
        const broken = source === "broken";
        const deps = broken ? "" : `dest_files=["res://.godot/imported/${base}.scn"]\n`;
        writeFileSync(
          sidecar,
          `[remap]\n\nimporter="scene"\n${broken ? "valid=false\n" : ""}\n[deps]\n\n${deps}`,
        );
        writeFileSync(sums, `source_md5="${md5(source)}"\n`);
        if (!broken) writeFileSync(out, `scene of ${source}`);
      }
      record[rel] = {
        source: seconds(full),
        sidecar: seconds(sidecar),
        md5: md5(readFileSync(sidecar, "utf8")),
      };
    }
    writeFileSync(recordFile, JSON.stringify(record));
    writeFileSync(path.join(sketch, ".godot", "uid_cache.bin"), "uid");
    return { status: 0, signal: null, stdout: "", stderr: "" };
  };
  return { imported, runPass };
}

function importedRepo(assets = { "a.glb": "a1", "b.glb": "b1", "gone.glb": "g1" }) {
  const { dir, commit } = repo();
  commit("sk/.gitignore", ".godot/\n*.import\n!assets/tracked.glb.import\n");
  commit("sk/project.godot", "config_version=5\n");
  for (const [name, text] of Object.entries(assets)) commit(`sk/assets/${name}`, text);
  const run = (options = {}) => {
    const godot = fakeGodot(dir);
    const lines = [];
    const result = ciImport(dir, "sk", {
      godot: null,
      log: (line) => lines.push(line),
      runPass: godot.runPass,
      ...options,
    });
    return { ...result, imported: godot.imported, log: lines.join("\n") };
  };
  run();
  return { dir, commit, run };
}

function dropIgnoredSidecars(dir) {
  execFileSync("git", ["-C", dir, "clean", "-fdXq", "-e", "!.godot/", "--", "sk/assets"]);
}

const outputs = (dir) =>
  Object.fromEntries(
    walkFiles(path.join(dir, "sk"))
      .filter(({ rel }) => rel.startsWith(".godot/imported/") || rel.endsWith(".import"))
      .map(({ rel, full }) => [rel, readFileSync(full, "utf8")]),
  );

test("ci-import from a restored cache imports only changed assets and ends with the files of a clean import", () => {
  const { dir, commit, run } = importedRepo({
    "a.glb": "a1",
    "b.glb": "b1",
    "gone.glb": "g1",
    "ü.glb": "u1",
  });
  try {
    dropIgnoredSidecars(dir);
    assert.deepEqual(run({ seedsCache: true }).imported, []);

    commit("sk/assets/a.glb", "a2");
    commit("sk/assets/ü.glb", "u2");
    commit("sk/assets/new.glb", "n1");
    rmSync(assetPath(dir, "gone.glb"));
    commit("sk/a.gd", "extends Node\n");
    dropIgnoredSidecars(dir);
    assert.equal(existsSync(sidecarPath(dir, "b.glb")), false);

    const incremental = run({ seedsCache: true });
    assert.equal(incremental.clean, false);
    assert.deepEqual(incremental.imported.sort(), ["a.glb", "new.glb", "ü.glb"]);
    assert.match(incremental.log, /restored 3 sidecar/);
    assert.match(incremental.log, /pruned 2 files/);
    for (const part of ["fetch stamp commit", "restore sidecars", "Godot pass 1", "prune"])
      assert.match(incremental.log, new RegExp(`import timing: ${part} \\d+\\.\\d s`));
    assert.equal(checkImportStamp(dir, "sk", { godot: null }).ok, true);

    const fromCache = outputs(dir);
    rmSync(path.join(dir, "sk", ".godot"), { recursive: true });
    assert.equal(run().clean, true);
    assert.deepEqual(fromCache, outputs(dir));
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("contents that move between asset names are imported again although the cache key matched", () => {
  const { dir, commit, run } = importedRepo({ "t1.glb": "one", "t2.glb": "two" });
  try {
    dropIgnoredSidecars(dir);
    run({ seedsCache: true });
    commit("sk/assets/t3.glb", "two");
    commit("sk/assets/t2.glb", "one");
    rmSync(assetPath(dir, "t1.glb"));
    commit("sk/a.gd", "extends Node\n");
    dropIgnoredSidecars(dir);
    assert.deepEqual(run({ cacheHit: true }).imported.sort(), ["t2.glb", "t3.glb"]);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("an asset whose last import failed is imported again once its source is fixed", () => {
  const { dir, commit, run } = importedRepo({ "a.glb": "broken" });
  try {
    assert.match(readFileSync(sidecarPath(dir, "a.glb"), "utf8"), /valid=false/);
    commit("sk/assets/a.glb", "fixed");
    dropIgnoredSidecars(dir);
    assert.deepEqual(run({ seedsCache: true }).imported, ["a.glb"]);
    assert.doesNotMatch(readFileSync(sidecarPath(dir, "a.glb"), "utf8"), /valid=false/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a cache that seeds others is imported clean after 20 incremental imports, a project change or damage; a pull request is not", () => {
  const { dir, commit, run } = importedRepo();
  const count = () => readJson(stampPath(dir, "sk")).incrementalImports;
  try {
    assert.equal(count(), 0);
    editJson(stampPath(dir, "sk"), (stamp) => ({
      ...stamp,
      incrementalImports: undefined,
    }));
    assert.equal(run({ seedsCache: true }).clean, false);
    assert.equal(count(), 1);

    const at = (incrementalImports) =>
      editJson(stampPath(dir, "sk"), (stamp) => ({ ...stamp, incrementalImports }));
    at(MAX_INCREMENTAL_IMPORTS - 1);
    assert.equal(run({ seedsCache: true }).clean, false);
    assert.equal(count(), MAX_INCREMENTAL_IMPORTS);
    assert.equal(run().clean, false);
    at(MAX_INCREMENTAL_IMPORTS);
    const capped = run({ seedsCache: true });
    assert.match(capped.reason, /20 incremental imports in a row/);
    assert.equal(count(), 0);
    assert.deepEqual(capped.imported.sort(), ["a.glb", "b.glb", "gone.glb"]);

    for (const [damage, reason] of [
      [() => commit("sk/project.godot", "config_version=6\n"), /project\.godot changed/],
      [() => writeFileSync(sidecarsPath(dir, "sk"), "{"), /not readable JSON/],
      [() => writeFileSync(stampPath(dir, "sk"), "{"), /no readable import stamp/],
      [() => rmSync(path.join(dir, "sk", ".godot"), { recursive: true }), /no \.godot folder/],
    ]) {
      damage();
      const seeded = run({ seedsCache: true });
      assert.equal(seeded.clean, true);
      assert.match(seeded.reason, reason);
      assert.equal(run({ seedsCache: true }).clean, false);
    }

    writeFileSync(sidecarsPath(dir, "sk"), "{");
    dropIgnoredSidecars(dir);
    const pullRequest = run();
    assert.equal(pullRequest.clean, false);
    assert.equal(pullRequest.imported.length, 3);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a failed incremental import falls back to a clean one that ignores the sidecars it left", () => {
  const { dir, run } = importedRepo();
  try {
    const godot = fakeGodot(dir);
    let passes = 0;
    const result = run({
      runPass: () => {
        if (++passes > 2) return godot.runPass();
        writeFileSync(sidecarPath(dir, "a.glb"), '[remap]\n\nimporter="scene"\nvalid=false\n');
        return { status: 1, stdout: "", stderr: "" };
      },
    });
    assert.equal(result.clean, true);
    assert.match(result.reason, /incremental import failed/);
    assert.deepEqual(godot.imported.sort(), ["a.glb", "b.glb", "gone.glb"]);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("restore-sidecars writes only missing sidecars of present sources and refuses a cache it cannot vouch for", () => {
  const { dir, commit } = importedRepo();
  const restore = (options) => restoreSidecarImports(dir, "sk", { godot: null, ...options });
  try {
    commit("sk/assets/tracked.glb", "t1");
    commit("sk/assets/tracked.glb.import", "[remap]\ntracked=1\n");
    editJson(sidecarsPath(dir, "sk"), ({ files }) => ({
      version: 1,
      files: { ...files, "assets/tracked.glb.import": "[remap]\nstale=1\n" },
    }));
    editJson(stampPath(dir, "sk"), ({ sidecarCount, ...stamp }) => ({
      ...stamp,
      sidecarCount: sidecarCount + 1,
    }));
    dropIgnoredSidecars(dir);
    writeFileSync(sidecarPath(dir, "b.glb"), "local");
    rmSync(assetPath(dir, "gone.glb"));
    rmSync(sidecarPath(dir, "tracked.glb"));
    assert.deepEqual(restore(), { ok: true, restored: 1, reason: "" });
    assert.match(readFileSync(sidecarPath(dir, "a.glb"), "utf8"), /importer="scene"/);
    assert.equal(readFileSync(sidecarPath(dir, "b.glb"), "utf8"), "local");
    assert.equal(existsSync(sidecarPath(dir, "gone.glb")), false);
    assert.equal(existsSync(sidecarPath(dir, "tracked.glb")), false);

    dropIgnoredSidecars(dir);
    const goodStamp = readFileSync(stampPath(dir, "sk"), "utf8");
    const goodManifest = readFileSync(sidecarsPath(dir, "sk"), "utf8");
    const refused = (pattern, options) => {
      const result = restore(options);
      assert.equal(result.ok, false);
      assert.match(result.reason, pattern);
      assert.equal(existsSync(sidecarPath(dir, "a.glb")), false);
      writeFileSync(stampPath(dir, "sk"), goodStamp);
      writeFileSync(sidecarsPath(dir, "sk"), goodManifest);
    };
    const stampWith = (fields) =>
      editJson(stampPath(dir, "sk"), (stamp) => ({ ...stamp, ...fields }));
    for (const head of ["0".repeat(40), "--upload-pack=x", "HEAD", null]) {
      stampWith({ head });
      refused(/cannot compare project\.godot|names no clean commit/);
    }
    stampWith({ dirty: true });
    refused(/names no clean commit/);
    stampWith({ sidecarCount: 1 });
    refused(/expected 1/);
    stampWith({ godot: "Godot_v4.7.2:100" });
    refused(/imported with Godot/, { godot: "Godot_v4.7.3:200" });
    for (const rel of [
      "../escape.glb.import",
      "/tmp/x.import",
      ".godot/x.import",
      "assets/a.glb",
    ]) {
      editJson(sidecarsPath(dir, "sk"), ({ files }) => ({ files: { ...files, [rel]: "bad" } }));
      refused(/unsafe sidecar entry/);
    }
    writeFileSync(sidecarsPath(dir, "sk"), "not json");
    const cli = execFileSync(
      process.execPath,
      [path.join(import.meta.dirname, "import-stamp.mjs"), "restore-sidecars", "--sketch", "sk"],
      { cwd: dir, encoding: "utf8" },
    );
    assert.match(cli, /restored 0 sidecar .import files: .*not readable JSON/);
    refused(/not readable JSON/);

    commit("sk/project.godot", "config_version=6\n");
    refused(/project\.godot changed/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("pruning keeps every named output and prunes nothing when one .import is in doubt", () => {
  const { dir, commit } = importedRepo();
  try {
    const orphan = path.join(dir, "sk", ".godot", "imported", "old.glb-0123.scn");
    writeFileSync(orphan, "old");
    assert.deepEqual(unreferencedImports(dir, "sk"), { files: [orphan], reason: "" });

    const sidecar = readFileSync(sidecarPath(dir, "a.glb"), "utf8");
    for (const text of [
      "",
      "garbage",
      sidecar.replace("[remap]", "[remap"),
      sidecar.replace(/^importer=.*$/m, ""),
      sidecar.replace(/^dest_files=.*$/m, ""),
      sidecar.replace(/\]\n$/, "\n"),
    ]) {
      writeFileSync(sidecarPath(dir, "a.glb"), text);
      const doubtful = unreferencedImports(dir, "sk");
      assert.deepEqual(doubtful.files, []);
      assert.match(doubtful.reason, /a\.glb\.import cannot be parsed/);
    }
    writeFileSync(sidecarPath(dir, "a.glb"), '[remap]\n\nimporter="keep"\n');
    assert.equal(unreferencedImports(dir, "sk").files.length, 2);

    writeFileSync(sidecarPath(dir, "a.glb"), sidecar);
    commit("sk/assets/tracked.glb.import", sidecar);
    rmSync(sidecarPath(dir, "tracked.glb"));
    assert.match(unreferencedImports(dir, "sk").reason, /tracked .* is not on disk/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a shallow blobless clone fetches the stamped commit alone and keeps the history it has", () => {
  const { dir, commit } = importedRepo();
  const clone = path.join(dir, "clone");
  const git = (...args) => execFileSync("git", ["-C", clone, ...args], { encoding: "utf8" }).trim();
  try {
    for (const key of ["uploadpack.allowFilter", "uploadpack.allowAnySHA1InWant"])
      execFileSync("git", ["-C", dir, "config", key, "true"]);
    commit("sk/assets/a.glb", "a2");
    commit("docs/x.md", "doc\n");
    commit("docs/y.md", "doc\n");
    execFileSync(
      "git",
      ["clone", "-q", "--filter=blob:none", "--depth=2", pathToFileURL(dir).href, clone],
      { stdio: "ignore" },
    );
    mkdirSync(path.join(clone, "sk", ".godot"));
    const stamped = readJson(stampPath(dir, "sk"));
    writeFileSync(stampPath(clone, "sk"), JSON.stringify(stamped));
    writeFileSync(sidecarsPath(clone, "sk"), readFileSync(sidecarsPath(dir, "sk")));
    assert.match(restoreSidecarImports(clone, "sk", { godot: null }).reason, /cannot compare/);
    assert.equal(fetchStampCommit(clone, "sk"), true);
    assert.deepEqual(restoreSidecarImports(clone, "sk", { godot: null }).restored, 3);
    assert.equal(git("rev-list", "--count", stamped.head), "1");
    assert.equal(git("rev-list", "--count", "HEAD"), "2");

    const present = JSON.stringify({ ...stamped, head: git("rev-parse", "HEAD") });
    writeFileSync(stampPath(clone, "sk"), present);
    assert.equal(fetchStampCommit(clone, "sk"), true);
    assert.equal(git("rev-list", "--count", "HEAD"), "2");

    execFileSync("git", ["-C", clone, "remote", "set-url", "origin", path.join(dir, "nowhere")]);
    writeFileSync(stampPath(clone, "sk"), JSON.stringify({ ...stamped, head: "1".repeat(40) }));
    assert.equal(fetchStampCommit(clone, "sk"), false);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("checkImportStamp skips computeImportDigest on exact-tree hits and sketchState honors includeDigest", () => {
  const { dir, commit } = repo();
  try {
    commit("sk/a.gd", "extends RefCounted\nclass_name FastHit\nfunc f() -> int:\n\treturn 1\n");
    const full = sketchState(dir, "sk");
    assert.equal(typeof full.importDigest, "string");
    assert.equal(full.importDigest.length, 64);

    const fast = sketchState(dir, "sk", { includeDigest: false });
    assert.equal(fast.tree, full.tree);
    assert.equal(fast.head, full.head);
    assert.equal(fast.dirty, false);
    assert.equal(fast.importDigest, null);

    mkdirSync(path.join(dir, "sk", ".godot"), { recursive: true });
    writeImportStamp(dir, "sk", { godot: null });

    let digestCalls = 0;
    const countedDigest = (root, sketch) => {
      digestCalls++;
      return computeImportDigest(root, sketch);
    };

    assert.equal(
      checkImportStamp(dir, "sk", { godot: null, computeDigest: countedDigest }).ok,
      true,
    );
    assert.equal(digestCalls, 0);

    writeFileSync(path.join(dir, "sk", "a.gd"), "uncommitted\n");
    assert.equal(
      checkImportStamp(dir, "sk", { godot: null, computeDigest: countedDigest }).ok,
      false,
    );
    assert.equal(digestCalls, 0);

    commit("sk/a.gd", "extends RefCounted\nclass_name FastHit\nfunc f() -> int:\n\treturn 2\n");
    assert.equal(
      checkImportStamp(dir, "sk", { godot: null, computeDigest: countedDigest }).ok,
      false,
    );
    assert.equal(digestCalls, 0);

    writeFileSync(path.join(dir, "sk", ".godot", "uid_cache.bin"), "uid-cache");
    assert.equal(
      checkImportStamp(dir, "sk", { godot: null, computeDigest: countedDigest }).ok,
      true,
    );
    assert.equal(digestCalls, 1);

    const savedStamp = readFileSync(stampPath(dir, "sk"), "utf8");
    editJson(stampPath(dir, "sk"), ({ importDigest: _drop, ...rest }) => rest);
    assert.equal(
      checkImportStamp(dir, "sk", { godot: null, computeDigest: countedDigest }).ok,
      false,
    );
    assert.equal(digestCalls, 1);

    writeFileSync(stampPath(dir, "sk"), savedStamp);
    editJson(stampPath(dir, "sk"), (stamp) => ({ ...stamp, dirty: true }));
    assert.equal(
      checkImportStamp(dir, "sk", { godot: null, computeDigest: countedDigest }).ok,
      false,
    );
    assert.equal(digestCalls, 1);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("v2 importDigest ignores non-Godot extensions and NOTICE while keeping imported images and Godot files", () => {
  const { dir, commit } = repo();
  try {
    commit("sk/a.gd", "extends RefCounted\nclass_name DigestKeep\nfunc v() -> int:\n\treturn 1\n");
    commit("sk/project.godot", "config_version=5\n");
    commit("sk/export_presets.cfg", "[preset.0]\n");
    commit("sk/assets/concepts/hero.png", "png-v1");
    commit("sk/design-v3/ref.webp", "webp-v1");
    commit("sk/assets/reference/board.jpg", "jpg-v1");
    mkdirSync(path.join(dir, "sk", ".godot"), { recursive: true });
    writeFileSync(path.join(dir, "sk", ".godot", "uid_cache.bin"), "uid-cache");
    writeImportStamp(dir, "sk", { godot: null });

    const baseline = computeImportDigest(dir, "sk");
    assert.equal(typeof baseline, "string");
    assert.equal(baseline.length, 64);

    assert.equal(isNonGodotDigestFile("sk/NOTICE"), true);
    assert.equal(isNonGodotDigestFile("sk/.gitignore"), true);
    assert.equal(isNonGodotDigestFile("sk/formal/spec.md"), true);
    assert.equal(isNonGodotDigestFile("sk/formal/.gdignore"), false);
    assert.equal(isNonGodotDigestFile("sk/assets/concepts/hero.png"), false);
    assert.equal(isNonGodotDigestFile("sk/project.godot"), false);
    assert.equal(isNonGodotDigestFile("sk/export_presets.cfg"), false);

    for (const [rel, body] of [
      ["sk/formal/spec.md", "# spec\n"],
      ["sk/tools/gen.py", "print(1)\n"],
      ["sk/formal/Model.tla", "---- MODULE Model ----\n"],
      ["sk/tools/run.sh", "#!/bin/sh\n"],
      ["sk/LICENSE.txt", "MIT\n"],
      ["sk/data/table.csv", "a,b\n1,2\n"],
      ["sk/tests/list.tsv", "a\tb\n1\t2\n"],
      ["sk/design-v3/storyboards/index.html", "<html></html>\n"],
      ["sk/tools/fix.patch", "--- a\n+++ b\n"],
      ["sk/tools/audit.mjs", "export const x = 1;\n"],
      ["sk/.gitignore", ".godot/\n*.import\n"],
      ["sk/NOTICE", "notice v1\n"],
    ]) {
      commit(rel, body);
      assert.equal(computeImportDigest(dir, "sk"), baseline, `${rel} must not change importDigest`);
      assert.equal(
        checkImportStamp(dir, "sk", { godot: null }).ok,
        true,
        `${rel} edit must keep stamp valid`,
      );
    }

    for (const [label, rel, body] of [
      ["concept png", "sk/assets/concepts/hero.png", "png-v2"],
      ["design-v3 webp", "sk/design-v3/ref.webp", "webp-v2"],
      ["reference jpg", "sk/assets/reference/board.jpg", "jpg-v2"],
      [".gdignore", "sk/formal/.gdignore", ""],
      ["export_presets.cfg", "sk/export_presets.cfg", '[preset.0]\nname="p"\n'],
      [
        "gd header",
        "sk/a.gd",
        "extends Node\nclass_name DigestKeep\nfunc v() -> int:\n\treturn 1\n",
      ],
    ]) {
      const before = computeImportDigest(dir, "sk");
      commit(rel, body);
      assert.notEqual(
        computeImportDigest(dir, "sk"),
        before,
        `${label} edit must bust importDigest`,
      );
      assert.equal(
        checkImportStamp(dir, "sk", { godot: null }).ok,
        false,
        `${label} edit must invalidate stamp`,
      );
      writeImportStamp(dir, "sk", { godot: null });
      assert.equal(checkImportStamp(dir, "sk", { godot: null }).ok, true);
    }
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("ci-import --seeds-cache fails closed without writing a dirty stamp if Godot generates untracked .uid files", () => {
  const { dir, commit } = importedRepo();
  try {
    commit("sk/new_script.gd", "extends Node\n");
    const uidFile = path.join(dir, "sk", "new_script.gd.uid");

    let incrementalPasses = 0;
    const godotInc = fakeGodot(dir);
    assert.throws(
      () =>
        ciImport(dir, "sk", {
          seedsCache: true,
          godot: null,
          log: () => {},
          runPass: () => {
            incrementalPasses++;
            writeFileSync(uidFile, "uid://generated-inc\n");
            return godotInc.runPass();
          },
        }),
      /Godot generated 1 untracked \.uid file during cache-seeding import \(sk\/new_script\.gd\.uid\)/,
    );
    assert.equal(incrementalPasses, 1);
    assert.equal(existsSync(stampPath(dir, "sk")), false);
    assert.equal(checkImportStamp(dir, "sk", { godot: null }).ok, false);

    rmSync(uidFile, { force: true });
    rmSync(path.join(dir, "sk", ".godot"), { recursive: true, force: true });
    const godotClean = fakeGodot(dir);
    assert.throws(
      () =>
        ciImport(dir, "sk", {
          seedsCache: true,
          godot: null,
          log: () => {},
          runPass: () => {
            writeFileSync(uidFile, "uid://generated-clean\n");
            return godotClean.runPass();
          },
        }),
      /Godot generated 1 untracked \.uid file during cache-seeding import \(sk\/new_script\.gd\.uid\)/,
    );
    assert.equal(existsSync(stampPath(dir, "sk")), false);

    rmSync(uidFile, { force: true });
    rmSync(path.join(dir, "sk", ".godot"), { recursive: true, force: true });
    const godotPr = fakeGodot(dir);
    const prResult = ciImport(dir, "sk", {
      seedsCache: false,
      godot: null,
      log: () => {},
      runPass: () => {
        writeFileSync(uidFile, "uid://generated-pr\n");
        return godotPr.runPass();
      },
    });
    assert.equal(prResult.clean, true);
    assert.equal(readJson(stampPath(dir, "sk")).dirty, true);
    assert.equal(checkImportStamp(dir, "sk", { godot: null }).ok, false);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
