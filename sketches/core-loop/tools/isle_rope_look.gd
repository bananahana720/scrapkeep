extends SceneTree

# How does the whipping rope look to the ball it is thrown at? The ball's own camera on the real bowl, at 14 and at 30 m/s,
# for a ball that boosts and is there before the blow, one the rope is thrown along, and one that jumps. The Warden
# throws nothing by itself. It also runs on a commit from before this file: give its path with --script.
#   OUT_DIR=/abs/new [ABOVE_DIR=/abs/old] godot [--rendering-driver metal] --audio-driver Dummy --resolution 1280x720 --fixed-fps 60 \
#     --path sketches/core-loop --script res://tools/isle_rope_look.gd
# With ABOVE_DIR each case also becomes one sheet, those pictures in the upper row. With COST=1 it draws no pictures and
# prints what a rope costs: GPU time while it lies there, less the time for the same roll with only its lane.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Islands := preload("res://src/combat/warden_islands.gd")

const STAGE := 5
const PITCH := -0.30
const RUN_UP_S := 1.0
const LOOKS := [0.1, 0.5, 0.8, 0.9, 1.0, 1.2]
const EARLY := [0.3, 0.4, 0.5, 0.6, 0.7, 0.9]
# "boost" is the speed the ball has from 0.1 s after the rope was thrown, "jump" when it jumps.
const CASES := [
	{"name": "at14", "string": 1, "from": Vector2(0, 455), "speed": 14.0, "looks": LOOKS},
	{"name": "at30", "string": 1, "from": Vector2(0, 440), "speed": 30.0, "looks": LOOKS},
	{"name": "early", "string": 1, "from": Vector2(0, 440), "speed": 30.0, "boost": 46.0, "looks": EARLY},
	{"name": "along", "string": 0, "from": Vector2(-10, 455), "speed": 24.0, "looks": LOOKS},
	{"name": "jump", "string": 1, "from": Vector2(0, 440), "speed": 30.0, "jump": 0.4, "looks": [0.4, 0.6, 0.8, 0.9, 1.0, 1.2]},
]
const COST_ROUNDS := 12
const SHEET_W := 640

var _g
var _out := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_out = OS.get_environment("OUT_DIR")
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
	_g.run.set_max_hp(99999.0)
	_g.flow.force_warden = true
	_g.ctx.calm = true
	_g.flow.enter_stage(STAGE, Vector3.ZERO, false)
	for i in 900:
		await physics_frame
		if i > 100 and _ground_ready() and is_instance_valid(_g.flow.warden):
			break
	for _i in 60:
		await physics_frame
	var driver = _g.flow.warden.mount_driver
	print("READY driver=%s" % driver.get_script().resource_path)
	if OS.has_environment("COST"):
		await _cost(driver)
	else:
		for row: Dictionary in CASES:
			await _roll(row, driver, true, [])
			if OS.has_environment("ABOVE_DIR"):
				_sheet(row)
	print("ROPE_LOOK_DONE out=%s" % _out)
	quit(0)


# One roll with one rope thrown at it. Pictures, or the GPU time of each frame while the rope lies there.
func _roll(row: Dictionary, driver, with_rope: bool, times: Array) -> void:
	var player = _g.player
	var terrain = _g.ctx.terrain
	var way := Vector3.BACK
	var from := Vector3(row.from.x, 0, row.from.y)
	from.y = terrain.height(from.x, from.z) + 1.05
	player.source.hold = {"move": Vector2(0, 1)}
	player.reset_to(from, way * float(row.speed))
	_g.camera.snap(way, PITCH)
	var speed: float = row.speed
	var mark: Node3D = null
	var next := 0
	var thrown := false
	var measuring := OS.has_environment("COST")
	# Saving a picture can take a tick, so the time is the engine's own count.
	var began := Engine.get_physics_frames()
	while true:
		await physics_frame
		_g.run.hp = 99999.0
		var now := float(Engine.get_physics_frames() - began) / Engine.physics_ticks_per_second - RUN_UP_S
		if row.has("boost") and now > 0.1:
			speed = row.boost
		var v: Vector3 = player.state.velocity
		if now < 0.9:
			player.state.velocity = way * speed + Vector3.UP * v.y
		if row.has("jump") and now >= row.jump and player.source.hold.size() == 1:
			player.source.press = {"jump_pressed": true}
			player.source.hold = {"move": Vector2(0, 1), "jump_held": true}
		if now >= 0.0 and not thrown:
			thrown = true
			mark = Islands.whip_mark(driver.view(), terrain, row.string, player.shown_position(), player.state.velocity)
			if with_rope:
				driver.view().throw_lash(mark.center, mark.dir, terrain, Islands.PLUCK_WARN)
			print("THROW %s at=%s v=%s" % [row.name, player.shown_position().snappedf(0.1), player.state.velocity.snappedf(0.1)])
		if is_instance_valid(mark):
			mark.set_progress(minf(now / Islands.PLUCK_WARN, 1.0))
			if now >= Islands.PLUCK_WARN - 0.001:
				var at: Vector3 = player.shown_position()
				print("BLOW %s ball=%s speed=%.1f hit=%s" % [row.name, at.snappedf(0.1), player.state.velocity.length(), mark.contains(at)])
				var spot: Vector3 = mark.center + mark.dir * clampf((at - mark.center).dot(mark.dir), 0.0, mark.length)
				spot.y = terrain.height(spot.x, spot.z)
				if with_rope and not measuring:
					driver.view().burst("pluck", spot, mark.dir, way, terrain)
				mark.queue_free()
		if measuring:
			if now > 0.45 and now < 0.7:
				times.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
			elif now > 2.0:
				return
		elif next < row.looks.size() and now >= row.looks[next] - 0.001:
			await _save("%s_%03d" % [row.name, roundi(row.looks[next] * 100.0)])
			next += 1
		elif next == row.looks.size() and now > 2.0:
			return


# With and without the rope by turns, so that a machine that warms up or idles down does it to both alike.
func _cost(driver) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	for row: Dictionary in CASES.slice(0, 2):
		var pairs := []
		for round_no in COST_ROUNDS:
			var lane := []
			var rope := []
			await _roll(row, driver, false, lane)
			await _roll(row, driver, true, rope)
			lane.sort()
			rope.sort()
			pairs.append([rope[rope.size() / 2] - lane[lane.size() / 2], lane[lane.size() / 2]])
		pairs.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		print("COST %s: a rope takes %.3f ms (middle half %.3f to %.3f), the frame without it %.2f ms, %d pairs" % [row.name,
				pairs[pairs.size() / 2][0], pairs[pairs.size() / 4][0], pairs[pairs.size() * 3 / 4][0], pairs[pairs.size() / 2][1], pairs.size()])


func _save(name: String) -> void:
	# A headless run draws nothing and still tells where everything is.
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(_out.path_join(name + ".png"))


func _sheet(row: Dictionary) -> void:
	var sheet: Image = null
	for column in row.looks.size():
		for line in 2:
			var folder: String = [OS.get_environment("ABOVE_DIR"), _out][line]
			var picture := Image.load_from_file(folder.path_join("%s_%03d.png" % [row.name, roundi(row.looks[column] * 100.0)]))
			if picture == null:
				continue
			picture.convert(Image.FORMAT_RGB8)
			picture.resize(SHEET_W, SHEET_W * picture.get_height() / picture.get_width(), Image.INTERPOLATE_LANCZOS)
			if sheet == null:
				sheet = Image.create(SHEET_W * row.looks.size(), picture.get_height() * 2, false, Image.FORMAT_RGB8)
			sheet.blit_rect(picture, Rect2i(Vector2i.ZERO, picture.get_size()), Vector2i(column * SHEET_W, line * picture.get_height()))
	if sheet != null:
		sheet.save_jpg(_out.path_join("sheet_%s.jpg" % row.name), 0.9)


func _ground_ready() -> bool:
	for n in root.find_children("Tiles", "", true, false):
		var t = n.get_parent()
		if "map_id" in t and String(t.map_id) == "park_islands":
			return t.is_ready() and t.tiles.size() == t.TILE_COUNT
	return false
