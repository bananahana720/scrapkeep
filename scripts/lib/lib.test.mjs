import assert from "node:assert/strict";
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { pathToFileURL } from "node:url";

import {
  REPO_ROOT,
  isMain,
  parseCliArgs,
  parseKeyValueFlags,
  writeJsonAtomic,
  writeReceiptOutput,
} from "./cli.mjs";
import {
  globToRegExp,
  parseTsv,
  sha256File,
  sha256Hex,
  walkEntries,
  walkFiles,
} from "./fs-walk.mjs";
import { ALL_ENV_KEYS, TOOLING_ENV_KEYS } from "./env-registry.mjs";
import {
  collectMarkdownAnchors,
  extractLocalLinks,
  isValidLineAnchor,
  parseYamlFrontmatter,
  stripFences,
  visibleMarkdownLines,
} from "./markdown.mjs";
import { gitExec, gitLines, gitOptional } from "./git.mjs";
import {
  CLOUD_LINUX_GODOT,
  RECORDED_LINUX_GODOT,
  configuredGodotBin,
  freshXdgProfileEnv,
  godotStateEnv,
  isolatedHomeAndDataEnv,
  isolatedXdgStateEnv,
  macAppGodot,
  requireGodotBinary,
  resolveGodotBinary,
  scratchHomeEnv,
  testGodot,
  withGodotBin,
  withoutGodotBin,
  xdgDataHome,
} from "./godot-runtime.mjs";

test("REPO_ROOT points at the repository root and isMain resolves symlinks on both sides", () => {
  assert.equal(existsSync(path.join(REPO_ROOT, "package.json")), true);
  const tmp = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-ismain-"));
  try {
    const realDir = path.join(tmp, "real");
    const linkDir = path.join(tmp, "link");
    mkdirSync(realDir, { recursive: true });
    const scriptFile = path.join(realDir, "entry.mjs");
    writeFileSync(scriptFile, "export default 1;\n");
    symlinkSync(realDir, linkDir, "dir");
    const linkedScript = path.join(linkDir, "entry.mjs");

    assert.equal(isMain(pathToFileURL(scriptFile).href, linkedScript), true);
    assert.equal(isMain(pathToFileURL(linkedScript).href, scriptFile), true);
    assert.equal(isMain(pathToFileURL(scriptFile).href, path.join(realDir, "other.mjs")), false);
    assert.equal(isMain(pathToFileURL(scriptFile).href, undefined), false);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("parseCliArgs and parseKeyValueFlags validate flags, values, repeatables, and errors", () => {
  const res = parseCliArgs(
    ["--dry-run", "--base", "origin/main", "--test=a", "--test", "b", "pos1", "--", "--raw"],
    {
      flags: ["dry-run"],
      values: ["base"],
      multi: ["test"],
      allowPositionals: true,
      stopOnDoubleDash: true,
    },
  );
  assert.equal(res.values["dry-run"], true);
  assert.equal(res.values.base, "origin/main");
  assert.deepEqual(res.values.test, ["a", "b"]);
  assert.deepEqual(res.positionals, ["pos1"]);
  assert.deepEqual(res.rest, ["--raw"]);

  assert.throws(() => parseCliArgs(["--unknown"]), /unknown argument/);
  assert.throws(() => parseCliArgs(["--base"], { values: ["base"] }), /requires a value/);
  assert.throws(
    () => parseCliArgs(["--dry-run=1"], { flags: ["dry-run"] }),
    /does not take a value/,
  );

  const kv = parseKeyValueFlags(
    ["--band", "b1", "--band=b2", "--scope=all", "--verbose", "--out", "out.json"],
    { booleanFlags: ["verbose"], multiFlags: ["band"] },
  );
  assert.deepEqual(kv, {
    band: ["b1", "b2"],
    scope: "all",
    verbose: true,
    out: "out.json",
  });
  assert.throws(() => parseKeyValueFlags(["--out"]), /--out requires a value/);
  assert.throws(() => parseKeyValueFlags(["--out", "--other"]), /--out requires a value/);
  assert.throws(() => parseKeyValueFlags(["positional"]), /unexpected argument/);
});

test("writeJsonAtomic and writeReceiptOutput write formatted JSON without leaving temp files", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-atomic-"));
  try {
    const out = path.join(tmp, "nested", "receipt.json");
    writeJsonAtomic(out, { pass: true, count: 3 });
    assert.deepEqual(JSON.parse(readFileSync(out, "utf8")), { pass: true, count: 3 });
    assert.equal(writeReceiptOutput({ pass: true }, out), 0);
    assert.equal(writeReceiptOutput({ pass: false }, out), 1);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("git helpers execute bounded commands and return null on optional misses", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-git-lib-"));
  try {
    gitExec(["init", "-q"], { cwd: tmp });
    gitExec(["config", "user.name", "test"], { cwd: tmp });
    gitExec(["config", "user.email", "test@example.invalid"], { cwd: tmp });
    writeFileSync(path.join(tmp, "a.txt"), "hello\n");
    writeFileSync(path.join(tmp, "b.txt"), "world\n");
    gitExec(["add", "."], { cwd: tmp });
    gitExec(["commit", "-q", "-m", "init"], { cwd: tmp });

    const head = gitExec(["rev-parse", "HEAD"], { cwd: tmp });
    assert.match(head, /^[0-9a-f]{40}$/);
    assert.deepEqual(gitLines(["ls-files"], { cwd: tmp }), ["a.txt", "b.txt"]);
    assert.equal(
      gitOptional(["rev-parse", "--verify", "--quiet", "refs/does-not-exist"], { cwd: tmp }),
      null,
    );
    assert.throws(
      () => gitExec(["rev-parse", "--verify", "refs/does-not-exist"], { cwd: tmp }),
      /git rev-parse failed/,
    );
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("tests take the fast engine where it is installed, and a stand-in or a wish for stock keeps it out", () => {
  const home = "/home/u";
  const engine = (stock, env, exists = () => true) => testGodot(stock, { env, exists, home });
  const fast = (binary) => ({ binary, env: { SCRAPKEEP_KEEP_PARSERS: "2" } });
  const plain = (binary) => ({ binary, env: {} });
  const installed = "/home/u/.cache/scrapkeep-engine/godot-tests";
  assert.deepEqual(engine("/usr/bin/godot", {}), fast(installed));
  assert.deepEqual(engine(macAppGodot(home), {}), fast(installed));
  assert.deepEqual(engine("/usr/bin/godot", { SCRAPKEEP_TEST_GODOT: "/other" }), fast("/other"));
  assert.deepEqual(
    engine("/usr/bin/godot", {}, () => false),
    plain("/usr/bin/godot"),
  );
  assert.deepEqual(engine("/tmp/stand-in", {}), plain("/tmp/stand-in"));
  assert.deepEqual(
    engine("/usr/bin/godot", { SCRAPKEEP_TEST_GODOT: "stock" }),
    plain("/usr/bin/godot"),
  );
  assert.deepEqual(
    engine("/usr/bin/godot", { SCRAPKEEP_TEST_GODOT: "/gone" }, () => false),
    fast("/gone"),
    "a named engine that is missing fails at the start and does not turn into the stock one",
  );
});

test("godot-runtime resolves binaries across platforms and builds isolated Linux/macOS scratch envs", () => {
  assert.equal(configuredGodotBin({ GODOT_BIN: "/custom/godot" }), "/custom/godot");
  assert.equal(configuredGodotBin({}), null);
  assert.equal(
    resolveGodotBinary({
      env: {},
      platform: "darwin",
      home: "/Users/dev",
      exists: (p) => p === macAppGodot("/Users/dev"),
    }),
    macAppGodot("/Users/dev"),
  );
  assert.equal(
    resolveGodotBinary({
      env: {},
      platform: "linux",
      exists: (p) => p === CLOUD_LINUX_GODOT,
    }),
    CLOUD_LINUX_GODOT,
  );
  assert.equal(
    resolveGodotBinary({
      env: {},
      platform: "linux",
      exists: () => false,
    }),
    RECORDED_LINUX_GODOT,
  );
  assert.throws(
    () => requireGodotBinary({ env: {}, exists: () => false }),
    /Godot binary not found/,
  );
  assert.throws(
    () => requireGodotBinary({ env: {}, explicitOnly: true, exists: () => true }),
    /set GODOT_BIN/,
  );

  const envWith = withGodotBin("/bin/godot", { A: "1" });
  assert.deepEqual(envWith, { A: "1", GODOT_BIN: "/bin/godot" });
  assert.deepEqual(withoutGodotBin(envWith), { A: "1" });
  assert.equal(xdgDataHome({}, "/home/u"), "/home/u/.local/share");
  assert.equal(xdgDataHome({ XDG_DATA_HOME: "/custom/xdg" }, "/home/u"), "/custom/xdg");
  assert.deepEqual(isolatedHomeAndDataEnv("/h", { A: "1" }), {
    A: "1",
    HOME: "/h",
    XDG_DATA_HOME: "/h",
  });
  const real = { A: "1", HOME: "/home/u", XDG_DATA_HOME: "/home/u/.local/share" };
  const folders = { XDG_CONFIG_HOME: "/s/config", XDG_CACHE_HOME: "/s/cache" };
  assert.deepEqual(isolatedXdgStateEnv(real, "/s", "linux"), {
    ...real,
    ...folders,
    XDG_DATA_HOME: "/s/data",
    MALLOC_ARENA_MAX: "4",
  });
  assert.deepEqual(
    isolatedXdgStateEnv(real, "/s", "darwin"),
    { ...real, ...folders, XDG_DATA_HOME: "/s/data", HOME: "/s/data" },
    "macOS reads HOME alone",
  );
  assert.equal(scratchHomeEnv(() => "/t", "linux").XDG_DATA_HOME, "/t", "an import on Linux too");
  assert.equal(scratchHomeEnv(() => "/t", "darwin").HOME, "/t");

  const tmp = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-godot-state-"));
  try {
    const linuxState = godotStateEnv(path.join(tmp, "lin"), { platform: "linux" });
    assert.equal(linuxState.XDG_DATA_HOME, path.join(tmp, "lin", "data"));
    assert.equal(linuxState.HOME, undefined);

    const macState = godotStateEnv(path.join(tmp, "mac"), { platform: "darwin" });
    assert.equal(macState.XDG_DATA_HOME, path.join(tmp, "mac", "data"));
    assert.equal(macState.HOME, path.join(tmp, "mac", "data"));

    const profile = freshXdgProfileEnv(path.join(tmp, "profile"));
    assert.equal(profile.HOME, path.join(tmp, "profile"));
    assert.equal(existsSync(profile.XDG_DATA_HOME), true);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("fs-walk walks files, compiles globs, hashes bytes/files, and parses TSV tables", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-fswalk-"));
  try {
    mkdirSync(path.join(tmp, "a/b"), { recursive: true });
    mkdirSync(path.join(tmp, ".hidden"), { recursive: true });
    writeFileSync(path.join(tmp, "a/one.gd"), "extends Node\n");
    writeFileSync(path.join(tmp, "a/b/two.mjs"), "export default 1;\n");
    writeFileSync(path.join(tmp, ".hidden/sec.gd"), "extends Node\n");

    const gdFiles = walkFiles(tmp, { extensions: new Set([".gd"]), skipHidden: true });
    assert.deepEqual(
      gdFiles.map((e) => e.rel),
      ["a/one.gd"],
    );
    assert.ok(walkEntries(tmp, { skipHidden: true }).some((e) => e.dir && e.rel === "a/b"));

    assert.equal(globToRegExp("bot_*_test.gd", { stripSuffix: ".gd" }).test("bot_run_test"), true);
    assert.equal(globToRegExp("src/ui/*.gd", { globstar: true }).test("src/ui/hud.gd"), true);
    assert.equal(globToRegExp("src/ui/*.gd", { globstar: true }).test("src/ui/sub/hud.gd"), false);
    assert.equal(globToRegExp("src/**/*.gd", { globstar: true }).test("src/ui/sub/hud.gd"), true);
    assert.equal(
      globToRegExp("*.CSV", { questionMark: true, flags: "i" }).test("frame_1.csv"),
      true,
    );

    const fileHash = sha256File(path.join(tmp, "a/one.gd"));
    assert.equal(fileHash, sha256Hex("extends Node\n"));

    const parsed = parseTsv("a\tb\r\n1\t2\r\n\n3\t4\n");
    assert.deepEqual(parsed.headerCells, ["a", "b"]);
    assert.deepEqual(parsed.rows, [
      { line: 2, raw: "1\t2", cells: ["1", "2"] },
      { line: 4, raw: "3\t4", cells: ["3", "4"] },
    ]);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("markdown helper strips fences, parses YAML frontmatter, collects anchors, and extracts local links", () => {
  const md = [
    "---",
    "name: demo-skill",
    "description: >",
    "  Use this skill to verify",
    "  multiline descriptions.",
    "tools:",
    "  - read_file",
    "  - edit_file",
    "tags: [alpha, beta]",
    "---",
    "# Intro `code`",
    '<a id="custom-id"></a>',
    "See [ok](docs/a.md#L2-L4) and `[ignored](nope.md)` and [ext](https://example.test).",
    "```md",
    "[fenced](ignored.md)",
    "```",
  ].join("\n");
  const fm = parseYamlFrontmatter(md);
  assert.equal(fm.fields.name, "demo-skill");
  assert.equal(fm.fields.description, "Use this skill to verify multiline descriptions.");
  assert.deepEqual(fm.fields.tools, ["read_file", "edit_file"]);
  assert.deepEqual(fm.fields.tags, ["alpha", "beta"]);

  const anchors = collectMarkdownAnchors(fm.body);
  assert.equal(anchors.has("intro-code"), true);
  assert.equal(anchors.has("custom-id"), true);
  assert.equal(isValidLineAnchor("L2-L4", 10), true);
  assert.equal(isValidLineAnchor("L2-L12", 10), false);
  assert.equal(isValidLineAnchor("L5-L3", 10), false);

  assert.deepEqual(extractLocalLinks(fm.body), [{ line: 3, target: "docs/a.md#L2-L4" }]);
  assert.equal(stripFences(fm.body)[4], "");
  assert.equal(visibleMarkdownLines("`[x](y)` [z](w)")[0].includes("y"), false);
});

test("env-registry exposes registered tooling env keys", () => {
  assert.equal(TOOLING_ENV_KEYS.includes("GODOT_BIN"), true);
  assert.equal(ALL_ENV_KEYS.has("GODOT_BIN"), true);
  assert.equal(ALL_ENV_KEYS.size, TOOLING_ENV_KEYS.length);
});
