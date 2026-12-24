extends SceneTree

# Hand-driven start-to-summit film capture for park_crown on Metal (no warps, enemies live).
# Rolls smoothly from spawn (Landing) through all three throwers onto the summit bowl
# looking up at the Crown Spire. Pair with --write-movie and --fixed-fps 30.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")

const TARGETS := [
	Vector3(0.0, 22.0, -437.0),
	Vector3(0.0, 53.0, -77.0),
	Vector3(0.0, 91.0, 233.0),
	Vector3(0.0, 128.0, 470.0),
]

var _g


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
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
	# Enemies stay live; give generous HP only so the film finishes cleanly.
	_g.run.set_max_hp(999.0)
	_g.run.hp = 999.0
	_g.flow.enter_stage(6, Vector3.ZERO, false)
	for i in 400:
		await physics_frame
		if i > 90 and _ground_ready():
			break
	# Pause 1.5s at spawn so the viewer reads the first frame ("climb!").
	for _i in 45:
		await physics_frame

	var dt := 1.0 / maxf(float(Engine.physics_ticks_per_second), 30.0)
	var settled_frames := 0
	for step in 4500:
		_g.run.hp = 999.0
		var pos: Vector3 = _g.player.ball_position()
		var target := _target_for(pos)
		var to := target - pos
		var want_yaw := atan2(-to.x, -to.z)
		_g.camera.yaw = rotate_toward(_g.camera.yaw, want_yaw, deg_to_rad(140.0) * dt)
		var hold := {"move": Vector2(0.0, 1.0)}
		# Gently boost on the flat runs if speed dips below 20 m/s.
		var sp: float = _g.player.state.velocity.length()
		if _g.world.ride == null and _g.player.state.grounded and sp < 20.0:
			hold["boost_held"] = true
		_g.player.source.hold = hold
		await physics_frame
		if pos.distance_to(TARGETS[3]) < 78.0 and _g.player.state.grounded:
			settled_frames += 1
			if settled_frames > 90:
				print("CROWN_FILM_ARRIVED step=%d pos=%s" % [step, str(pos)])
				break
		if step % 300 == 0:
			print("CROWN_FILM step=%d pos=%s v=%.1f ride=%s" % [
				step, str(pos), sp, "yes" if _g.world.ride != null else "no"])
	_g.player.source.hold = {}
	for _i in 30:
		await physics_frame
	print("CROWN_FILM_DONE")
	quit(0)


func _target_for(pos: Vector3) -> Vector3:
	for i in 3:
		if pos.z < TARGETS[i].z - 3.0:
			return TARGETS[i]
	return TARGETS[3]


func _ground_ready() -> bool:
	for n in root.find_children("Tiles", "", true, false):
		var t = n.get_parent()
		if "map_id" in t and String(t.map_id) == "park_crown":
			return t.is_ready() and t.tile_count() == t.TILE_COUNT
	return false
