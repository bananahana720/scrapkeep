extends SceneTree

# Metal 1600x900 screenshot capture for park_crown (before/after look pass).
# Writes hero_start.png (1s after start, unsteered chase cam), hero_arc1.png (top of
# first thrower arc with Yard terrace below), and 4-way all-round views from key spots.
#   OUT_DIR=/abs/dir godot --embedded --rendering-driver metal --debug --skip-breakpoints \
#     --ignore-error-breaks --audio-driver Dummy --resolution 1600x900 \
#     --path sketches/core-loop --script res://tools/crown_ground_shots.gd

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")

const OUT_DEFAULT := "res://../../artifacts/local/crown-ground-shots"
const SPOTS := [
	["start", 0.0, -700.0],
	["thrower1", 0.0, -455.0],
	["yard", 0.0, -195.0],
	["thrower2", 0.0, -95.0],
	["drum", 0.0, 140.0],
	["thrower3", 0.0, 215.0],
	["raft", -238.0, -180.0],
	["summit", 0.0, 420.0],
]

var _g
var _out := ""
var _prefix := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_out = OS.get_environment("OUT_DIR")
	if _out == "":
		_out = ProjectSettings.globalize_path(OUT_DEFAULT)
	_prefix = OS.get_environment("PREFIX")
	DirAccess.make_dir_recursive_absolute(_out)
	StageLocks.active = false
	seed(1)
	_g = Game.new()
	_g.test_mode = true
	_g.table = "park"
	root.add_child(_g)
	await process_frame
	_g.player.source = Intent.Scripted.new()
	_g.flow.press_start()
	_g.flow.choose_class(0)
	for _i in 20:
		await physics_frame
	_g.ctx.calm = true
	_g.run.set_max_hp(99999.0)
	_g.flow.enter_stage(6, Vector3.ZERO, false)
	for i in 400:
		await physics_frame
		if i > 100 and _ground_ready():
			break
	# Let frames settle and render.
	for _i in 60:
		await physics_frame
	for _i in 6:
		await process_frame

	# 1. Hero start: 1s after start, chase camera untouched.
	var cam: Camera3D = root.get_viewport().get_camera_3d()
	var spire_top := Vector3(0.0, 470.0, 470.0)
	var spire_screen := cam.unproject_position(spire_top) if cam != null else Vector2(-1, -1)
	var vp := root.get_viewport().get_visible_rect().size
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	print("HERO_START cam=%s yaw=%.2f vp=%s spire_top_px=%s spire_y_frac=%.3f draws=%d prims=%d" % [
		str(cam.global_position if cam != null else Vector3.ZERO),
		float(_g.camera.yaw),
		str(vp),
		str(spire_screen),
		spire_screen.y / maxf(vp.y, 1.0),
		draws,
		prims,
	])
	await _save("hero_start.png")

	# 2. Hero arc 1: roll straight down Landing into thrower_landing and snap at arc apex.
	_g.player.source.hold = {"move": Vector2(0.0, 1.0)}
	var launched := false
	var snapped := false
	var prev_vy := 0.0
	for step in 2200:
		_g.run.hp = 99999.0
		await physics_frame
		var vel: Vector3 = _g.player.state.velocity
		var pos: Vector3 = _g.player.ball_position()
		if _g.world.ride != null and not launched:
			launched = true
			print("ARC1_LAUNCH at=%s vel=%s" % [str(pos), str(vel)])
		if launched and not snapped and prev_vy > 0.0 and vel.y <= 0.0:
			snapped = true
			for _f in 3:
				await process_frame
			print("ARC1_APEX at=%s vel=%s draws=%d" % [
				str(pos), str(vel),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			])
			await _save("hero_arc1.png")
			break
		if launched and step > 600 and pos.z > -310.0 and not snapped:
			snapped = true
			await _save("hero_arc1.png")
			break
		prev_vy = vel.y
	if not snapped:
		print("ARC1_FALLBACK pos=%s launched=%s" % [str(_g.player.ball_position()), str(launched)])
		await _save("hero_arc1.png")

	# 3. All-round views (north, east, south, west) from key spots using a temporary shot camera.
	_g.player.source.hold = {}
	var shot_cam := Camera3D.new()
	shot_cam.fov = 70.0
	shot_cam.near = 0.5
	shot_cam.far = 3500.0
	root.add_child(shot_cam)
	shot_cam.current = true
	var mode := OS.get_environment("ALL_ROUND")
	if mode != "0":
		for spot in SPOTS:
			var label: String = spot[0]
			var sx: float = spot[1]
			var sz: float = spot[2]
			var sy: float = float(_g.ctx.terrain.height(sx, sz)) + 6.0
			for dir in [["n", 0.0], ["e", 90.0], ["s", 180.0], ["w", 270.0]]:
				var yaw := deg_to_rad(float(dir[1]))
				var look := Vector3(sin(yaw), -0.08, cos(yaw))
				shot_cam.global_position = Vector3(sx, sy, sz)
				shot_cam.look_at(shot_cam.global_position + look * 40.0, Vector3.UP)
				for _f in 3:
					await process_frame
				await _save("turn_%s_%s.png" % [label, dir[0]])
	shot_cam.queue_free()
	print("CROWN_SHOTS_DONE out=%s" % _out)
	quit(0)


func _ground_ready() -> bool:
	for n in root.find_children("Tiles", "", true, false):
		var t = n.get_parent()
		if "map_id" in t and String(t.map_id) == "park_crown":
			return t.is_ready() and t.tile_count() == t.TILE_COUNT
	return false


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	if img == null:
		printerr("no image for " + name)
		return
	var path := "%s/%s%s" % [_out, _prefix, name]
	img.save_png(path)
	print("saved %s (%dx%d)" % [path, img.get_width(), img.get_height()])
