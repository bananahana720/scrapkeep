extends SceneTree

# Hand-driven Slice 6 proof film and stills for park_crown on Metal:
#   - Visits all 3 secrets from the normal climbing line (no warps, enemies live):
#       1. The Deaf Needle (54, -500) on Landing's east wing
#       2. Ledge Under the Edge (-20, -338) blinking right below thrower_landing's arc -> roll back to (-20, -326)
#       3. The Storm Shelter (112, 520) under the summit's east rim (door banging in the wind)
#   - Saves 1600x900 stills from every deck and each secret when OUT_DIR is set.
#   - Also works with --write-movie for a full continuous hand-driven film (FILM=1).

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")

const WAYPOINTS := [
	["deaf_needle", Vector3(50.0, 32.0, -500.0), 10.0],
	["runner_trace_landing", Vector3(10.0, 26.0, -515.0), 8.0],
	["thrower_landing", Vector3(0.0, 22.0, -437.0), 10.0],
	["yard_edge_radio", Vector3(-20.0, 72.0, -320.0), 10.0],
	["yard_center", Vector3(0.0, 62.0, -195.0), 14.0],
	["thrower_yard", Vector3(0.0, 53.0, -77.0), 10.0],
	["drum_center", Vector3(0.0, 97.0, 140.0), 14.0],
	["thrower_drum", Vector3(0.0, 91.0, 233.0), 10.0],
	["summit_bowl", Vector3(0.0, 129.0, 425.0), 16.0],
	["storm_shelter", Vector3(100.0, 134.0, 514.0), 12.0],
]

var _g
var _out := ""
var _film := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_out = OS.get_environment("OUT_DIR")
	_film = OS.get_environment("FILM") == "1"
	if _out != "":
		DirAccess.make_dir_recursive_absolute(_out)
	StageLocks.active = false
	seed(6)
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
	_g.run.set_max_hp(999.0)
	_g.run.hp = 999.0
	_g.flow.enter_stage(6, Vector3.ZERO, false)
	for i in 400:
		await physics_frame
		if i > 90 and _ground_ready():
			break
	for _i in 45:
		await physics_frame

	if _out != "" and not _film:
		await _capture_deck_stills()
		quit(0)
		return

	var dt := 1.0 / maxf(float(Engine.physics_ticks_per_second), 30.0)
	var wp_idx := 0
	var launched_1 := false
	var saw_arc1 := false
	for step in 7200:
		_g.run.hp = 999.0
		var pos: Vector3 = _g.player.ball_position()
		var sp: float = _g.player.state.velocity.length()
		var riding: bool = _g.world.ride != null
		if wp_idx == 2 and riding and not launched_1:
			launched_1 = true
			print("STORM_FILM launched thrower_landing pos=%s" % str(pos))
		if launched_1 and not saw_arc1 and not riding and pos.z > -325.0:
			saw_arc1 = true
			wp_idx = 3
			print("STORM_FILM landed on Yard, rolling back to radio ledge")
		if wp_idx < WAYPOINTS.size():
			var wp: Array = WAYPOINTS[wp_idx]
			var target: Vector3 = wp[1]
			var reach: float = float(wp[2])
			var to := target - pos
			var want_yaw := atan2(-to.x, -to.z)
			_g.camera.yaw = rotate_toward(_g.camera.yaw, want_yaw, deg_to_rad(150.0) * dt)
			var hold := {"move": Vector2(0.0, 1.0)}
			if not riding and _g.player.state.grounded:
				if sp < 18.0:
					hold["boost_held"] = true
				if wp_idx == 3 and absf(Vector2(to.x, to.z).angle_to(Vector2(_g.player.state.velocity.x, _g.player.state.velocity.z))) > deg_to_rad(70.0):
					hold["brake_held"] = true
			_g.player.source.hold = hold
			if Vector2(pos.x - target.x, pos.z - target.z).length() <= reach and (wp_idx != 2 or launched_1):
				print("STORM_FILM reached %s step=%d pos=%s" % [String(wp[0]), step, str(pos)])
				wp_idx += 1
				if wp_idx >= WAYPOINTS.size():
					break
		if step % 400 == 0:
			print("STORM_FILM step=%d wp=%d pos=%s v=%.1f" % [step, wp_idx, str(pos), sp])
		await physics_frame

	_g.player.source.hold = {}
	for _i in 60:
		await physics_frame
	print("STORM_FILM_DONE wp=%d/%d" % [wp_idx, WAYPOINTS.size()])
	quit(0)


func _capture_deck_stills() -> void:
	var cam := Camera3D.new()
	cam.fov = 68.0
	cam.near = 0.5
	cam.far = 3500.0
	root.add_child(cam)
	cam.current = true
	var y_land := float(_g.ctx.terrain.height(0.0, -700.0)) + 8.0
	var y_yard := float(_g.ctx.terrain.height(0.0, -290.0)) + 8.0
	var y_drum := float(_g.ctx.terrain.height(0.0, 60.0)) + 8.0
	var y_raft := float(_g.ctx.terrain.height(-255.0, -210.0)) + 8.0
	var y_summit := float(_g.ctx.terrain.height(0.0, 355.0)) + 8.0
	var shots := [
		["deck_landing.png", Vector3(0.0, y_land, -700.0), Vector3(0.0, 40.0, -437.0)],
		["deck_yard.png", Vector3(0.0, y_yard, -290.0), Vector3(0.0, 66.0, -77.0)],
		["deck_drum.png", Vector3(0.0, y_drum, 60.0), Vector3(0.0, 110.0, 233.0)],
		["deck_raft.png", Vector3(-255.0, y_raft, -210.0), Vector3(-175.0, 58.0, -75.0)],
		["deck_summit.png", Vector3(0.0, y_summit, 355.0), Vector3(0.0, 165.0, 470.0)],
		["secret_deaf_needle.png", Vector3(24.0, 40.0, -530.0), Vector3(54.0, 44.0, -500.0)],
		["secret_under_edge_arc.png", Vector3(0.0, 82.0, -372.0), Vector3(-20.0, 63.0, -338.0)],
		["secret_storm_shelter.png", Vector3(76.0, 138.0, 496.0), Vector3(110.0, 136.0, 518.0)],
		["runner_trace_landing.png", Vector3(20.0, 34.0, -552.0), Vector3(2.0, 24.0, -455.0)],
		["runner_trace_summit.png", Vector3(-18.0, 146.0, 398.0), Vector3(0.0, 132.0, 478.0)],
	]
	for sh: Array in shots:
		cam.global_position = sh[1]
		cam.look_at(sh[2], Vector3.UP)
		for _f in 5:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_viewport().get_texture().get_image()
		if img != null:
			var path := "%s/%s" % [_out, String(sh[0])]
			img.save_png(path)
			print("saved %s" % path)
	cam.queue_free()


func _ground_ready() -> bool:
	for n in root.find_children("Tiles", "", true, false):
		var t = n.get_parent()
		if "map_id" in t and String(t.map_id) == "park_crown":
			return t.is_ready() and t.tiles.size() == t.TILE_COUNT
	return false
