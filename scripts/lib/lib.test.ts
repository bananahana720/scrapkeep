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
import * as cli from "./cli.ts";
import { ALL_ENV_KEYS, TOOLING_ENV_KEYS } from "./env-registry.mjs";
import * as fsWalk from "./fs-walk.ts";
import { gitExec, gitLines, gitOptional } from "./git.ts";
import * as rt from "./godot-runtime.ts";
import * as md from "./markdown.mjs";
import { OWNED_MARK, claimState, hasTrouble, keepAsked, settleState } from "./run-state.ts";

test("REPO_ROOT points at the repository root and isMain resolves symlinks on both sides", (): void => {
  assert.equal(existsSync(path.join(cli.REPO_ROOT, "package.json")), true);
  const tmp = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-ismain-"));
  try {
    const realDir = path.join(tmp, "real");
    const linkDir = path.join(tmp, "link");
    mkdirSync(realDir, { recursive: true });
    const scriptFile = path.join(realDir, "entry.mjs");
    writeFileSync(scriptFile, "export default 1;\n");
    symlinkSync(realDir, linkDir, "dir");
    const linkedScript = path.join(linkDir, "entry.mjs");
    assert.equal(cli.isMain(pathToFileURL(scriptFile).href, linkedScript), true);
    assert.equal(cli.isMain(pathToFileURL(linkedScript).href, scriptFile), true);
    assert.equal(
      cli.isMain(pathToFileURL(scriptFile).href, path.join(realDir, "other.mjs")),
      false,
    );
    assert.equal(cli.isMain(pathToFileURL(scriptFile).href, undefined), false);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("parseCliArgs, parseKeyValueFlags, and runPool validate args and pool ordering", async (): Promise<void> => {
  const res = cli.parseCliArgs(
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
  assert.throws(() => cli.parseCliArgs(["--unknown"]), /unknown argument/);
  assert.throws(() => cli.parseCliArgs(["--base"], { values: ["base"] }), /requires a value/);
  assert.throws(
    () => cli.parseCliArgs(["--dry-run=1"], { flags: ["dry-run"] }),
    /does not take a value/,
  );

  const kv = cli.parseKeyValueFlags(
    ["--band", "b1", "--band=b2", "--scope=all", "--verbose", "--out", "out.json"],
    { booleanFlags: ["verbose"], multiFlags: ["band"] },
  );
  assert.deepEqual(kv, { band: ["b1", "b2"], scope: "all", verbose: true, out: "out.json" });
  assert.throws(() => cli.parseKeyValueFlags(["--out"]), /--out requires a value/);
  assert.throws(() => cli.parseKeyValueFlags(["--out", "--other"]), /--out requires a value/);
  assert.throws(() => cli.parseKeyValueFlags(["positional"]), /unexpected argument/);
  assert.deepEqual(
    await cli.runPool([async (): Promise<number> => 1, async (): Promise<number> => 2], 2),
    [1, 2],
  );
});

test("writeJsonAtomic, writeReceiptOutput, and run-state manage files and cleanup marks", (): void => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-atomic-"));
  try {
    const out = path.join(tmp, "nested", "receipt.json");
    cli.writeJsonAtomic(out, { pass: true, count: 3 });
    assert.deepEqual(JSON.parse(readFileSync(out, "utf8")), { pass: true, count: 3 });
    assert.equal(cli.writeReceiptOutput({ pass: true }, out), 0);
    assert.equal(cli.writeReceiptOutput({ pass: false }, out), 1);

    const stateDir = path.join(tmp, "state");
    claimState(stateDir, { keep: false });
    assert.equal(existsSync(path.join(stateDir, OWNED_MARK)), true);
    assert.equal(settleState(stateDir, { ok: true, keep: false, text: "SCRIPT ERROR: x" }), false);
    assert.equal(existsSync(stateDir), true);
    assert.equal(settleState(stateDir, { ok: true, keep: false }), true);
    assert.equal(existsSync(stateDir), false);
    assert.equal(keepAsked(["node", "x", "--keep-state"]), true);
    assert.equal(hasTrouble("SHADER ERROR: bad"), true);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("git helpers execute bounded commands and return null on optional misses", (): void => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-git-lib-"));
  try {
    gitExec(["init", "-q"], { cwd: tmp });
    gitExec(["config", "user.name", "test"], { cwd: tmp });
    gitExec(["config", "user.email", "test@example.invalid"], { cwd: tmp });
    writeFileSync(path.join(tmp, "a.txt"), "hello\n");
    writeFileSync(path.join(tmp, "b.txt"), "world\n");
    gitExec(["add", "."], { cwd: tmp });
    gitExec(["commit", "-q", "-m", "init"], { cwd: tmp });
    assert.match(gitExec(["rev-parse", "HEAD"], { cwd: tmp }), /^[0-9a-f]{40}$/);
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

test("tests take the fast engine where it is installed, and a stand-in or wish for stock keeps it out", (): void => {
  const home = "/home/u";
  const engine = (
    stock: string,
    env: Record<string, string>,
    exists = (): boolean => true,
  ): rt.TestGodotResult => rt.testGodot(stock, { env, exists, home });
  const fast = (binary: string): rt.TestGodotResult => ({
    binary,
    env: { SCRAPKEEP_KEEP_PARSERS: "2" },
  });
  const plain = (binary: string): rt.TestGodotResult => ({ binary, env: {} });
  const installed = "/home/u/.cache/scrapkeep-engine/godot-tests";
  assert.deepEqual(engine("/usr/bin/godot", {}), fast(installed));
  assert.deepEqual(engine(rt.macAppGodot(home), {}), fast(installed));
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
  );
});

test("godot-runtime resolves binaries across platforms", (): void => {
  assert.equal(rt.configuredGodotBin({ GODOT_BIN: "/custom/godot" }), "/custom/godot");
  assert.equal(rt.configuredGodotBin({}), null);
  assert.equal(
    rt.resolveGodotBinary({
      env: {},
      platform: "darwin",
      home: "/Users/dev",
      exists: (p) => p === rt.macAppGodot("/Users/dev"),
    }),
    rt.macAppGodot("/Users/dev"),
  );
  assert.equal(
    rt.resolveGodotBinary({
      env: {},
      platform: "linux",
      exists: (p) => p === rt.CLOUD_LINUX_GODOT,
    }),
    rt.CLOUD_LINUX_GODOT,
  );
  assert.equal(
    rt.resolveGodotBinary({ env: {}, platform: "linux", exists: () => false }),
    rt.RECORDED_LINUX_GODOT,
  );
  assert.throws(
    () => rt.requireGodotBinary({ env: {}, exists: () => false }),
    /Godot binary not found/,
  );
  assert.throws(
    () => rt.requireGodotBinary({ env: {}, explicitOnly: true, exists: () => true }),
    /set GODOT_BIN/,
  );
  const envWith = rt.withGodotBin("/bin/godot", { A: "1" });
  assert.deepEqual(envWith, { A: "1", GODOT_BIN: "/bin/godot" });
  assert.deepEqual(rt.withoutGodotBin(envWith), { A: "1" });
});

test("godot-runtime builds isolated Linux and macOS scratch envs", (): void => {
  assert.equal(rt.xdgDataHome({}, "/home/u"), "/home/u/.local/share");
  assert.equal(rt.xdgDataHome({ XDG_DATA_HOME: "/custom/xdg" }, "/home/u"), "/custom/xdg");
  assert.deepEqual(rt.isolatedHomeAndDataEnv("/h", { A: "1" }), {
    A: "1",
    HOME: "/h",
    XDG_DATA_HOME: "/h",
  });
  const real = { A: "1", HOME: "/home/u", XDG_DATA_HOME: "/home/u/.local/share" };
  const folders = { XDG_CONFIG_HOME: "/s/config", XDG_CACHE_HOME: "/s/cache" };
  assert.deepEqual(rt.isolatedXdgStateEnv(real, "/s", "linux"), {
    ...real,
    ...folders,
    XDG_DATA_HOME: "/s/data",
    MALLOC_ARENA_MAX: "4",
  });
  assert.deepEqual(rt.isolatedXdgStateEnv(real, "/s", "darwin"), {
    ...real,
    ...folders,
    XDG_DATA_HOME: "/s/data",
    HOME: "/s/data",
  });
  assert.equal(rt.scratchHomeEnv(() => "/t", "linux").XDG_DATA_HOME, "/t");
  assert.equal(rt.scratchHomeEnv(() => "/t", "darwin").HOME, "/t");

  const tmp = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-godot-state-"));
  try {
    const linuxState = rt.godotStateEnv(path.join(tmp, "lin"), { platform: "linux" });
    assert.equal(linuxState.XDG_DATA_HOME, path.join(tmp, "lin", "data"));
    assert.equal(linuxState.HOME, undefined);
    const macState = rt.godotStateEnv(path.join(tmp, "mac"), { platform: "darwin" });
    assert.equal(macState.XDG_DATA_HOME, path.join(tmp, "mac", "data"));
    assert.equal(macState.HOME, path.join(tmp, "mac", "data"));
    const profile = rt.freshXdgProfileEnv(path.join(tmp, "profile"));
    assert.equal(profile.HOME, path.join(tmp, "profile"));
    assert.equal(existsSync(profile.XDG_DATA_HOME ?? ""), true);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("fs-walk walks files, compiles globs, hashes bytes/files, and parses TSV tables", (): void => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-fswalk-"));
  try {
    mkdirSync(path.join(tmp, "a/b"), { recursive: true });
    mkdirSync(path.join(tmp, ".hidden"), { recursive: true });
    writeFileSync(path.join(tmp, "a/one.gd"), "extends Node\n");
    writeFileSync(path.join(tmp, "a/b/two.mjs"), "export default 1;\n");
    writeFileSync(path.join(tmp, ".hidden/sec.gd"), "extends Node\n");
    const gdFiles = fsWalk.walkFiles(tmp, { extensions: new Set([".gd"]), skipHidden: true });
    assert.deepEqual(
      gdFiles.map((e) => e.rel),
      ["a/one.gd"],
    );
    assert.ok(fsWalk.walkEntries(tmp, { skipHidden: true }).some((e) => e.dir && e.rel === "a/b"));
    assert.equal(
      fsWalk.globToRegExp("bot_*_test.gd", { stripSuffix: ".gd" }).test("bot_run_test"),
      true,
    );
    assert.equal(
      fsWalk.globToRegExp("src/ui/*.gd", { globstar: true }).test("src/ui/hud.gd"),
      true,
    );
    assert.equal(
      fsWalk.globToRegExp("src/ui/*.gd", { globstar: true }).test("src/ui/sub/hud.gd"),
      false,
    );
    assert.equal(
      fsWalk.globToRegExp("src/**/*.gd", { globstar: true }).test("src/ui/sub/hud.gd"),
      true,
    );
    assert.equal(
      fsWalk.globToRegExp("*.CSV", { questionMark: true, flags: "i" }).test("frame_1.csv"),
      true,
    );
    assert.equal(fsWalk.sha256File(path.join(tmp, "a/one.gd")), fsWalk.sha256Hex("extends Node\n"));
    const parsed = fsWalk.parseTsv("a\tb\r\n1\t2\r\n\n3\t4\n");
    assert.deepEqual(parsed.headerCells, ["a", "b"]);
    assert.deepEqual(parsed.rows, [
      { line: 2, raw: "1\t2", cells: ["1", "2"] },
      { line: 4, raw: "3\t4", cells: ["3", "4"] },
    ]);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("markdown helper and env-registry extract anchors, links, and tooling keys", (): void => {
  const body =
    '# Intro `code`\n<a id="custom-id"></a>\nSee [ok](docs/a.md#L2-L4) and `[ignored](nope.md)` and [ext](https://example.test).\n```md\n[fenced](ignored.md)\n```';
  const anchors = md.collectMarkdownAnchors(body);
  assert.equal(anchors.has("intro-code"), true);
  assert.equal(anchors.has("custom-id"), true);
  assert.equal(md.isValidLineAnchor("L2-L4", 10), true);
  assert.equal(md.isValidLineAnchor("L2-L12", 10), false);
  assert.equal(md.isValidLineAnchor("L5-L3", 10), false);
  assert.deepEqual(md.extractLocalLinks(body), [{ line: 3, target: "docs/a.md#L2-L4" }]);
  assert.equal(md.stripFences(body)[4], "");
  assert.equal(md.visibleMarkdownLines("`[x](y)` [z](w)")[0]?.includes("y"), false);
  assert.equal(TOOLING_ENV_KEYS.includes("GODOT_BIN"), true);
  assert.equal(ALL_ENV_KEYS.has("GODOT_BIN"), true);
  assert.equal(ALL_ENV_KEYS.size, TOOLING_ENV_KEYS.length);
});
