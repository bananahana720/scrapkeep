# old map: only the rig's other start has one; this tool names the park itself
extends "res://tools/capture_rig.gd"

# Films shots landing in the Dam and writes down what each one moved.
#   godot --path sketches/core-loop --fixed-fps 60 --resolution 1280x720 --write-movie <dir>/x.avi \
#     --script res://tools/shot_force_film.gd -- --out=<absolute dir> --weapon=bolt|held|bomb --target=light|heavy|wall
# `--view=20` turns the picture that many degrees round the ball, so what is hit does not stand behind it.
# `--hits=10` how many, `--hz=90` physics rate, `--class=N` another pilot. Without a display it only measures.
# `--fire=no` does the same without touching the trigger: what the ball does by itself.
# FIRE lines give the frame of each shot, LINE lines what is drawn between gun and contact and where on the picture,
# STONE lines each contact with ground, rock or a thing that breaks, which HIT lines never name.
# HIT lines give the movie frame of each trigger press and of each contact. <weapon>_<target>.json holds the paths.

const STAGE := 1
const SETTLE_MS := 20000
const FLATS := Vector2(163.0, 475.0)
const RANGE_M := 20.0
# The ball rolls slowly past what it shoots at, as a player's does, which also keeps the first-steps hint away.
const ROLL := 5.0
const LEAD_S := 0.75
const AFTER_S := 1.6
const PILOT := {"bolt": 0, "held": 0, "bomb": 2}
# Held fire: the trigger goes as fast as a hand can tap it, which is every gun's fastest fire.
const HELD_S := 1.5
const TAP_S := 0.1
const KINDS := {"light": "chaser", "heavy": "plated_brute"}
# Where the thing that breaks stands, and the side the ball looks at it from.
const PIECES := ["dam_shelf_yard_barricade", "dam_shelf_yard_crates", "dam_relay_shanty"]

var weapon := "bolt"
var target := "light"
var hits := 10
var hz := 90
var pilot := -1
var view_deg := 20.0
var fires := true
var _side: Camera3D
var _rolling := Vector3.ZERO
var drawn := false
var _log: Array = []
var _struck: Array = []


func _initialize() -> void:
	_parse_out_arg()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--weapon="):
			weapon = arg.trim_prefix("--weapon=")
		elif arg.begins_with("--target="):
			target = arg.trim_prefix("--target=")
		elif arg.begins_with("--hits="):
			hits = int(arg.trim_prefix("--hits="))
		elif arg.begins_with("--hz="):
			hz = int(arg.trim_prefix("--hz="))
		elif arg.begins_with("--view="):
			view_deg = float(arg.trim_prefix("--view="))
		elif arg == "--fire=no":
			fires = false
		elif arg.begins_with("--class="):
			pilot = int(arg.trim_prefix("--class="))
	drawn = DisplayServer.get_name() != "headless"
	if not _require_out_dir(false):
		return
	root.size = Vector2i(1280, 720)
	_run.call_deferred()


func _tool_tag() -> String:
	return "shot_force_film"


func _run() -> void:
	seed(280928)
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	await _settle("menu")
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(pilot if pilot >= 0 else int(PILOT[weapon]))
	game.run.set_max_hp(999999.0)
	game.player.source = Intent.Scripted.new()
	Engine.physics_ticks_per_second = hz
	await _settle("the Dam")
	if game.hud.get("first_steps") != null:
		game.hud.first_steps.modulate.a = 0.0
	game.ctx.events.enemy_struck.connect(func(enemy, kind, force):
		_struck.append({"tick": Engine.get_physics_frames(), "frame": Engine.get_process_frames(), "id": enemy.get_instance_id(),
			"kind": kind, "force": force}))
	game.ctx.events.shot_fired.connect(func(gun: String, _from: Vector3, _to: Vector3):
		print("FIRE frame=%d gun=%s" % [Engine.get_process_frames(), gun]))
	var stone: Callable = game.combat.bolts.on_world_hit
	game.combat.bolts.on_world_hit = func(bolt: Dictionary, collider: Object, at: Vector3, normal: Vector3):
		print("STONE frame=%d at=%s off_ball=%.1f" % [Engine.get_process_frames(), at.snapped(Vector3.ONE * 0.01), at.distance_to(game.player.ball_position())])
		stone.call(bolt, collider, at, normal)
	RenderingServer.frame_pre_draw.connect(_note_lines)
	if view_deg != 0.0:
		_side = Camera3D.new()
		game.camera.cam.add_child(_side)
		_side.current = true
		process_frame.connect(_turn_view)
	physics_frame.connect(_roll)
	for shot in hits:
		await _one(shot)
	_write_json(out.path_join("%s_%s_%d.json" % [weapon, target, hz]), {"weapon": weapon, "target": target, "hz": hz, "hits": _log})
	quit(0)


func _note_lines() -> void:
	var eye := root.get_camera_3d()
	if eye == null:
		return
	for line: Dictionary in game.combat.bolts.lines():
		print("LINE frame=%d left=%.2f from=%s to=%s ball=%s" % [Engine.get_process_frames(), line["left"], _on_picture(eye, line["from"]),
			_on_picture(eye, line["to"]), _on_picture(eye, game.player.shown_position())])


func _on_picture(eye: Camera3D, at: Vector3) -> Vector2i:
	return Vector2i(eye.unproject_position(at)) if not eye.is_position_behind(at) else Vector2i(-1, -1)


# The player's own picture, turned about the ball. The aim stays the player's.
func _turn_view() -> void:
	var eye: Camera3D = game.camera.cam
	var ball: Vector3 = game.player.shown_position()
	var round_ball := Transform3D(Basis(Vector3.UP, deg_to_rad(view_deg)), Vector3.ZERO)
	_side.transform = eye.global_transform.affine_inverse() * Transform3D(Basis.IDENTITY, ball) * round_ball \
		* Transform3D(Basis.IDENTITY, -ball) * eye.global_transform
	_side.fov = eye.fov
	_side.near = eye.near
	_side.far = eye.far


func _settle(what: String) -> void:
	var start := Time.get_ticks_msec()
	var wait := SETTLE_MS if drawn else 6000
	while Time.get_ticks_msec() - start < wait:
		await process_frame
	print("CAPTURE settled at %s, frame %d" % [what, Engine.get_process_frames()])


func _one(shot: int) -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	await _ticks(4)
	# Ten different directions over the same ground, so one lucky slope cannot carry a set.
	var heading := Vector3.FORWARD.rotated(Vector3.UP, TAU * float(shot) / float(hits) + 0.35)
	var ball := Vector3(FLATS.x, 0.0, FLATS.y)
	var foes: Array = []
	var aim := Vector3.ZERO
	if target == "wall":
		var place := _wall_place(shot)
		ball = place[0]
		aim = place[1]
		heading = _flat(aim - ball)
	ball.y = game.ctx.terrain.height(ball.x, ball.z) + 1.05
	game.player.reset_to(ball)
	game.camera.snap(heading, -0.12)
	_rolling = Vector3.ZERO
	await _ticks(20)
	if target != "wall":
		var side := heading.cross(Vector3.UP)
		# Every other bomb lands among three, the way a pack comes on.
		var spots := [Vector2(0.0, 0.0)]
		if weapon == "bomb" and shot % 2 == 1:
			spots = [Vector2(0.0, 0.0), Vector2(2.6, 3.4), Vector2(-2.8, 4.2)]
		for i in spots.size():
			var spot: Vector2 = spots[i]
			var at: Vector3 = ball + heading * (RANGE_M + spot.y) + side * spot.x
			var kind := String(KINDS[target]) if i == 0 else "chaser"
			foes.append(game.ctx.spawner.spawn_enemy(kind, game.ctx.terrain.drop_point(at.x, at.z, 1.7)))
	_rolling = Vector3.ZERO if foes.is_empty() else (heading * 0.4 + heading.cross(Vector3.UP)).normalized() * ROLL
	await _seconds(LEAD_S)
	if not foes.is_empty():
		aim = foes[0].global_position
	var paths := {}
	for foe in foes:
		paths[foe.get_instance_id()] = {"kind": foe.kind, "weight": foe.weight, "hp": foe.hp, "at": []}
	_struck.clear()
	var pressed_frame := Engine.get_process_frames()
	var pressed_tick := Engine.get_physics_frames()
	var was: Vector3 = game.player.body().linear_velocity
	var trigger := true
	var speeds: PackedStringArray = []
	var stood: Vector3 = game.player.ball_position()
	var from_yaw: float = game.camera.yaw
	for i in roundi((AFTER_S + float({"bomb": 0.9, "held": HELD_S}.get(weapon, 0.0))) * hz):
		if trigger and i < 10 + (roundi(HELD_S * hz) if weapon == "held" else 0):
			_look_at(aim if foes.is_empty() or not is_instance_valid(foes[0]) else _lead(foes[0]))
		var hold := {}
		if weapon == "held":
			if i >= 10 and i < 10 + roundi(HELD_S * hz) and (i - 10) % roundi(TAP_S * hz) == 0:
				game.player.source.press["fire_pressed"] = true
		elif weapon == "bolt":
			# A tap is one bolt: the smallest thing the gun does.
			hold = {"fire_held": true} if i in [10, 11, 12] else {}
			if i == 10:
				game.player.source.press["fire_pressed"] = true
		else:
			hold = {"fire_held": true} if i >= 10 and i < 20 else {}
			if i == 10:
				game.player.source.press["fire_pressed"] = true
			if i == 20:
				game.player.source.press["fire_released"] = true
		if not fires:
			game.player.source.press.clear()
			hold = {}
		game.player.source.hold = hold
		await physics_frame
		if i % 30 == 0:
			var way: Vector3 = game.player.body().linear_velocity
			speeds.append("%.2f" % way.length())
		for foe in foes:
			if is_instance_valid(foe):
				var p: Vector3 = foe.global_position
				paths[foe.get_instance_id()]["at"].append([i, p.x, p.y, p.z, foe.is_dead()])
	game.player.source.hold = {}
	var now: Vector3 = game.player.body().linear_velocity
	for entry in _struck:
		print("HIT %d frame=%d +%d kind=%s force=%.1f" % [shot, entry["frame"], int(entry["frame"]) - pressed_frame, entry["kind"], entry["force"]])
	print("SPEED %d every 30 ticks: %s, moved %.2f m" % [shot, " ".join(speeds), stood.distance_to(game.player.ball_position())])
	print("SHOT %d frame=%d ball_dv=%.3f yaw_moved=%.4f" % [shot, pressed_frame, (now - was).length(), angle_difference(from_yaw, game.camera.yaw)])
	_log.append({"shot": shot, "frame": pressed_frame, "tick": pressed_tick, "ball": [ball.x, ball.y, ball.z],
		"struck": _struck.duplicate(true), "paths": paths.values()})


func _lead(foe: Node3D) -> Vector3:
	if weapon == "bomb":
		return foe.global_position + Vector3.DOWN * foe.half_height + foe.velocity * 0.6
	return foe.global_position + foe.velocity * 0.12


func _roll() -> void:
	if _rolling != Vector3.ZERO:
		game.player.body().set_velocity_now(Vector3(_rolling.x, game.player.body().linear_velocity.y, _rolling.z))


func _look_at(point: Vector3) -> void:
	for turn in 3:
		var to: Vector3 = point - game.ctx.aim_origin()
		game.camera.yaw = atan2(-to.x, -to.z)
		game.camera.pitch = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -1.2, 1.2)


# Half the shots at things that break, half at the bare rock round the bench.
func _wall_place(shot: int) -> Array:
	if shot % 2 == 0:
		var id: String = PIECES[(shot / 2) % PIECES.size()]
		var box: AABB = game.ctx.destructibles.bounds_of(id)
		var centre := box.get_center()
		return [centre + Vector3(0.0, 0.0, 11.0 + shot * 0.2), centre]
	var space: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state
	var best := {}
	var from := Vector3(FLATS.x, game.ctx.terrain.height(FLATS.x, FLATS.y) + 2.5, FLATS.y)
	for i in 48:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * float(i + shot) / 48.0)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * 90.0, 1))
		if not hit.is_empty() and (hit["normal"] as Vector3).y < 0.5 and (best.is_empty() or from.distance_to(hit["position"]) < from.distance_to(best["position"])):
			best = hit
	if best.is_empty():
		return [from, from + Vector3.FORWARD * 12.0 + Vector3.DOWN * 2.5]
	var at: Vector3 = best["position"]
	var side := _flat(best["normal"]).cross(Vector3.UP)
	return [at + _flat(best["normal"]) * 12.0 + side * (shot - 4.0) * 0.6, at + side * (shot - 4.0) * 0.6]


func _seconds(s: float) -> void:
	await _ticks(roundi(s * hz))
