extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const T := preload("res://tests/support/t.gd")

# Every rail of the six parks a player gets: it lies on what the player sees there, and a sprinting Rivet who rolls
# along it is taken, from both ends, and carried on without a jolt. Cables hang and have a test of their own.
# --park=N looks at one park only.

const RAILS := {1: ["canal_lips", "crest_rail", "pipeline_bridge"], 2: ["wasteway_rails"], 3: ["conveyor_gallery"],
	4: ["bore_rails", "haulage_rails"], 5: [], 6: []}
const SPEED := 14.0
const STEP_M := 2.0
const LOOK_M := 8.0
const RIDE_M := 6.0

var _t := T.new("rails_in_reach_test")
var _game
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	var def: Resource = ClassDef.by_id("runner_gunner")
	_game.run.class_def = def
	_game.player.fit_class(def)
	for stage: int in RAILS:
		if _asked() in [0, stage]:
			await _park(stage)
	quit(_t.verdict())


func _asked() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--park="):
			return int(arg.get_slice("=", 1))
	return 0


func _park(stage: int) -> void:
	if stage > 1:
		_game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in 60:
		await physics_frame
	var kit = _game.combat.get_node("RivetKit")
	var rails: Array = kit.map_rails().filter(func(r): return r["kind"] != "zip")
	var ids := rails.map(func(r): return r["id"])
	ids.sort()
	_t.eq("park %d has its rails" % stage, ids, RAILS[stage])
	for rail in rails:
		_lies_there(stage, rail)
		await _ride(stage, kit, rail, rail["from"], rail["to"])
		await _ride(stage, kit, rail, rail["to"], rail["from"])


# From above, the first solid thing along the whole rail is the rail.
func _lies_there(stage: int, rail: Dictionary) -> void:
	var space: PhysicsDirectSpaceState3D = _game.get_world_3d().direct_space_state
	var from: Vector3 = rail["from"]
	var to: Vector3 = rail["to"]
	var count := ceili(from.distance_to(to) / STEP_M)
	var highest := -INF
	var lowest := INF
	for i in count + 1:
		var at := from.lerp(to, float(i) / count)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * LOOK_M, at + Vector3.DOWN * LOOK_M, 1))
		var above: float = at.y - hit["position"].y if not hit.is_empty() else INF
		highest = maxf(highest, above)
		lowest = minf(lowest, above)
	_t.check("park %d: %s lies on what is there" % [stage, rail["id"]], lowest >= -0.5 and highest <= 2.0,
		"%.2f to %.2f m above it, %.0f m long" % [lowest, highest, from.distance_to(to)])


func _ride(stage: int, kit, rail: Dictionary, from: Vector3, to: Vector3) -> void:
	var player = _game.player
	var way := (to - from).normalized()
	var flat := Vector3(way.x, 0.0, way.z).normalized()
	player.fit_class(ClassDef.by_id("runner_gunner"))
	_source.press = {}
	_source.hold = {}
	for i in 60:
		player.reset_to(from + way * 1.5 + Vector3.UP * 1.05)
		await physics_frame
	player.reset_to(from + way * 1.5 + Vector3.UP * 1.05, way * SPEED)
	_source.press = {"shift_pressed": true}
	_source.hold = {"shift_held": true}
	var taken := false
	var bend := 0.0
	var slowest := INF
	var far := 0.0
	for i in 45:
		await physics_frame
		_source.press = {}
		taken = taken or (not kit.rail_ride.is_empty() and kit.rail_ride["hit"]["id"] == rail["id"])
		if taken and far < minf(RIDE_M, from.distance_to(to) - 4.0):
			bend = maxf(bend, rad_to_deg(flat.angle_to(player.planar_velocity())))
			slowest = minf(slowest, player.planar_velocity().length())
		far = maxf(far, (player.ball_position() - from).dot(way))
	var label := "park %d: %s from %s" % [stage, rail["id"], "its start" if from == rail["from"] else "its end"]
	_t.check(label + " takes a sprinting ball", taken, "%.1f m on" % far)
	_t.check(label + " carries it straight on", far >= minf(RIDE_M, from.distance_to(to) - 4.0) and bend <= 5.0 and slowest >= SPEED * 0.9,
		"%.1f m, bend %.1f, slowest %.1f" % [far, bend, slowest])
