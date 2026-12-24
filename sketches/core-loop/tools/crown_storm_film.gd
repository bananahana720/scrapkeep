extends SceneTree

# Hand-driven Slice 6 proof film and stills for park_crown on Metal:
#   - Visits all 3 secrets from the normal climbing line (no warps, enemies live):
#       1. The Deaf Needle (54, -500) on Landing's east wing
#       2. Ledge Under the Edge (-20, -338) blinking right below thrower_landing's arc -> roll back to (-20, -326)
#       3. The Storm Shelter (112, 520) under the summit's east rim (door banging in the wind)
#   - Saves 1600x900 stills from every deck, each secret's clue as first seen, close-ups, and runner traces when OUT_DIR is set.
#   - With FILM=1 and --write-movie, records one continuous hand-driven run using _g.world.strike_target() just as a player follows lit needles and throwers.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")

const THROWER_LANDING := Vector3(0.0, 22.0, -437.0)
const THROWER_YARD := Vector3(0.0, 53.0, -77.0)
const THROWER_DRUM := Vector3(0.0, 91.0, 233.0)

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
	var phase := "deaf_needle"
	var saw_launch_1 := false
	var saw_launch_2 := false
	var saw_launch_3 := false
	var min_d_yard := 999.0
	var min_d_drum := 999.0
	var last_yard_pow := false
	var last_drum_pow := false
	var last_yard_needle := Vector3.INF
	var last_drum_needle := Vector3.INF
	var grabbed_yard := false
	var grabbed_drum := false
	var wait_yard_s := 0.0
	var wait_drum_s := 0.0
	var yard_radio_hold := 0
	var reach_hold := 0
	var max_steps := 15000
	var done_ok := false

	for step in max_steps:
		_g.run.hp = 999.0
		var pos: Vector3 = _g.player.shown_position()
		var sp: float = _g.player.state.velocity.length()
		var riding: bool = _g.world.ride != null
		var s_target: Vector3 = _g.world.strike_target()

		var d_yard := Vector2(pos.x - THROWER_YARD.x, pos.z - THROWER_YARD.z).length()
		var d_drum := Vector2(pos.x - THROWER_DRUM.x, pos.z - THROWER_DRUM.z).length()
		if pos.z > -325.0 and pos.z < 0.0 and d_yard < min_d_yard:
			min_d_yard = d_yard
			last_yard_pow = _thrower_powered("thrower_yard")
		if pos.z > 40.0 and pos.z < 300.0 and d_drum < min_d_drum:
			min_d_drum = d_drum
			last_drum_pow = _thrower_powered("thrower_drum")

		var target := Vector3.ZERO
		var reach := 10.0
		var want_boost := sp < 20.0
		var want_brake := false

		match phase:
			"deaf_needle":
				target = Vector3(54.0, pos.y, -500.0)
				reach = 9.0
				if _xz_dist(pos, target) <= reach:
					print("STORM_FILM reached deaf_needle step=%d t=%.2fs pos=%s" % [step, step * dt, str(pos)])
					phase = "trace_landing"
			"trace_landing":
				target = Vector3(-14.0, pos.y, -535.0)
				reach = 10.0
				if _xz_dist(pos, target) <= reach:
					print("STORM_FILM reached runner_trace_landing step=%d t=%.2fs pos=%s" % [step, step * dt, str(pos)])
					phase = "align_landing"
			"align_landing":
				target = Vector3(0.0, pos.y, -482.0)
				reach = 9.0
				if _xz_dist(pos, target) <= reach:
					phase = "thrower_landing"
			"thrower_landing":
				target = THROWER_LANDING
				reach = 8.0
				if riding and not saw_launch_1:
					saw_launch_1 = true
					print("STORM_FILM launched thrower_landing step=%d t=%.2fs pos=%s" % [step, step * dt, str(pos)])
					phase = "ride_1"
			"ride_1":
				target = Vector3(-20.0, pos.y, -320.0)
				if not riding and pos.z > -326.0:
					print("STORM_FILM landed on Yard step=%d t=%.2fs pos=%s" % [step, step * dt, str(pos)])
					phase = "yard_edge_radio"
			"yard_edge_radio":
				target = Vector3(-20.0, pos.y, -320.0)
				reach = 11.5
				want_boost = sp < 14.0
				want_brake = _turn_angle(target - pos, _g.player.state.velocity) > deg_to_rad(65.0) and sp > 8.0
				if _xz_dist(pos, target) <= reach or yard_radio_hold > 0:
					yard_radio_hold += 1
					want_boost = false
					want_brake = true
					if yard_radio_hold == 1:
						print("STORM_FILM reached yard_edge_radio step=%d t=%.2fs pos=%s" % [step, step * dt, str(pos)])
					if yard_radio_hold >= 45:
						phase = "yard_strike"
			"yard_strike":
				var y_needle := s_target.is_finite() and s_target.z < -90.0 and s_target.z > -320.0 and _xz_dist(s_target, THROWER_YARD) > 8.0
				if y_needle:
					last_yard_needle = s_target
					wait_yard_s = 0.0
				elif last_yard_needle.is_finite() and _xz_dist(pos, last_yard_needle) < 7.5:
					grabbed_yard = true
					last_yard_needle = Vector3.INF
					print("STORM_FILM grabbed Yard strike step=%d t=%.2fs pos=%s" % [step, step * dt, str(pos)])
				else:
					wait_yard_s += dt
				if riding and not saw_launch_2:
					saw_launch_2 = true
					print("STORM_FILM launched thrower_yard step=%d t=%.2fs pos=%s" % [step, step * dt, str(pos)])
					phase = "ride_2"
				elif pos.z > -68.0:
					target = Vector3(0.0, pos.y, -172.0)
					want_boost = sp < 18.0
					want_brake = _turn_angle(target - pos, _g.player.state.velocity) > deg_to_rad(70.0) and sp > 8.0
				elif grabbed_yard or wait_yard_s >= 22.0:
					if pos.z < -125.0 and absf(pos.x) > 5.0:
						target = Vector3(0.0, pos.y, -112.0)
					else:
						target = THROWER_YARD
					want_boost = sp < 30.0
				elif y_needle:
					target = s_target
					want_boost = sp < 22.0
					if _xz_dist(pos, s_target) < 10.0:
						want_brake = sp > 12.0
				else:
					target = Vector3(0.0, pos.y, -172.0)
					want_boost = _xz_dist(pos, target) > 18.0 and sp < 18.0
					want_brake = _xz_dist(pos, target) <= 18.0 and sp > 4.0
			"ride_2":
				target = Vector3(0.0, pos.y, 138.0)
				if not riding and pos.z > 20.0:
					print("STORM_FILM landed on Drum step=%d t=%.2fs pos=%s" % [step, step * dt, str(pos)])
					phase = "drum_strike"
			"drum_strike":
				var d_needle := s_target.is_finite() and s_target.z > 30.0 and s_target.z < 220.0 and _xz_dist(s_target, THROWER_DRUM) > 8.0
				if d_needle:
					last_drum_needle = s_target
					wait_drum_s = 0.0
				elif last_drum_needle.is_finite() and _xz_dist(pos, last_drum_needle) < 7.5:
					grabbed_drum = true
					last_drum_needle = Vector3.INF
					print("STORM_FILM grabbed Drum strike step=%d t=%.2fs pos=%s" % [step, step * dt, str(pos)])
				else:
					wait_drum_s += dt
				if riding and not saw_launch_3:
					saw_launch_3 = true
					print("STORM_FILM launched thrower_drum step=%d t=%.2fs pos=%s" % [step, step * dt, str(pos)])
					phase = "ride_3"
				elif pos.z > 242.0:
					target = Vector3(0.0, pos.y, 138.0)
					want_boost = sp < 18.0
					want_brake = _turn_angle(target - pos, _g.player.state.velocity) > deg_to_rad(70.0) and sp > 8.0
				elif grabbed_drum or wait_drum_s >= 22.0:
					if pos.z < 185.0 and absf(pos.x) > 5.0:
						target = Vector3(0.0, pos.y, 198.0)
					else:
						target = THROWER_DRUM
					want_boost = sp < 30.0
				elif d_needle:
					target = s_target
					want_boost = sp < 22.0
					if _xz_dist(pos, s_target) < 10.0:
						want_brake = sp > 12.0
				else:
					target = Vector3(0.0, pos.y, 138.0)
					want_boost = _xz_dist(pos, target) > 18.0 and sp < 18.0
					want_brake = _xz_dist(pos, target) <= 18.0 and sp > 4.0
			"ride_3":
				target = Vector3(0.0, pos.y, 430.0)
				if not riding and pos.z > 330.0:
					print("STORM_FILM landed on Summit step=%d t=%.2fs pos=%s" % [step, step * dt, str(pos)])
					phase = "summit_bowl"
			"summit_bowl":
				target = Vector3(0.0, pos.y, 435.0)
				reach = 16.0
				want_boost = sp < 22.0
				if _xz_dist(pos, target) <= reach:
					print("STORM_FILM reached summit_bowl step=%d t=%.2fs pos=%s" % [step, step * dt, str(pos)])
					phase = "storm_shelter"
			"storm_shelter":
				target = Vector3(103.0, pos.y, 516.0)
				reach = 10.0
				want_boost = sp < 20.0
				want_brake = _turn_angle(target - pos, _g.player.state.velocity) > deg_to_rad(70.0) and sp > 10.0
				if _xz_dist(pos, target) <= reach:
					reach_hold += 1
					want_boost = false
					want_brake = true
					if reach_hold == 1:
						print("STORM_FILM reached storm_shelter step=%d t=%.2fs pos=%s" % [step, step * dt, str(pos)])
					if reach_hold >= 90:
						done_ok = true
						break

		var to := target - pos
		var want_yaw := atan2(-to.x, -to.z)
		_g.camera.yaw = rotate_toward(_g.camera.yaw, want_yaw, deg_to_rad(180.0) * dt)
		var hold := {"move": Vector2(0.0, 1.0)}
		if not riding and _g.player.state.grounded:
			if want_brake:
				hold["brake_held"] = true
			elif want_boost:
				hold["boost_held"] = true
		if phase == "storm_shelter" and reach_hold > 0:
			# Turn camera onto the banging hinged door right in front of the shelter box.
			var to_door := Vector3(107.0, pos.y + 2.0, 518.0) - pos
			_g.camera.yaw = rotate_toward(_g.camera.yaw, atan2(-to_door.x, -to_door.z), deg_to_rad(220.0) * dt)
			hold = {"brake_held": true}
		_g.player.source.hold = hold
		if step % 300 == 0:
			print("STORM_FILM step=%d t=%.1fs phase=%s pos=%s v=%.1f s_tgt=%s pow_y=%s pow_d=%s" % [
				step, step * dt, phase, str(pos), sp, str(s_target),
				str(_thrower_powered("thrower_yard")), str(_thrower_powered("thrower_drum"))
			])
		await physics_frame

	_g.player.source.hold = {}
	for _i in 60:
		await physics_frame
	print("STORM_FILM_DONE ok=%s phase=%s min_d_yard=%.2f (pow=%s) min_d_drum=%.2f (pow=%s)" % [
		str(done_ok), phase, min_d_yard, str(last_yard_pow), min_d_drum, str(last_drum_pow)
	])
	quit(0 if done_ok else 1)


func _thrower_powered(id: String) -> bool:
	var tgt: Vector3 = _g.world.strike_target()
	if not tgt.is_finite():
		return false
	if id == "thrower_yard":
		return _xz_dist(tgt, THROWER_YARD) < 4.0
	if id == "thrower_drum":
		return _xz_dist(tgt, THROWER_DRUM) < 4.0
	return false


func _xz_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _turn_angle(to: Vector3, vel: Vector3) -> float:
	var a := Vector2(to.x, to.z)
	var b := Vector2(vel.x, vel.z)
	if a.length() < 0.01 or b.length() < 0.01:
		return 0.0
	return absf(a.angle_to(b))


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
	var y_clue_deaf := float(_g.ctx.terrain.height(6.0, -560.0)) + 7.5
	var y_clue_radio := float(_g.ctx.terrain.height(0.0, -490.0)) + 7.0
	var y_clue_shelter := float(_g.ctx.terrain.height(14.0, 448.0)) + 8.0
	var y_shelter := float(_g.ctx.terrain.height(82.0, 504.0)) + 6.0
	var shots := [
		["deck_landing.png", Vector3(0.0, y_land, -700.0), Vector3(0.0, 40.0, -437.0)],
		["deck_yard.png", Vector3(0.0, y_yard, -290.0), Vector3(0.0, 66.0, -77.0)],
		["deck_drum.png", Vector3(0.0, y_drum, 60.0), Vector3(0.0, 110.0, 233.0)],
		["deck_raft.png", Vector3(-255.0, y_raft, -210.0), Vector3(-175.0, 58.0, -75.0)],
		["deck_summit.png", Vector3(0.0, y_summit, 355.0), Vector3(0.0, 165.0, 470.0)],
		["clue_deaf_needle.png", Vector3(6.0, y_clue_deaf, -560.0), Vector3(54.0, 36.0, -500.0)],
		["clue_under_edge_radio.png", Vector3(0.0, y_clue_radio, -490.0), Vector3(-16.0, 56.0, -338.0)],
		["clue_storm_shelter.png", Vector3(14.0, y_clue_shelter, 448.0), Vector3(106.0, 134.0, 517.0)],
		["secret_deaf_needle.png", Vector3(24.0, 40.0, -530.0), Vector3(54.0, 44.0, -500.0)],
		["secret_under_edge_arc.png", Vector3(0.0, 82.0, -372.0), Vector3(-20.0, 63.0, -338.0)],
		["secret_storm_shelter.png", Vector3(82.0, y_shelter, 504.0), Vector3(106.5, y_shelter - 2.0, 517.5)],
		["runner_trace_landing.png", Vector3(-20.0, 34.0, -552.0), Vector3(0.0, 24.0, -455.0)],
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
			return t.is_ready() and t.tile_count() == t.TILE_COUNT
	return false
