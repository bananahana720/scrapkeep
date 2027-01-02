import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { softwareVulkanEnv } from "./dev-console.mjs";
import { REPO_ROOT } from "./lib/cli.mjs";
import { engineBehind, resolveGodotBinary, userDataEnv } from "./lib/godot-runtime.mjs";
import { KEEPER } from "./picture-layers.mjs";

// quirk: only a real renderer puts a mesh on a lamp's list, so this draws. The project is its own: a few boxes, a few lamps.
const FAULT = /indexing did not unpair/;
// quirk: the last is a put from a parent's visibility_changed, while the engine still has the children.
const WAYS = ["put", "draw", "parent"];
const SCENE = `extends SceneTree

const PictureLayers := preload("res://${KEEPER}")
const ROUNDS := 3

var boxes: Array[MeshInstance3D] = []
var holder := Node3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position.z = 6.0
	camera.make_current()
	root.add_child(holder)
	for i in 24:
		var box := MeshInstance3D.new()
		box.mesh = BoxMesh.new()
		box.position = Vector3(i % 6 - 3, floorf(i / 6.0) - 2, 0)
		holder.add_child(box)
		boxes.append(box)
	for way in OS.get_cmdline_user_args():
		# The faults go the same way, so each stands under what was tried.
		printerr("WAY ", way)
		await _try(way)
	print("ALL ROUNDS DONE")
	quit()


func _try(way: String) -> void:
	if way == "parent":
		holder.visibility_changed.connect(func() -> void: _put(int(holder.visible)))
	for turn in ROUNDS:
		var lamps: Array[OmniLight3D] = []
		for i in 4:
			var lamp := OmniLight3D.new()
			lamp.omni_range = 20.0
			root.add_child(lamp)
			lamps.append(lamp)
		await _pictures(2)
		_change(way, 0)
		await _pictures(1)
		for lamp in lamps:
			lamp.free()
		await _pictures(1)
		_change(way, 1)


func _change(way: String, layers: int) -> void:
	match way:
		"put":
			_put(layers)
		"draw":
			for box in boxes:
				PictureLayers.draw(box, layers)
		"parent":
			holder.visible = layers > 0


func _put(layers: int) -> void:
	for box in boxes:
		PictureLayers.put(box, layers)


func _pictures(count: int) -> void:
	for i in count:
		await RenderingServer.frame_post_draw
`;

const engine = engineBehind(resolveGodotBinary());
const env = softwareVulkanEnv(process.env);
const hasDriver =
  Boolean(env.VK_DRIVER_FILES || env.VK_ICD_FILENAMES) ||
  ["/usr/share/vulkan/icd.d", "/etc/vulkan/icd.d"].some((folder) => existsSync(folder));
const missing =
  process.platform !== "linux"
    ? "it draws on a screen of its own, which only Linux has"
    : spawnSync("sh", ["-c", "command -v xvfb-run"]).status !== 0
      ? "no xvfb-run here"
      : !existsSync(engine)
        ? `no engine at ${engine}`
        : !hasDriver && "no Vulkan driver here";

const local = path.join(REPO_ROOT, "artifacts", "local");
function draw(ways, helper) {
  mkdirSync(local, { recursive: true });
  const project = mkdtempSync(path.join(local, "picture-layers-"));
  try {
    const home = path.join(project, "home");
    mkdirSync(home);
    mkdirSync(path.join(project, path.dirname(KEEPER)), { recursive: true });
    writeFileSync(path.join(project, KEEPER), helper);
    writeFileSync(path.join(project, "project.godot"), "config_version=5\n");
    writeFileSync(path.join(project, "scene.gd"), SCENE);
    const ran = spawnSync(
      "xvfb-run",
      [
        ...["-a", "-s", "-screen 0 320x240x24", engine, "--rendering-method", "forward_plus"],
        ...["--audio-driver", "Dummy", "--path", project, "--resolution", "128x72"],
        ...["--script", "res://scene.gd", "--", ...ways],
      ],
      { encoding: "utf8", env: { ...env, ...userDataEnv(home) }, timeout: 60_000 },
    );
    const log = `${ran.stdout}\n${ran.stderr}`;
    assert.match(log, /Forward\+/, `it did not draw with Forward+:\n${log}`);
    const tried = new Map(
      log
        .split(/^WAY /m)
        .slice(1)
        .map((part) => [/^\w+/.exec(part)[0], part]),
    );
    return { status: ran.status, log, tried };
  } finally {
    rmSync(project, { recursive: true, force: true });
  }
}

const HELPER = readFileSync(path.join(REPO_ROOT, "sketches", "core-loop", KEEPER), "utf8");
// quirk: the same two functions, changing the layers and nothing else.
const RAW = `extends RefCounted


static func put(view: VisualInstance3D, layers: int) -> void:
	view.layers = layers


static func draw(view: VisualInstance3D, layers: int) -> void:
	RenderingServer.instance_set_layer_mask(view.get_instance(), layers)
`;

test(
  "PictureLayers: every mesh leaves its lamps, whatever changes its layers",
  {
    skip: missing,
  },
  () => {
    const { status, log, tried } = draw(WAYS, HELPER);
    const forgotten = WAYS.filter((way) => FAULT.test(tried.get(way) ?? ""));
    assert.deepEqual(forgotten, [], log);
    assert.doesNotMatch(log, /ERROR/);
    assert.match(log, /ALL ROUNDS DONE/);
    assert.equal(status, 0, log);
  },
);

for (const way of WAYS)
  test(
    `a raw change, ${way}: the engine forgets a mesh, so the test above can see it`,
    {
      skip: missing,
    },
    () => assert.match(draw([way], RAW).log, FAULT),
  );
