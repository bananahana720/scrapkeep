extends SceneTree

# The Dam's own moments, in the real park: the Warden's line waits for the ball to be on its floor
# and stays up as the fight starts, a fight with no dent for a long while asks for one hint once no
# machine is left by the ball, and a work crew behind the ball tells what became of it.
# smoke: solo timeout=280s
#
#   --plant-no-floor   the Warden has no floor of its own, so its line comes from the yard

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("story_moments_dam_test")
var _game
var _seen: Array = []
var _said: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1)
	StageLocks.active = false
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	await process_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.ctx.calm = true
	for i in 90:
		await physics_frame
	_game.events.moment_seen.connect(func(moment: String, _detail: Dictionary) -> void: _seen.append(moment))
	await _crew()
	await _warden()
	StageLocks.active = true
	_game.free()
	quit(t.verdict())


func _place(at: Vector3) -> void:
	_game.player.reset_to(Vector3(at.x, _game.ctx.terrain.height(at.x, at.z) + 1.1, at.z), Vector3.ZERO)
	for i in 30:
		await physics_frame


# The ball comes to the crew, touches nothing and is taken past it.
func _crew() -> void:
	var row: Dictionary = _game.ctx.terrain.map().park.crew_rows[0]
	var last: Array = row.stand[-1]
	await _place(Vector3(last[0], 0.0, last[1]))
	t.check("nothing is said of a crew the ball is still at", _seen.is_empty(), str(_seen))
	await _place(Vector3(last[0], 0.0, last[1] + 40.0))
	t.eq("a crew left standing behind the ball is told once", _seen.count("crew_rolled_past"), 1)
	await _place(Vector3(last[0], 0.0, last[1] + 70.0))
	t.eq("and not again", _seen.count("crew_rolled_past"), 1)


func _warden() -> void:
	var bubble = _game.get_node("Workshop").bubble
	var lines = _game.ctx.lines
	var warden: Node3D = _game.flow.warden
	if T.plant_active("--plant-no-floor"):
		warden.remove_meta("intro_within_m")
	_game.presentation.flourish.stop_all()
	bubble.dismiss_exchange()
	bubble.stand_down()
	await _place(warden.home + Vector3(0.0, 0.0, -130.0))
	_game.events.warden_sighted.emit(_game.run.stage)
	for i in 90:
		await physics_frame
	t.check("from the yard the Warden is not introduced", not bubble.text.contains("Warden"), bubble.text)
	await _place(warden.home + Vector3(30.0, 0.0, -90.0))
	_game.presentation.flourish.stop_all()
	for i in 900:
		if bubble.text.contains("Warden"):
			break
		await physics_frame
	t.check("on its floor it is", bubble.visible and bubble.text.contains("Warden"), bubble.text)
	_game.events.warden_engaged.emit(_game.run.stage)
	t.check("and the start of the fight does not cut the line", bubble.visible and bubble.text.contains("Warden"), bubble.text)
	bubble.stand_down()

	# The fight starts as a player starts it: on the yard's ground, looking at the Warden.
	await _place(warden.home + Vector3(0.0, 0.0, -55.0))
	_game.camera.snap(Vector3(0, 0, 1))
	for i in 180:
		if _game.flow.engaged():
			break
		await physics_frame
	t.check("the fight is on", _game.flow.engaged())
	_clear(warden)
	await physics_frame
	lines.director.picked.connect(func(_id: String, moment: String) -> void: _said.append(moment))
	t.check("half a minute without a dent asks for nothing", not _asked_within(lines, 30.0))
	warden.hp -= 1.0
	t.check("a dent starts the wait over", not _asked_within(lines, 30.0))
	var machine: Node3D = _game.ctx.spawner.spawn_enemy("chaser", _game.player.shown_position() + Vector3(8.0, 1.0, 0.0))
	await physics_frame
	await physics_frame
	t.check("not while a machine of its wave is standing", not _asked_within(lines, 15.0))
	machine.queue_free()
	await physics_frame
	await physics_frame
	_clear(warden)
	await physics_frame
	t.check("some forty seconds without a dent, the wave down, asks for the hint", _asked_within(lines, 3.0))


func _asked_within(lines, seconds: float) -> bool:
	var asked := false
	for i in int(seconds * 10.0):
		lines.step(0.1)
		asked = asked or lines.director.is_waiting("warden_dry") or "warden_dry" in _said
	return asked


func _clear(warden: Node3D) -> void:
	for enemy in _game.get("combat").spatial_hash.query_radius(_game.player.shown_position(), 60.0):
		if enemy != warden and "kind" in enemy:
			enemy.queue_free()
