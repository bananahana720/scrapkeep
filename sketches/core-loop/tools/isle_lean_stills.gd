extends SceneTree

# Does somebody who cuts a rope see the mountain tip over? Draws the ball's own camera at each of the three cuts and in
# the seconds after it. Nothing turns the camera for the picture: the pilot looks where the ball flies.
#   OUT_DIR=/abs/dir [CASES=/abs/cases.json] godot --embedded --rendering-driver metal --debug --skip-breakpoints \
#     --ignore-error-breaks --audio-driver Dummy --resolution 1600x900 --fixed-fps 60 \
#     --path sketches/core-loop --script res://tools/isle_lean_stills.gd
# A case: {"name", "at": [x, y, z], "way": degrees, "speed", "climb", "press": seconds or null, "look": [x, y, z] or null,
# "net": true if the ball first goes through the net, "seconds": how long it may take}.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")

const STAGE := 5
# Seconds after the cut. The strip runs on for the Warden's swing.
const LOOKS := [0.0, 0.3, 0.6, 0.9, 1.2, 1.5, 2.0, 2.5, 3.0, 3.5, 4.0, 5.0]
const TELL_EVERY_S := 0.5
const LONG_AT := 1.2
# After the third hit: one picture a second, until the mountain is down and the ball is out.
const END_S := 12
const CASES := [
	{"name": "1_tram", "at": [-46, 106.7, 193], "way": 8.1, "speed": 28, "climb": 5.4, "press": 0.3},
	{"name": "2_east_wheel", "at": [183.5, 90.7, 569.2], "way": -104.9, "speed": 30, "climb": 5.3, "press": 0.3},
	{"name": "3_roost", "at": [-165, 96.7, 330], "way": 29.2, "speed": 28, "climb": 3.5, "press": 0.3},
]
const TURN_RATE := 3.2
const PITCH := -0.30

var _g
var _out := ""
var _thrown := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_out = OS.get_environment("OUT_DIR")
	DirAccess.make_dir_recursive_absolute(_out)
	var cases: Array = CASES
	if OS.has_environment("CASES"):
		cases = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("CASES")))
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
	for i in 600:
		await physics_frame
		if i > 100 and _ground_ready() and is_instance_valid(_g.flow.warden):
			break
	for _i in 60:
		await physics_frame
	var driver = _g.flow.warden.mount_driver
	_g.events.world_fact.connect(func(fact, _at): _thrown = _thrown or fact == "net_throw")
	print("READY warden=%s driver=%s" % [_g.flow.warden.global_position, driver.get_script().resource_path])
	for row: Dictionary in cases:
		await _fly(row, driver)
	print("LEAN_STILLS_DONE out=%s" % _out)
	quit(0)


func _fly(row: Dictionary, driver) -> void:
	var before: int = driver.cuts()
	driver.hits = before
	_thrown = false
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(float(row.way)))
	var at := _vector(row.at)
	if at.y == 0.0:
		at.y = _g.ctx.terrain.height(at.x, at.z) + 1.05
	_g.player.source.hold = {}
	_g.player.reset_to(at, way * float(row.speed) + Vector3.UP * float(row.get("climb", 0.0)))
	_g.camera.snap(way, PITCH)
	var pressed := false
	var ticks := 0
	var cut_at := -1
	var next := 0
	var saved_start := false
	var rate := Engine.physics_ticks_per_second
	while ticks < rate * float(row.get("seconds", 14.0)):
		await physics_frame
		_g.run.hp = 99999.0
		ticks += 1
		var now := float(ticks) / rate
		var p: Vector3 = _g.player.shown_position()
		var v: Vector3 = _g.player.state.velocity
		var ready: bool = _thrown and v.y < 4.0 and p.y > 60.0 if row.get("net", false) else now >= float(row.get("press", 0.0))
		if ready and not pressed and row.get("press") != null:
			pressed = true
			_g.player.source.press = {"jump_pressed": true}
			_g.player.source.hold = {"jump_held": true}
		if not row.get("net", false) or _thrown:
			var look: Vector3 = (_vector(row.look) - p) if row.get("look") != null and cut_at < 0 else v
			look.y = 0.0
			if look.length() > 4.0:
				_g.camera.yaw = rotate_toward(_g.camera.yaw, atan2(-look.x, -look.z), TURN_RATE / rate)
		if row.has("look") and row.look != null and pressed and cut_at < 0:
			_g.player.source.hold = {"jump_held": true, "move": Vector2(0.0, 1.0)}
		elif cut_at >= 0:
			_g.player.source.hold = {}
		if not saved_start and now > 0.3 and not row.get("net", false):
			saved_start = true
			await _save("%s_start" % row.name, driver)
		if cut_at < 0 and ticks % roundi(rate * TELL_EVERY_S) == 0:
			print("PATH %s %.1fs at=%s v=%s gliding=%s" % [row.name, now, p.snappedf(0.1), v.snappedf(0.1), _g.player.kit.gliding])
		if cut_at < 0 and driver.cuts() > before:
			cut_at = ticks
			print("CUT %s at=%s v=%s after=%.2fs" % [row.name, p, v, now])
		if cut_at >= 0:
			var since := float(ticks - cut_at) / rate
			if next < LOOKS.size() and since >= LOOKS[next]:
				await _save("%s_cut%d_%03d" % [row.name, driver.cuts(), roundi(LOOKS[next] * 100.0)], driver)
				if is_equal_approx(LOOKS[next], LONG_AT):
					_tell_long(row.name)
				next += 1
			if driver.hits == driver.FEET.size():
				await _end(row, driver)
				return
			if next == LOOKS.size():
				return
	print("MISS %s ended=%s" % [row.name, _g.player.shown_position()])


# Every long thing that reaches the Warden, for a bar in a picture that nobody can name.
func _tell_long(name: String) -> void:
	var hand: Vector3 = _g.flow.warden.global_position
	for node in root.find_children("*", "GeometryInstance3D", true, false):
		var view := node as GeometryInstance3D
		if not view.is_visible_in_tree():
			continue
		var box: AABB = view.global_transform * view.get_aabb()
		if box.size.length() > 20.0 and box.size.length() < 320.0 and box.grow(6.0).has_point(hand):
			print("LONG %s %s from=%s size=%s" % [name, view.get_path(), box.position.snappedf(0.1), box.size.snappedf(0.1)])


func _end(row: Dictionary, driver) -> void:
	var rate := Engine.physics_ticks_per_second
	for tick in rate * END_S:
		await physics_frame
		_g.run.hp = 99999.0
		var v: Vector3 = _g.player.state.velocity.slide(Vector3.UP)
		if v.length() > 4.0:
			_g.camera.yaw = rotate_toward(_g.camera.yaw, atan2(-v.x, -v.z), TURN_RATE / rate)
		if (tick + 1) % rate == 0:
			var rig := get_first_node_in_group("island_rig")
			await _save("%s_end_%02d" % [row.name, (tick + 1) / rate], driver)
			print("END %ds state=%s ball=%s v=%s tip=%s tilt=%.1f" % [(tick + 1) / rate, _g.flow.state_name(), _g.player.shown_position().snappedf(0.1),
				_g.player.state.velocity.snappedf(0.1), rig.tip_point().snappedf(0.1) if rig != null else "gone", rig.tilt_deg if rig != null else 0.0])
	for plate in _g.world.activities.plates:
		if is_instance_valid(plate) and absf(plate.at.x) < 40.0 and plate.at.y > 560.0:
			print("PLATE note=%s at=%s ground=%.1f" % [plate.note, plate.global_position.snappedf(0.01), _g.ctx.terrain.height(plate.at.x, plate.at.y)])


func _save(name: String, driver) -> void:
	# A headless run draws nothing and still tells where everything is.
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png(_out.path_join(name + ".png"))
	var p: Vector3 = _g.player.shown_position()
	var cam := root.get_viewport().get_camera_3d()
	var hand: Vector3 = _g.flow.warden.global_position if is_instance_valid(_g.flow.warden) else Vector3.INF
	print("STILL %s ball=%s speed=%.1f lean=%.1f sink=%.1f tip=%s warden=%s to_warden=%.0f hits=%d fov=%.0f pitch=%.2f" % [name, p, _g.player.state.velocity.length(),
		driver.island_tilt_deg, driver.island_sink, _tip(), hand, p.distance_to(hand), driver.hits, cam.fov, cam.global_rotation.x])


# Where the mountain's tip stands in the picture, from its middle (0, 0) to its edges (-1 and 1, up is positive).
func _tip() -> String:
	var rig := get_first_node_in_group("island_rig")
	var cam := root.get_viewport().get_camera_3d()
	if rig == null or cam == null or cam.is_position_behind(rig.tip_point()):
		return "behind"
	var size := root.get_viewport().get_visible_rect().size
	var at := cam.unproject_position(rig.tip_point()) / size * 2.0 - Vector2.ONE
	return "(%.2f, %.2f)" % [at.x, -at.y]


static func _vector(from: Array) -> Vector3:
	return Vector3(from[0], from[1], from[2])


func _ground_ready() -> bool:
	for n in root.find_children("Tiles", "", true, false):
		var t = n.get_parent()
		if "map_id" in t and String(t.map_id) == "park_islands":
			return t.is_ready() and t.tile_count() == t.TILE_COUNT
	return false
