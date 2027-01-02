import assert from "node:assert/strict";
import { describe, it } from "node:test";

import { hardenGamescopeLaunch } from "../dev-console.mjs";
import { buildEyeLaunchSpec, parseEyeArgs } from "./eye.mjs";

describe("redteam/eye parseEyeArgs", () => {
  it("parses persona, default film, size, and wrapper flags", () => {
    const opts = parseEyeArgs(["--persona=first-timer", "--seed=42", "--size=1280x720"]);
    assert.equal(opts.persona, "first-timer");
    assert.equal(opts.film, "whole");
    assert.equal(opts.seed, 42);
    assert.equal(opts.xvfb, true);
    assert.equal(opts.gpu, false);
    assert.equal(opts.size, "1280x720");

    const gpuOpts = parseEyeArgs(["--persona=first-timer", "--gpu", "--no-xvfb"]);
    assert.equal(gpuOpts.gpu, true);
    assert.equal(gpuOpts.look, true);
    assert.equal(gpuOpts.xvfb, false);

    assert.throws(() => parseEyeArgs(["--persona=bogus"]), /--persona/);
    assert.throws(() => parseEyeArgs(["--persona=first-timer", "--bogus"]), /unknown option/);
  });
});

describe("redteam/eye buildEyeLaunchSpec", () => {
  it("uses xvfb-run and the software Vulkan driver when xvfb-run is installed on Linux", () => {
    const spec = buildEyeLaunchSpec({
      godotBin: "/usr/bin/godot",
      sketchDir: "/repo/sketches/core-loop",
      filmUserArgs: ["--film-out=/tmp/f"],
      platform: "linux",
      baseEnv: { PATH: "/usr/bin" },
      findTool: (name) => (name === "xvfb-run" ? "/usr/bin/xvfb-run" : null),
      driver: (env) => ({ ...env, VK_DRIVER_FILES: "/soft.json" }),
    });
    assert.equal(spec.wrapper, "xvfb-run");
    assert.equal(spec.command, "/usr/bin/xvfb-run");
    assert.deepEqual(spec.args.slice(0, 3), ["-a", "-s", "-screen 0 1280x720x24"]);
    assert.ok(!spec.args.includes("opengl3"));
    assert.equal(spec.env.VK_DRIVER_FILES, "/soft.json");
  });

  it("falls back automatically to hardened gamescope headless on Linux when xvfb-run is absent", () => {
    const present = new Set([
      "/run/user/1000",
      "/usr/lib/libvulkan.so.1",
      "/usr/lib/libEGL_nvidia.so.0",
    ]);
    const spec = buildEyeLaunchSpec({
      godotBin: "/usr/bin/godot",
      sketchDir: "/repo/sketches/core-loop",
      filmUserArgs: ["--film-out=/out/film"],
      platform: "linux",
      size: "1280x720",
      baseEnv: { PATH: "/usr/bin" },
      findTool: (name) => (name === "gamescope" ? "/usr/bin/gamescope" : null),
      hardenGamescope: (raw, env) =>
        hardenGamescopeLaunch(raw, env, { exists: (p) => present.has(p), uid: 1000 }),
    });
    assert.equal(spec.wrapper, "gamescope");
    assert.equal(spec.command, "/usr/bin/gamescope");
    assert.deepEqual(spec.args.slice(0, 7), [
      "--backend",
      "headless",
      "-W",
      "1280",
      "-H",
      "720",
      "--",
    ]);
    assert.deepEqual(spec.args.slice(7, 11), [
      "/usr/bin/env",
      "-u",
      "LD_PRELOAD",
      "/usr/bin/godot",
    ]);
    assert.equal(spec.env.XDG_RUNTIME_DIR, "/run/user/1000");
    assert.equal(spec.env.LD_PRELOAD, "/usr/lib/libvulkan.so.1:/usr/lib/libEGL_nvidia.so.0");
    assert.ok(!spec.args.includes("opengl3"));
  });

  it("uses gamescope headless on Linux --gpu when DISPLAY and WAYLAND_DISPLAY are unset", () => {
    const spec = buildEyeLaunchSpec({
      godotBin: "/usr/bin/godot",
      sketchDir: "/repo/sketches/core-loop",
      gpu: true,
      platform: "linux",
      baseEnv: { PATH: "/usr/bin" },
      findTool: (name) => (name === "gamescope" ? "/usr/bin/gamescope" : null),
      hardenGamescope: (raw, env) => ({ ...raw, env }),
    });
    assert.equal(spec.wrapper, "gamescope");
    assert.equal(spec.command, "/usr/bin/gamescope");
  });

  it("launches bare godot on Linux --gpu when DISPLAY is active or --no-xvfb is passed", () => {
    const desktopGpu = buildEyeLaunchSpec({
      godotBin: "/usr/bin/godot",
      sketchDir: "/repo/sketches/core-loop",
      gpu: true,
      platform: "linux",
      baseEnv: { DISPLAY: ":0" },
      findTool: () => null,
    });
    assert.equal(desktopGpu.wrapper, "none");
    assert.equal(desktopGpu.command, "/usr/bin/godot");
    assert.ok(!desktopGpu.args.includes("opengl3"));

    const noXvfb = buildEyeLaunchSpec({
      godotBin: "/usr/bin/godot",
      sketchDir: "/repo/sketches/core-loop",
      xvfb: false,
      platform: "linux",
      baseEnv: {},
      findTool: () => null,
    });
    assert.equal(noXvfb.wrapper, "none");
    assert.equal(noXvfb.command, "/usr/bin/godot");
    assert.ok(!noXvfb.args.includes("opengl3"));
  });

  it("throws clear diagnostics when neither xvfb-run nor gamescope exists on Linux", () => {
    assert.throws(
      () =>
        buildEyeLaunchSpec({
          godotBin: "/usr/bin/godot",
          sketchDir: "/repo/sketches/core-loop",
          platform: "linux",
          baseEnv: {},
          findTool: () => null,
        }),
      /xvfb-run.*gamescope.*--no-xvfb/i,
    );
  });
});
