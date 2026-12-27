import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import {
  chmodSync,
  cpSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

const scripts = path.dirname(fileURLToPath(import.meta.url));

function flagsOf(forwarded) {
  assert.notEqual(forwarded, null, "Godot stub was never launched");
  assert.equal(forwarded[0], "--path");
  return forwarded.slice(2);
}

test("play.args forwards flags across forms", async (t) => {
  const scratch = mkdtempSync(path.join(tmpdir(), "play-args-"));
  try {
    const fixture = path.join(scratch, "repo");
    mkdirSync(path.join(fixture, "sketches", "demo"), { recursive: true });
    writeFileSync(path.join(fixture, "sketches", "demo", "project.godot"), "");
    cpSync(scripts, path.join(fixture, "scripts"), { recursive: true });
    const play = path.join(fixture, "scripts", "play.mjs");
    const log = path.join(scratch, "args.txt");
    const stub = path.join(scratch, "godot-stub");
    writeFileSync(stub, `#!/bin/sh\nprintf '%s\\n' "$@" > "${log}"\nexit 0\n`);
    chmodSync(stub, 0o755);

    const launch = (args) => {
      rmSync(log, { force: true });
      const result = spawnSync(process.execPath, [play, ...args], {
        encoding: "utf8",
        env: { ...process.env, GODOT_BIN: stub },
      });
      let forwarded = null;
      try {
        forwarded = readFileSync(log, "utf8")
          .split("\n")
          .filter((line) => line !== "");
      } catch {
        forwarded = null;
      }
      return { result, forwarded };
    };

    await t.test("a bare name forwards flags that follow it without --", () => {
      const { result, forwarded } = launch(["demo", "--music=ace", "--breath=gentle"]);
      assert.equal(result.status, 0, result.stderr);
      assert.deepEqual(flagsOf(forwarded), ["--music=ace", "--breath=gentle"]);
    });

    await t.test("the -- form still forwards flags", () => {
      const { result, forwarded } = launch(["demo", "--", "--music=ace"]);
      assert.equal(result.status, 0, result.stderr);
      assert.deepEqual(flagsOf(forwarded), ["--music=ace"]);
    });

    await t.test("the play verb forwards flags that follow the name", () => {
      const { result, forwarded } = launch(["play", "demo", "--music=ace"]);
      assert.equal(result.status, 0, result.stderr);
      assert.deepEqual(flagsOf(forwarded), ["--music=ace"]);
    });

    await t.test("flags before and after -- both reach Godot", () => {
      const { result, forwarded } = launch(["demo", "--breath=gentle", "--", "--music=ace"]);
      assert.equal(result.status, 0, result.stderr);
      assert.deepEqual(flagsOf(forwarded), ["--breath=gentle", "--music=ace"]);
    });

    await t.test("a bare name with no flags forwards none", () => {
      const { result, forwarded } = launch(["demo"]);
      assert.equal(result.status, 0, result.stderr);
      assert.deepEqual(flagsOf(forwarded), []);
    });

    await t.test("the dev flag reaches Godot for the dev keys", () => {
      const { result, forwarded } = launch(["demo", "--dev"]);
      assert.equal(result.status, 0, result.stderr);
      assert.deepEqual(flagsOf(forwarded), ["--dev"]);
    });

    const recorder = path.join(fixture, "sketches", "demo", "src", "dev", "run_telemetry.gd");
    mkdirSync(path.dirname(recorder), { recursive: true });
    writeFileSync(recorder, "");

    await t.test("a game with a run recorder keeps its logs outside the deleted folder", () => {
      const { result, forwarded } = launch(["demo", "--music=ace"]);
      assert.equal(result.status, 0, result.stderr);
      const flags = flagsOf(forwarded);
      assert.deepEqual(flags.slice(0, 3), ["--music=ace", "--", "--telemetry"]);
      const dir = flags[3].replace("--telemetry-dir=", "");
      assert.ok(path.isAbsolute(dir) && path.basename(dir) === "telemetry", flags[3]);
      assert.ok(!dir.includes("play-home"), dir);
    });

    await t.test("--no-telemetry leaves the recorder out", () => {
      const { result, forwarded } = launch(["demo", "--dev", "--no-telemetry"]);
      assert.equal(result.status, 0, result.stderr);
      assert.deepEqual(flagsOf(forwarded), ["--dev", "--no-telemetry"]);
    });
  } finally {
    rmSync(scratch, { recursive: true, force: true });
  }
});
