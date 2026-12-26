extends SceneTree

# The first machines to hit in the Dam: three at the headworks, in the line a ball rolls from the start with the forward
# key alone, and three on the canal's west bank, for a ball that leaves the headworks to the right.
# In the real game, five times each at 60, 90 and 120 Hz, from RUN_UPS:
# (a) one hook, thrown from five distances and reeled in, bursts at least two of them, and the ball rolls on;
# (b) the first is met 3 to 6 s after the run-up begins, and none of them strikes before.
# (c) with no hook at all, at 90 Hz, at least one bursts and the ball rolls on.
# Planted, for each crew: BESIDE_M beside the line the hook has nobody to go through.
# smoke: solo timeout=560s

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const WorkCrew := preload("res://src/world/work_crew.gd")
const T := preload("res://tests/support/t.gd")

const THROWS_M := [40.0, 34.0, 28.0, 22.0, 16.0]
const RATES := [60, 90, 120]
# Where a ball comes from for each crew and how fast. The headworks one starts at rest where the park starts it.
const RUN_UPS := {
	"headworks_crew": {},
	"bank_crew": {"from": [78, -226], "mps": 15.0},
}
# Out of the hook's catch, "harpoon_lock_deg" either side of the aim, even for the last machine when it is thrown.
const BESIDE_M := 36.0
const RUN_S := 9.0
const PAST_M := 25.0
const ROLLS_ON_MPS := 10.0

var t := T.new("dam_first_crew_test")
var _game
var _crew: Node
var _built: Array[Node] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1)
	StageLocks.active = false
	var usual := Engine.physics_ticks_per_second
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	await process_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.ctx.calm = true
	for i in 150:
		await physics_frame
	var rows: Array = _game.ctx.terrain.map().park.crew_rows
	t.eq("every crew has a run-up here", rows.map(func(row): return String(row.id)), RUN_UPS.keys())
	for row: Dictionary in rows:
		await _meet(row)
	Engine.physics_ticks_per_second = usual
	StageLocks.active = true
	_game.free()
	for crew in _built:
		if is_instance_valid(crew):
			crew.free()
	quit(t.verdict())


func _meet(row: Dictionary) -> void:
	_crew = root.find_child("Crew_" + String(row.id), true, false)
	_built.append(_crew)
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		for throw_m: float in THROWS_M:
			var went: Dictionary = await _roll(row, throw_m)
			t.check("%s, %d Hz, one hook from %.0f m: two or more burst and the ball rolls on" % [row.id, hz, throw_m],
					went.burst >= 2 and went.slowest >= ROLLS_ON_MPS, str(went))
			t.check("%s, %d Hz, one hook from %.0f m: met 3 to 6 s after the start, unstruck" % [row.id, hz, throw_m],
					went.met_s >= 3.0 and went.met_s <= 6.0 and went.struck == 0, str(went))
	Engine.physics_ticks_per_second = 90
	var bare: Dictionary = await _roll(row, -1.0)
	t.check("%s, no hook: at least one bursts and the ball rolls on" % row.id, bare.burst >= 1 and bare.slowest >= ROLLS_ON_MPS, str(bare))
	var beside := row.duplicate(true)
	for at: Array in beside.stand:
		at[0] += BESIDE_M
	var missed: Dictionary = await _roll(beside, 28.0, row)
	t.check("planted: with %s beside the line nobody bursts" % row.id, missed.burst == 0, str(missed))


# One run from the crew's run-up with the forward key held. The hook goes out once the first machine is within `throw_m`.
func _roll(row: Dictionary, throw_m: float, aimed_as := {}) -> Dictionary:
	var player = _game.player
	var host := _crew.get_parent()
	for machine in _crew.machines():
		if machine.body() != null:
			machine.body().queue_free()
	# The world goes on reading the crew it built, so that one is only set aside.
	if _built.has(_crew):
		host.remove_child(_crew)
	else:
		_crew.free()
	# Each roll is a new visit: nobody has been beaten yet.
	_game.ctx.given.begin()
	_crew = WorkCrew.new()
	host.add_child(_crew)
	_crew.setup(_game.ctx, row, false)
	var told := {"burst": 0, "met_s": -1.0, "struck": 0, "slowest": 99.0, "hooked": false}
	var clock := [0.0]
	for machine in _crew.machines():
		machine.ended.connect(func(how: String, _at: Vector3) -> void:
			told.burst += int(how == "killed")
			if told.met_s < 0.0:
				told.met_s = snappedf(clock[0], 0.1))
	var run_up: Dictionary = RUN_UPS[String(row.id)]
	var from: Array = run_up.get("from", _game.ctx.terrain.map().park.spawn.at)
	var first: Array = (aimed_as if not aimed_as.is_empty() else row).stand[0]
	var last: Array = (aimed_as if not aimed_as.is_empty() else row).stand[-1]
	var way := Vector3(last[0] - from[0], 0.0, last[1] - from[1]).normalized()
	player.source.hold = {}
	player.reset_to(Vector3(from[0], _game.ctx.terrain.height(from[0], from[1]) + 1.1, from[1]), way * float(run_up.get("mps", 0.0)))
	_game.camera.snap(way)
	var level: float = _game.camera.pitch
	var ahead: float = _game.camera.yaw
	for i in 5:
		await physics_frame
	var full: float = _game.run.hp
	var pressed := false
	while clock[0] < RUN_S:
		var at: Vector3 = player.shown_position()
		var hold := {"move": Vector2(0, 1)}
		var goal := Vector3(first[0], _game.ctx.terrain.height(first[0], first[1]) + 2.0, first[1])
		var near := at.distance_to(goal)
		if throw_m > 0.0 and near < throw_m + 6.0 and not pressed or player.kit.hooked:
			_look_at(goal)
		else:
			_game.camera.yaw = ahead
			_game.camera.pitch = level
		if near < throw_m and not pressed:
			pressed = true
			player.source.press = {"harpoon_pressed": true}
		if pressed and (player.kit.hooked or not told.hooked) and near < throw_m:
			hold["harpoon_held"] = true
			hold["winch_held"] = player.kit.hooked
			told.hooked = told.hooked or player.kit.hooked
		player.source.hold = hold
		await physics_frame
		clock[0] += 1.0 / Engine.physics_ticks_per_second
		if _game.run.hp < full:
			told.struck += int(told.met_s < 0.0)
			full = _game.run.hp
		if told.met_s >= 0.0:
			told.slowest = minf(told.slowest, snappedf(player.state.velocity.length(), 0.1))
		if at.z > last[1] + PAST_M:
			break
	return told


func _look_at(at: Vector3) -> void:
	var way: Vector3 = (at - _game.camera.global_position).normalized()
	_game.camera.yaw = atan2(-way.x, -way.z)
	_game.camera.pitch = asin(way.y)
