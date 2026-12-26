# smoke: solo timeout=300s
extends SceneTree

# What the park's own works leave out must not be missed.
# 1. The free machines round the ball are counted at most every tenth of a second, but at once after a hanging
#    machine was let go, so that two of them never both take the last place.
# 2. The Warden's winch moves in every step near the ball. Far off and at rest it moves at least every twentieth of
#    a second, and as far as it would have in single steps.
# PLANT --plant-deaf -> [60 Hz: at once when a hanging one was let go]: (1) nobody tells the count that a machine was let go
# PLANT --plant-lost -> [60 Hz: it turns as far either way]: (2) the time between two poses is lost

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Winch := preload("res://src/presentation/dam_winch.gd")
const World := preload("res://src/world/world.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const NEAR_Z := -60.0

var _t := T.new("park_works_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_game.ctx.calm = true
	_game.flow.force_warden = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _steps(20)
	var before := Engine.physics_ticks_per_second
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _count(hz)
		await _winch(hz)
	Engine.physics_ticks_per_second = before
	_game.free()
	quit(_t.verdict())


func _steps(n: int) -> void:
	for i in n:
		await physics_frame


func _count(hz: int) -> void:
	var world = _game.world
	if T.plant_active("--plant-deaf"):
		for link in _game.ctx.events.hung_machine_ended.get_connections():
			if link.callable.get_object() == world:
				_game.ctx.events.hung_machine_ended.disconnect(link.callable)
	await _steps(hz)
	var none: int = world.attackers()
	var ball: Vector3 = _game.player.ball_position()
	var late := []
	for how in ["waits", "let go"]:
		var was: int = world.attackers()
		var one = _game.ctx.spawner.spawn_enemy("chaser", ball + Vector3(8.0, 2.0, 8.0))
		if how == "let go":
			_game.ctx.events.hung_machine_ended.emit("", "let_go", ball)
		var steps := 0
		while world.attackers() == was and steps < hz:
			steps += 1
			await physics_frame
		late.append(steps / float(hz))
		one.queue_free()
		await _steps(hz)
		_t.eq("%d Hz, %s: and it is gone from the count again" % [hz, how], world.attackers(), none)
	_t.check("%d Hz: a new machine is counted within a tenth of a second" % hz, late[0] <= World.ATTACKERS_S + 0.001, str(late))
	_t.eq("%d Hz: at once when a hanging one was let go" % hz, late[1], 0.0)


# Everything of the winch that turns by itself, as it stands now.
func _pose(view: Node3D) -> Array:
	return view.find_children("*", "Node3D", true, false).map(func(n: Node3D) -> Transform3D: return n.transform)


# The winch with one line changed: it poses for one step only, however long it waited.
func _faulty_winch() -> GDScript:
	var line := "	pose(w, driver, _waited)"
	_t.eq("the plant finds its line", (Winch as GDScript).source_code.count(line), 1)
	var kind := GDScript.new()
	kind.source_code = (Winch as GDScript).source_code.replace(line, "	pose(w, driver, dt)")
	kind.reload()
	return kind


func _winch(hz: int) -> void:
	var w = _game.flow.warden
	var view = w.get_node_or_null("GateWinch")
	var lost := T.plant_active("--plant-lost")
	if view != null and lost:
		view.free()
		view = null
	if view == null:
		view = _faulty_winch().new() if lost else Winch.new()
		w.add_child(view)
		w.mount_driver.bind_winch(view)
		view.build(w)
	# Both spools hang under the same carriage and turn at a steady pace.
	var ways := {}
	for far in [false, true]:
		var at := Vector3(w.home.x, 0.0, w.home.z + (-Winch.FAR_M * 1.5 if far else NEAR_Z))
		_game.player.reset_to(_game.ctx.terrain.drop_point(at.x, at.z, 1.05), Vector3.ZERO)
		_game.camera.snap(Vector3.FORWARD)
		@warning_ignore("integer_division")
		await _steps(hz / 4)
		_t.check("%d Hz: the Warden rests" % hz, not _game.flow.engaged())
		var still := 0
		var longest := 0
		var moved := 0
		var turned := 0.0
		var was := _pose(view)
		var spool := -1
		for i in hz:
			await physics_frame
			var now := _pose(view)
			if spool < 0:
				for k in now.size():
					if not now[k].basis.is_equal_approx(was[k].basis) and absf(now[k].basis.z.dot(was[k].basis.z) - 1.0) < 1e-6 and now[k].origin == was[k].origin:
						spool = k
						break
			if spool >= 0 and not now[spool].basis.is_equal_approx(was[spool].basis):
				turned += now[spool].basis.x.angle_to(was[spool].basis.x)
				moved += 1
				still = 0
			else:
				still += 1
				longest = maxi(longest, still)
			was = now
		ways[far] = turned
		if far:
			@warning_ignore("integer_division")
			_t.check("%d Hz: far off and at rest it moves in a part of the steps" % hz, moved > 0 and moved <= hz / 2, "%d of %d" % [moved, hz])
			_t.check("%d Hz: but at least every twentieth of a second" % hz, (longest + 1.0) / hz <= Winch.FAR_POSE_S + 0.001, "%d steps still" % longest)
		else:
			_t.check("%d Hz: near the ball it moves in every step" % hz, moved >= hz - 1, "%d of %d" % [moved, hz])
	_t.check("%d Hz: it turns as far either way" % hz, absf(ways[true] - ways[false]) < 0.06, "%.3f and %.3f" % [ways[false], ways[true]])
