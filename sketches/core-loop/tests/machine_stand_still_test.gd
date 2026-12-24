extends SceneTree
# Verifies both visual grounding fixes in MachineBody:
# 1. chaser and ramp_flipper wheels stay on the ground (<= 0.02 m) while their chassis bobs on springs at rest.
# 2. hooker rocks dynamically on reaction hits without dipping more than 0.05 m into flat ground.
# Planted faults:
#   --plant-wheel-bob  disables wheel pinning (chaser and ramp_flipper fail with ~0.10-0.12 m range).
#   --plant-rock-sink  disables rock lift (hooker fails with ~0.7-0.9 m sink).

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const PictureBody := preload("res://tests/support/picture_body.gd")
const T := preload("res://tests/support/t.gd")

const WHEEL_RANGE_MAX := 0.02
const WHEEL_GAP_MAX := 0.04
const BODY_BOB_MIN := {"chaser": 0.08, "ramp_flipper": 0.06}
const BODY_BONE := {"chaser": "ChaserBody", "ramp_flipper": "RampBody"}
const HOOKER_SINK_MAX := 0.05
const HOOKER_ROCK_MIN_DEG := 10.0
const FOOTPRINT := 1.5
const MACHINE_POINTS := 6000

var _game
var _t := T.new("machine_stand_still_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	EnemyClips.headless = true
	EnemyMotion.headless_idle = true
	MachineBody.plant_wheel_bob = T.plant_active("--plant-wheel-bob")
	MachineBody.plant_rock_sink = T.plant_active("--plant-rock-sink")
	await _boot()
	var terrain = _game.ctx.terrain
	var ball: Vector3 = _game.player.ball_position()
	var flat := _find_flat(terrain, ball, 12)
	_t.check("slice has a flat spot", flat != Vector3.INF, str(flat))
	if flat == Vector3.INF:
		_cleanup()
		quit(_t.verdict())
		return
	for kind in ["chaser", "ramp_flipper"]:
		await _check_wheels_at_rest(kind, flat)
	await _check_hooker_rock(flat)
	_cleanup()
	quit(_t.verdict())


func _cleanup() -> void:
	MachineBody.plant_wheel_bob = false
	MachineBody.plant_rock_sink = false
	EnemyMotion.headless_idle = false
	EnemyClips.headless = false


func _boot() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "slice"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.ctx.rng.seed = 11
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	for i in 3:
		await physics_frame
	_game.player.body().freeze = true
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()


func _slope_at(terrain, x: float, z: float) -> float:
	var e := 0.5
	var dx: float = terrain.height(x + e, z) - terrain.height(x - e, z)
	var dz: float = terrain.height(x, z + e) - terrain.height(x, z - e)
	return rad_to_deg(atan(Vector2(dx, dz).length() / (2.0 * e)))


func _find_flat(terrain, ball: Vector3, min_r := 12) -> Vector3:
	var space := root.world_3d.direct_space_state
	for r in range(min_r, 90, 3):
		for a in 24:
			var x := ball.x + cos(TAU * a / 24.0) * r
			var z := ball.z + sin(TAU * a / 24.0) * r
			var steady := true
			for o in [Vector2.ZERO, Vector2(1.5, 0), Vector2(-1.5, 0), Vector2(0, 1.5), Vector2(0, -1.5)]:
				steady = steady and _slope_at(terrain, x + o.x, z + o.y) < 6.0
			if not steady:
				continue
			var y: float = terrain.height(x, z)
			var ray := PhysicsRayQueryParameters3D.create(Vector3(x, y + 6.0, z), Vector3(x, y - 3.0, z))
			var hit := space.intersect_ray(ray)
			if hit.is_empty() or absf((hit.position as Vector3).y - y) > 0.5:
				continue
			return Vector3(x, y, z)
	return Vector3.INF


func _check_wheels_at_rest(kind: String, at: Vector3) -> void:
	var terrain = _game.ctx.terrain
	var enemy = _game.combat.spawn_enemy(kind, at + Vector3.UP * 1.6)
	enemy.hp = 100000.0
	if "walk_speed" in enemy:
		enemy.walk_speed = 0.0
	if "run_speed" in enemy:
		enemy.run_speed = 0.0
	enemy.target = null
	var skel: Skeleton3D = enemy.machine.skeleton
	var rolls: PackedFloat32Array = MachineBody.stock(kind).rolls
	var body_idx := skel.find_bone(BODY_BONE[kind])
	var wheel_indices := PackedInt32Array()
	for wn in ["WheelFL", "WheelFR", "WheelRL", "WheelRR"]:
		wheel_indices.append(skel.find_bone(wn))
	var wheel_min := PackedFloat32Array()
	var wheel_max := PackedFloat32Array()
	wheel_min.resize(wheel_indices.size())
	wheel_max.resize(wheel_indices.size())
	wheel_min.fill(INF)
	wheel_max.fill(-INF)
	var body_min := INF
	var body_max := -INF
	var max_air := 0.0
	var max_bob := 0.0
	var sampled := 0
	var hz := float(Engine.physics_ticks_per_second)
	var frames := int(round(4.5 * hz))
	var settle := int(round(0.8 * hz))
	for i in frames:
		await physics_frame
		if i < settle or not enemy.is_on_floor() or enemy.machine.clip != "rest":
			continue
		sampled += 1
		max_bob = maxf(max_bob, absf(enemy.idle_offset.y))
		var by := (skel.global_transform * skel.get_bone_global_pose(body_idx).origin).y
		body_min = minf(body_min, by)
		body_max = maxf(body_max, by)
		for wi in wheel_indices.size():
			var w_pos := skel.global_transform * skel.get_bone_global_pose(wheel_indices[wi]).origin
			var wheel_r: float = float(rolls[wheel_indices[wi]])
			var bottom := w_pos.y - wheel_r
			var wg: float = terrain.height(w_pos.x, w_pos.z)
			wheel_min[wi] = minf(wheel_min[wi], bottom - wg)
			wheel_max[wi] = maxf(wheel_max[wi], bottom - wg)
			max_air = maxf(max_air, absf(bottom - wg))
	var worst_range := 0.0
	for wi in wheel_indices.size():
		worst_range = maxf(worst_range, wheel_max[wi] - wheel_min[wi])
	var body_range := body_max - body_min
	_t.check(kind + " sampled calm rest frames", sampled >= int(round(2.5 * hz)), "sampled %d" % sampled)
	_t.check(kind + " wheels stay grounded at rest",
		worst_range <= WHEEL_RANGE_MAX and max_air <= WHEEL_GAP_MAX,
		"wheel range %.4f m, max offset %.4f m, idle_offset peak %.4f m" % [worst_range, max_air, max_bob])
	_t.check(kind + " chassis still bobs on its springs",
		body_range >= BODY_BOB_MIN[kind],
		"body range %.4f m (min %.4f m)" % [body_range, BODY_BOB_MIN[kind]])
	enemy.free()
	await physics_frame


func _check_hooker_rock(at: Vector3) -> void:
	var terrain = _game.ctx.terrain
	var enemy = _game.combat.spawn_enemy("hooker", at + Vector3.UP * 1.6)
	enemy.hp = 100000.0
	enemy.walk_speed = 0.0
	var hz := float(Engine.physics_ticks_per_second)
	var settle := int(round(0.6 * hz))
	for i in settle:
		await physics_frame
	var max_sink := 0.0
	var max_tilt := 0.0
	var worst_line := ""
	var hits := [["reel", Vector3.RIGHT], ["reel", Vector3(0.7, 0.0, 0.7).normalized()], ["stagger", Vector3.FORWARD]]
	var phase_ticks := int(round(0.75 * hz))
	for h in hits.size():
		enemy.react(hits[h][0], hits[h][1])
		for i in phase_ticks:
			await physics_frame
			if not enemy.is_on_floor():
				continue
			var tilt_deg := rad_to_deg(enemy.reaction_pivot.transform.basis.y.angle_to(Vector3.UP))
			max_tilt = maxf(max_tilt, tilt_deg)
			var sink_here := 0.0
			for mi: MeshInstance3D in enemy.find_children("*", "MeshInstance3D", true, false):
				if not mi.is_visible_in_tree() or mi.mesh == null or mi.layers == 0:
					continue
				var faces := PictureBody.points(mi)
				var step := maxi(1, faces.size() / MACHINE_POINTS)
				for v in range(0, faces.size(), step):
					var p := faces[v]
					if Vector2(p.x - enemy.global_position.x, p.z - enemy.global_position.z).length() > FOOTPRINT:
						continue
					sink_here = maxf(sink_here, terrain.height(p.x, p.z) - p.y)
			if sink_here > max_sink:
				max_sink = sink_here
				var ground_y: float = terrain.height(enemy.global_position.x, enemy.global_position.z)
				var skel_y: float = enemy.machine.skeleton.get_bone_global_pose(0).origin.y
				var dp := Vector3.ZERO
				for mi2: MeshInstance3D in enemy.find_children("*", "MeshInstance3D", true, false):
					if mi2.is_visible_in_tree() and mi2.mesh != null and mi2.layers != 0:
						for p2 in PictureBody.points(mi2):
							if Vector2(p2.x - enemy.global_position.x, p2.z - enemy.global_position.z).length() <= FOOTPRINT and terrain.height(p2.x, p2.z) - p2.y >= sink_here - 0.001:
								dp = p2
				var rbt: Vector3 = enemy.machine.skeleton.global_transform.origin
				worst_line = "hit=%s t=%d sink=%.3f m pivTilt=%.1f deg enemy_over=%.3f skel_root_y=%.3f dp_rel=%s dp_g_rel=%.3f skel_o=%s pb=%s clip=%s" % [
					hits[h][0], i, sink_here, tilt_deg, enemy.global_position.y - ground_y, skel_y,
					(dp - enemy.global_position).snappedf(0.01), terrain.height(dp.x, dp.z) - ground_y,
					(rbt - enemy.global_position).snappedf(0.01), enemy.reaction_pivot.transform.basis.get_euler().snappedf(0.01),
					enemy.machine.clip]
	print("HOOKER_ROCK: max_sink=%.4f m, max_tilt=%.1f deg, %s" % [max_sink, max_tilt, worst_line])
	_t.check("hooker still rocks on impact", max_tilt >= HOOKER_ROCK_MIN_DEG, "max tilt %.1f deg" % max_tilt)
	_t.check("hooker sinks at most 5 cm on flat rock", max_sink <= HOOKER_SINK_MAX, worst_line)
	enemy.free()
	await physics_frame
