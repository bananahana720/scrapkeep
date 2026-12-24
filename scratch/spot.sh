#!/bin/bash
# Where the lens stands and what covers the ball at two places of the Sinkhole. Nothing is drawn.
# From the root of a checkout: bash scratch/spot.sh   (results in $CLOUD_OUT, or artifacts/local/spot)
set -u
R="$(cd "$(dirname "$0")/.." && pwd)"; cd "$R"
export HOME="$R/artifacts/local/spot-home"
export XDG_DATA_HOME="$HOME" XDG_CONFIG_HOME="$HOME" XDG_CACHE_HOME="$HOME"
OUT="${CLOUD_OUT:-$R/artifacts/local/spot}"; case "$OUT" in /*) ;; *) OUT="$R/$OUT";; esac
G="${GODOT_BIN:-godot}"; P="$R/sketches/core-loop"
mkdir -p "$HOME" "$OUT"
[ -d "$P/.godot/imported" ] || "$G" --headless --path "$P" --import > "$OUT/import.log" 2>&1
cat > "$P/tools/spot_check.gd" <<'SCRIPT_END'
extends SceneTree
# The camera at three Wardens, one side of a before/after row. --place=flume|lamp|dam --out=/abs/dir, or --place=sheet --before= --after= --out=file.
const Highdraft := preload("res://src/presentation/highdraft_scenery.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SIZE := Vector2i(640, 360)
var game
var told := {}
var seen := {}
class Last extends Node:
	var job := Callable()
	func _init() -> void: process_priority = 4096
	func _process(_d: float) -> void:
		if job.is_valid(): job.call()
var last := Last.new()
func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.contains("="): told[arg.get_slice("=", 0).trim_prefix("--")] = arg.substr(arg.find("=") + 1)
	_run.call_deferred()
func _run() -> void:
	if told.place == "sheet":
		_sheet()
		quit()
		return
	DirAccess.make_dir_recursive_absolute(told.out)
	root.add_child(last)
	await call("_" + told.place)
	print("DONE %s" % told.place)
	quit()
func _start(stage: int) -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null: await process_frame
	Highdraft.hook(game.ctx, false)
	game.player.source = Intent.Scripted.new()
	game.ctx.calm = true
	seed(16427)
	game.flow.force_warden = true
	game.flow.press_start()
	game.flow.choose_class(0)
	if stage > 1: game.flow.enter_stage(stage, Vector3.ZERO, false)
	game.run.set_max_hp(99999.0)
	var ter = game.ctx.terrain
	var waited := 0
	while not (ter.is_ready(stage) and ter.rows_ready(stage)) and waited < 60000:
		await process_frame
		waited += 1
	print("READY %s after %d pictures" % [ter.is_ready(stage) and ter.rows_ready(stage), waited])
	for i in 30: await process_frame
	game.flow.wake_warden()
	for i in 60: await process_frame
func _shot(label: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_LANCZOS)
	image.save_png(told.out.path_join(label + ".png"))

const NearLens := preload("res://src/combat/near_lens.gd")
const HordeCover := preload("res://src/combat/horde_cover.gd")
const SPOTS := [
	["post", Vector3(-77.40, -79.94, -392.25), Vector3(-4.9, 8.5, -3.0), -123.2, 3.9],
	["red", Vector3(-82.24, -79.82, -396.61), Vector3(-4.9, 8.6, 3.5), -163.2, 3.9]]
var shapes := {}
func _spot() -> void:
	await _start(4)
	await _jump("jump", 0.0)
	await _jump("jump-again", 0.0)
	await _jump("jump-higher", 2.8)
	for spot: Array in SPOTS:
		for turned in [false, true]:
			var yaw: float = deg_to_rad(spot[3]) if not turned else PI - deg_to_rad(spot[3])
			var ahead := Vector3.FORWARD.rotated(Vector3.UP, yaw)
			for held in [true, false]:
				var name := "%s-%s-%s" % [spot[0], "b" if turned else "a", "held" if held else "moves"]
				var body: RigidBody3D = game.player.body()
				body.freeze = false
				game.player.reset_to(spot[1], Vector3.ZERO if held else spot[2])
				game.camera.snap(ahead, deg_to_rad(spot[4]))
				for i in 46:
					if held:
						body.freeze = true
						body.global_position = spot[1]
					game.run.hp = game.run.max_hp
					await process_frame
					if held and i == 45 or not held and i in [1, 6, 12, 20, 30, 45]:
						_tell(name, i)
						await _shot("%s-%02d" % [name, i])
				body.freeze = false
# The jump of the drive log: 30 rows a second, so two pictures a row. Row 2568 is picture 0, the black one 2576 is 16, 2605 is 74.
func _path(i: int, more: float) -> Vector3:
	var from := Vector3(-76.7, -80.1, -391.8)
	var at := Vector3(-77.4, -79.94, -392.25)
	if i <= 16: return from.lerp(at, i / 16.0)
	var t := (i - 16) / 60.0
	return at + Vector3(-4.9, 8.5 + more, -3.0) * t + Vector3.DOWN * 4.75 * t * t
func _jump(name: String, more: float) -> void:
	var body: RigidBody3D = game.player.body()
	body.freeze = false
	game.player.reset_to(_path(0, more), Vector3.ZERO)
	game.camera.snap(Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(-123.2)), deg_to_rad(3.9))
	for i in range(-60, 64):
		var at := _path(maxi(i, 0), more)
		body.global_position = at
		body.linear_velocity = (_path(i + 1, more) - at) * 60.0 if i >= 0 else Vector3.ZERO
		game.camera.yaw = deg_to_rad(lerpf(-123.2, -163.2, clampf((i - 12) / 24.0, 0.0, 1.0)))
		game.camera.pitch = deg_to_rad(3.9)
		game.run.hp = game.run.max_hp
		await process_frame
		if i == -1 or i >= 0 and i % 2 == 0:
			await _dark(name, i)
			_tell(name, i, i in [-1, 0, 8, 12, 14, 16, 18, 20, 24, 30, 36, 44, 60])
# How much of the drawn picture is as good as black, in all and round the middle.
func _dark(name: String, i: int) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_LANCZOS)
	image.save_png(told.out.path_join("%s-%03d.png" % [name, i]))
	var all := 0
	for y in range(20, 360, 4):
		for x in range(0, 640, 4): all += int(image.get_pixel(x, y).get_luminance() < 0.07)
	var cam: Camera3D = game.camera.cam
	var ball: Vector3 = game.player.shown_position()
	print("PIC %s %03d black %.0f%% lens %s dist %.2f ball %s on screen %s" % [name, i, all * 100.0 / (85 * 160), cam.global_position.snappedf(0.01), cam.global_position.distance_to(ball), ball.snappedf(0.01), cam.unproject_position(ball).snappedf(1.0) if cam.is_position_in_frustum(ball) else "OUT"])
func _tell(name: String, i: int, long := true) -> void:
	var cam: Camera3D = game.camera.cam
	var eye := cam.global_position
	var ball: Vector3 = game.player.shown_position()
	var space := root.world_3d.direct_space_state
	var solid := []
	for off: Vector3 in [Vector3.ZERO, cam.global_basis.x * 0.75, -cam.global_basis.x * 0.75, cam.global_basis.y * 0.75, -cam.global_basis.y * 0.75]:
		var q := PhysicsRayQueryParameters3D.create(eye, ball + off, 1)
		q.exclude = [game.player.body().get_rid()]
		q.hit_back_faces = true
		var hit := space.intersect_ray(q)
		solid.append("-" if hit.is_empty() else str(hit.collider.get_path()).right(70))
	print("SPOT %s %02d ball %s lens %s dist %.2f above ball %.2f yaw %.1f pitch %.1f clear %.2f solid %s" % [name, i, ball.snappedf(0.01), eye.snappedf(0.01), eye.distance_to(ball), eye.y - ball.y, rad_to_deg(game.camera.yaw), rad_to_deg(game.camera.pitch), eye.y - game.ctx.terrain.height(eye.x, eye.z), solid])
	var c = game.camera
	var reach := eye.distance_to(ball) * 0.85
	# How much of the view something solid takes up nearer than the ball, and which.
	var ways: Array[Vector3] = []
	var who := {}
	for row in 9:
		for col in 16:
			var way := cam.project_ray_normal(Vector2((col + 0.5) / 16.0, (row + 0.5) / 9.0) * cam.get_viewport().get_visible_rect().size)
			ways.append(way)
			var ray := PhysicsRayQueryParameters3D.create(eye, eye + way * reach, 1)
			ray.exclude = [game.player.body().get_rid()]
			var hit := space.intersect_ray(ray)
			if not hit.is_empty():
				var body_name := str(hit.collider.get_path()).right(60)
				who[body_name] = who.get(body_name, 0) + 1
	var taken := {}
	var ahead := -cam.global_basis.z
	var rows := []
	for part: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		if not part.is_visible_in_tree() or part.layers == 0 or game.player.is_ancestor_of(part): continue
		if part is GPUParticles3D or part is CPUParticles3D: continue
		var mesh: Mesh = part.mesh if part is MeshInstance3D else null
		var places := [part.global_transform]
		if part is MultiMeshInstance3D and part.multimesh != null:
			mesh = part.multimesh.mesh
			places = []
			if (part.global_transform * part.get_aabb()).grow(1.0).intersects_segment(eye, ball) == null and not (part.global_transform * part.get_aabb()).grow(3.0).has_point(eye): continue
			for k in part.multimesh.instance_count: places.append(part.global_transform * part.multimesh.get_instance_transform(k))
		if mesh == null: continue
		for place: Transform3D in places:
			var box: AABB = place * mesh.get_aabb()
			if box.size.length() > 250.0: continue
			var near := eye.clamp(box.position, box.end).distance_to(eye)
			var on_line := box.grow(0.6).intersects_segment(eye, ball) != null
			var in_view := box.grow(0.1).intersects_segment(eye, eye + ahead * 8.0) != null
			if not on_line and not (near < 2.5) and not in_view: continue
			if not shapes.has(mesh): shapes[mesh] = mesh.generate_triangle_mesh()
			var tri: TriangleMesh = shapes[mesh]
			if tri == null: continue
			var into := place.affine_inverse()
			var count := 0
			for k in ways.size():
				if not tri.intersect_segment(into * eye, into * (eye + ways[k] * reach)).is_empty():
					count += 1
					if not game.combat.near_lens.hides(part): taken[k] = true
			var over := 0
			for off: Vector3 in [Vector3.ZERO, cam.global_basis.x * 0.75, -cam.global_basis.x * 0.75, cam.global_basis.y * 0.75, -cam.global_basis.y * 0.75]:
				over += int(not tri.intersect_segment(into * eye, into * (ball + off * 0.98)).is_empty())
			if count == 0 and over == 0: continue
			var paint: Material = part.material_override if part.material_override != null else mesh.surface_get_material(0)
			var stands := false
			var up: Node = part
			var hull := part.is_in_group(HordeCover.HULL_GROUP)
			while up != null:
				stands = stands or up.is_in_group(NearLens.STANDS)
				up = up.get_parent()
			rows.append([count, "%d%% of view, ball points %d/5, lens to box %.2f, box %s, %s, stand %s hull %s hides %s covers %s shadow %d fade %s next %s paint %s" % [count * 100 / 144, over, near, box, str(part.get_path()).right(130), stands, hull, game.combat.near_lens.hides(part), game.combat.view_cover.covers(part), part.cast_shadow, paint.distance_fade_mode if paint is BaseMaterial3D else "-", paint.next_pass != null if paint != null else "-", paint.shader.resource_path if paint is ShaderMaterial and paint.shader != null else paint]])
	print("COVER %s %03d drawn parts before the ball %d%% of the view, solid %d%% %s, ground passes %.2f, stone %.2f, in wall %s, rib %.2f" % [name, i, taken.size() * 100 / 144, who.values().reduce(func(a, b): return a + b, 0) * 100 / 144, who, c.passes_ground(), c.stone_behind(), c.stands_in_wall(), c.passes_rib()])
	if not long: return
	rows.sort_custom(func(a, b): return a[0] > b[0])
	for row in rows.slice(0, 7): print("   ", row[1])
SCRIPT_END
git rev-parse HEAD > "$OUT/state.txt"
"$G" --headless --audio-driver Dummy --fixed-fps 60 --path "$P" -s res://tools/spot_check.gd -- --place=spot --out="$OUT/pictures" > "$OUT/full.log" 2>&1
echo "exit $?" >> "$OUT/state.txt"
grep -A7 "^READY\|^SPOT\|^COVER\|^DONE\|SCRIPT ERROR\|Parse Error" "$OUT/full.log" | grep "^READY\|^SPOT\|^COVER\|^DONE\|^    \|SCRIPT ERROR\|Parse Error" > "$OUT/spot.txt"
cat "$OUT/state.txt"; grep -c "^SPOT" "$OUT/spot.txt"; grep "^COVER jump \|ERROR\|^DONE" "$OUT/spot.txt" | head -50
grep -q "^DONE" "$OUT/full.log"
