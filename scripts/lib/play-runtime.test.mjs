import assert from "node:assert/strict";
import { spawn, spawnSync } from "node:child_process";
import { once } from "node:events";
import fs, {
  existsSync,
  mkdtempSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { syncBuiltinESMExports } from "node:module";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { setTimeout as sleep } from "node:timers/promises";

import { NO_VULKAN, VULKAN_NAMES } from "../dev-console.mjs";
import { buildEyeLaunchSpec } from "../redteam/eye.mjs";
import { engineBehind, resolveGodotBinary, userDataEnv } from "./godot-runtime.mjs";
import {
  agentPlayFlags,
  copySave,
  launch,
  played,
  root,
  shareShaders,
  userDir,
} from "./play-runtime.mjs";

test("two sessions share compiled shaders, and a copied save leaves them behind", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "play-runtime-"));
  try {
    const store = path.join(dir, "store");
    const [first, second] = ["first", "second"].map((name) => path.join(dir, name));
    const env = {};
    shareShaders(first, env, store);
    shareShaders(second, env, store);
    shareShaders(second, env, store);
    writeFileSync(path.join(userDir(first), "shader_cache", "a.cache"), "compiled");
    assert.equal(
      readFileSync(path.join(userDir(second), "shader_cache", "a.cache"), "utf8"),
      "compiled",
    );
    const given = new Map(Object.entries(env));
    assert.equal(given.get("__GL_SHADER_DISK_CACHE_PATH"), path.join(store, "driver-16g"));
    assert.equal(
      given.get("__GL_SHADER_DISK_CACHE_SIZE"),
      String(16 * 1024 ** 3),
      "the folder is named after its limit",
    );

    assert.equal(given.get("MESA_SHADER_CACHE_DIR"), path.join(store, "driver-16g"));

    writeFileSync(path.join(userDir(first), "profile.json"), "{}");
    const target = path.join(dir, "target");
    copySave(userDir(first), target);
    assert.equal(readFileSync(path.join(target, "profile.json"), "utf8"), "{}");
    assert.throws(() => readFileSync(path.join(target, "shader_cache", "a.cache")));

    const old = path.join(dir, "old");
    mkdirSync(path.join(userDir(old), "shader_cache"), { recursive: true });
    shareShaders(old, env, store);
    assert.throws(() => readFileSync(path.join(userDir(old), "shader_cache", "a.cache")));
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("an exported program is started without a project, not even its folder", async () => {
  const out = mkdtempSync(path.join(os.tmpdir(), "play-runtime-"));
  try {
    const program = path.join(out, "program");
    writeFileSync(program, '#!/bin/sh\necho "$@"\n', { mode: 0o755 });
    assert.equal(
      await played(launch(path.join(out, "a"), { program, headless: true, game: ["--x"] })),
      0,
    );
    const said = readFileSync(path.join(out, "a/play.log"), "utf8");
    assert.match(said, /--headless.* -- --x/);
    assert.doesNotMatch(said, /--path/);
  } finally {
    rmSync(out, { recursive: true, force: true });
  }
});

test("an agent's session plays on the save it was given, not on the folder for developer flags", () => {
  const rule = readFileSync(path.join(root, "sketches/core-loop/src/core/save_folder.gd"), "utf8");
  const real = /^const REAL := "(--[a-z-]+)"$/m.exec(rule)?.[1];
  assert.ok(real, "save_folder.gd names the flag that asks for the save itself");
  assert.ok(agentPlayFlags("/out").includes(real));
  assert.deepEqual(agentPlayFlags("/out", { stage: "7", ground: "heat" }), [
    real,
    "--agent-play=/out",
    "--ground=heat",
    "--begin-stage=7",
    "--table=beyond",
  ]);
});

for (const signal of ["SIGHUP", "SIGTERM", "SIGINT"])
  test(`a game ends with the script that waits for it after ${signal}`, async () => {
    const waits = `import { spawn } from "node:child_process";
      import { played } from ${JSON.stringify(new URL("./play-runtime.mjs", import.meta.url).href)};
      const game = spawn("sleep", ["30"], { detached: true, stdio: ["ignore", "inherit", "ignore"] });
      const over = played(game);
      console.log(game.pid);
      await over;`;
    const script = spawn(process.execPath, ["--input-type=module", "-e", waits], {
      stdio: ["ignore", "pipe", "inherit"],
    });
    const [line] = await once(script.stdout, "data");
    // quirk: the game holds the script's output open, so the output closes only when both are gone.
    const gone = once(script.stdout, "close").then(() => true);
    script.kill(signal);
    const ended = await Promise.race([gone, sleep(5000, false)]);
    if (!ended) process.kill(Number(line));
    assert.ok(ended);
  });

const OTHER_LOOK = /opengl3|gl_compatibility/;
const onLinux = process.platform === "linux" ? false : "only Linux draws without a screen";

async function withVulkan(driver, run) {
  const dir = mkdtempSync(path.join(os.tmpdir(), "play-runtime-"));
  const { PATH } = process.env;
  const named = VULKAN_NAMES.map((name) => [name, process.env[name]]);
  for (const name of VULKAN_NAMES) delete process.env[name];
  const exists = fs.existsSync;
  try {
    writeFileSync(path.join(dir, "xvfb-run"), '#!/bin/sh\necho "driver=$VK_DRIVER_FILES" "$@"\n', {
      mode: 0o755,
    });
    process.env.PATH = `${dir}:/usr/bin:/bin`;
    fs.existsSync = (file) =>
      String(file) === "/opt/lavapipe/lvp_icd.json"
        ? driver
        : !/vulkan\/icd\.d|gamescope$/.test(String(file)) && exists(file);
    syncBuiltinESMExports();
    return await run(dir);
  } finally {
    for (const [name, value] of named) {
      if (value === undefined) delete process.env[name];
      else process.env[name] = value;
    }
    process.env.PATH = PATH;
    fs.existsSync = exists;
    syncBuiltinESMExports();
    rmSync(dir, { recursive: true, force: true });
  }
}

const eye = (gpu) => () => {
  const { args, env } = buildEyeLaunchSpec({
    godotBin: "/engine",
    sketchDir: "/game",
    platform: "linux",
    baseEnv: {},
    gpu,
    findTool: (name) => (name === "xvfb-run" ? "/xvfb-run" : null),
  });
  return `driver=${env.VK_DRIVER_FILES ?? ""} ${args.join(" ")}`;
};
const PICTURE_TOOLS = {
  "agent-play and look-walk": async (dir) => {
    const out = path.join(dir, "out");
    const shaders = path.join(dir, "shaders");
    assert.equal(await played(launch(out, { program: "/engine", shaders, game: ["--x"] })), 0);
    return readFileSync(path.join(out, "play.log"), "utf8");
  },
  "the red team's eye": eye(false),
  "the red team's eye, asked for a card": eye(true),
};

for (const [tool, start] of Object.entries(PICTURE_TOOLS))
  test(
    `${tool}: without a card the software Vulkan driver draws, or nothing starts`,
    {
      skip: onLinux,
    },
    async () => {
      const said = await withVulkan(true, start);
      assert.match(said, /^driver=\/opt\/lavapipe\/lvp_icd\.json /);
      assert.match(said, /\/engine/);
      assert.match(said, / -- .*--second-start/);
      assert.doesNotMatch(said, OTHER_LOOK);
      await assert.rejects(
        withVulkan(false, async (dir) => start(dir)),
        { message: NO_VULKAN },
      );
    },
  );

test(
  "agent-play and look-walk take the driver that a person names",
  { skip: onLinux },
  async () => {
    const said = await withVulkan(true, (dir) => {
      process.env[VULKAN_NAMES[0]] = "/mine.json";
      return PICTURE_TOOLS["agent-play and look-walk"](dir);
    });
    assert.match(said, /^driver=\/mine\.json /);
  },
);

test("only the two tools that measure with OpenGL ask the engine for it", () => {
  const scripts = path.join(root, "scripts");
  const asking = readdirSync(scripts, { recursive: true })
    .filter((file) => /\.(mjs|js|sh)$/.test(file) && !/\.test\.m?js$/.test(file))
    .filter((file) => OTHER_LOOK.test(readFileSync(path.join(scripts, file), "utf8")));
  assert.deepEqual(asking.sort(), ["power-read.mjs", "splash-probe.mjs"]);
});

test("every list that a walk leaves beside its pictures names the renderer", () => {
  for (const tool of ["look_walk", "unseen_census"]) {
    const source = readFileSync(path.join(root, `sketches/core-loop/tools/${tool}.gd`), "utf8");
    const lists = source.split("\n").filter((line) => /^\t+_write_json\(/.test(line));
    assert.ok(lists.length > 0, tool);
    for (const line of lists) assert.match(line, /"drawn_by": DrawnBy\.words\(\)/, tool);
  }
});

const PROBE = `extends "res://tools/capture_rig.gd"

const AgentPlay := preload("res://src/dev/agent_play.gd")
const EyeFilm := preload("res://tools/eye_film.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	out = OS.get_cmdline_user_args()[0]
	var play := AgentPlay.new()
	play.inbox = out.path_join("play")
	root.add_child(play)
	print("WENT ON ", JSON.stringify({"play": play.is_processing() or play.is_physics_processing(), "rig": _require_out_dir()}))
	play.free()
	quit(2)
	var _begun: bool = EyeFilm.new().setup(null, out.path_join("film"), 1.0)
`;
const engine = engineBehind(resolveGodotBinary());
const noEngine =
  onLinux ||
  (spawnSync("sh", ["-c", "command -v xvfb-run"]).status !== 0 && "no xvfb-run here") ||
  (!existsSync(engine) && `no engine at ${engine}`);

test(
  "a picture tool in the game stops where the engine fell back to OpenGL",
  {
    skip: noEngine,
  },
  () => {
    const local = path.join(root, "artifacts/local");
    mkdirSync(local, { recursive: true });
    const dir = mkdtempSync(path.join(local, "drawn-by-"));
    try {
      writeFileSync(path.join(dir, "probe.gd"), PROBE);
      const ran = spawnSync(
        "xvfb-run",
        [
          ...["-a", "-s", "-screen 0 320x240x24", engine, "--rendering-driver", "opengl3"],
          ...["--audio-driver", "Dummy", "--resolution", "128x72"],
          ...["--path", path.join(root, "sketches/core-loop")],
          ...["--script", path.join(dir, "probe.gd"), "--", path.join(dir, "pictures")],
        ],
        {
          encoding: "utf8",
          timeout: 60_000,
          env: {
            ...process.env,
            ...userDataEnv(path.join(dir, "data")),
            XDG_CONFIG_HOME: path.join(dir, "config"),
            XDG_CACHE_HOME: path.join(dir, "cache"),
          },
        },
      );
      const log = `${ran.stdout}\n${ran.stderr}`;
      const went = /^WENT ON (.*)$/m.exec(log);
      assert.ok(went, log);
      assert.deepEqual(JSON.parse(went[1]), { play: false, rig: false }, log);
      assert.ok(!existsSync(path.join(dir, "pictures/film/film.ndjson")), log);
      assert.match(log, /^agent-play: No picture/m, "agent-play.mjs looks for this line");
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  },
);
