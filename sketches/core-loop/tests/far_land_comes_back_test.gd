extends SceneTree
# smoke: timeout=600s (thirteen visits to the real Crown, headless)

# The last fight borrows the Crown's far land and gives it back. Every way out of that fight leaves the land once under
# its stage, at its place and with the clock towers put away, or gone together with a stage that is gone itself:
# out to the title, the run won, a new try in the arena, a lost run and a new one, on to another park, and the whole
# game freed in the middle of the fight. None of them makes the engine complain.
# Plant, must turn this red: --plant-stray (one more far land is left in the arena's place).
const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const FarLand := preload("res://src/presentation/far_land.gd")
const EndingPlaces := preload("res://src/presentation/ending_places.gd")
const Terrain := preload("res://src/world/terrain.gd")

const DAM := 1
const ISLANDS := 5
const CROWN := 6
const FIGHT_CAP := 90 * 150


class Complaints extends Logger:
	var said: Array[String] = []

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor: bool,
			error_type: int, traces: Array[ScriptBacktrace]) -> void:
		if error_type != Logger.ERROR_TYPE_WARNING:
			var from := traces.map(func(trace: ScriptBacktrace) -> String: return trace.format()).slice(0, 1)
			said.append("%s %s (%s:%d) %s" % [code, rationale, file, line, from])


var t := T.new("far_land_comes_back_test")
var complaints := Complaints.new()
var g


func _initialize() -> void:
	OS.add_logger(complaints)
	_run.call_deferred()


func _run() -> void:
	for threaded: bool in [false, true]:
		Terrain.threaded_in_bot_runs = threaded
		var how := "stages freed %s" % ("a slice at a time" if threaded else "at once")
		await _boot()
		await _to_the_title(how)
		await _new_try(how)
		await _to_the_park_before(how)
		await _to_a_far_park(how)
		await _lost_and_again(how)
		# A win frees no stage, so once is enough.
		if not threaded:
			await _won()
		await _freed(how)
	OS.remove_logger(complaints)
	quit(t.verdict())


func _boot() -> void:
	g = Game.new()
	g.test_mode = true
	g.table = "park"
	root.add_child(g)
	while g.flow == null:
		await physics_frame
	g.ctx.calm = true
	g.flow.victory_lap = false
	g.player.source = Intent.Scripted.new()
	Harness.boot(g)
	await physics_frame


# In the Crown's last fight, with the Crown's own land lent to it.
func _in_the_fight(how: String) -> Node3D:
	g.flow.enter_stage(CROWN, Vector3.ZERO, false)
	await _frames(3)
	var stage: Node3D = g.ctx.terrain.geometry_root(CROWN)
	var land := stage.get_node_or_null(FarLand.NAME) as Node3D
	t.check("%s: the Crown has its far land" % how, land != null)
	g.flow.enter_boss(Vector3.ZERO)
	await _frames(3)
	t.check("%s: the fight has it, with the towers" % how, is_instance_valid(land) and not stage.is_ancestor_of(land)
		and land.is_inside_tree() and _towers(land), str(_lands()))
	if T.plant_active("--plant-stray"):
		FarLand.stand(g, "park_crown", g.ctx.terrain.environment)
	complaints.said.clear()
	return land


func _stands_again(how: String, land) -> void:
	await _frames(3)
	var stage: Node3D = g.ctx.terrain.geometry_root(CROWN)
	var lands := _lands()
	t.check("%s: one far land, under the Crown" % how, lands.size() == 1 and lands[0].get_parent() == stage, str(lands))
	t.check("%s: the same land, at its place, the towers put away" % how, is_instance_valid(land) and stage.is_ancestor_of(land)
		and land.transform == Transform3D.IDENTITY and not _towers(land))
	_quiet(how)


func _gone(how: String, land, left: int) -> void:
	await _frames(20)
	t.check("%s: the land is gone with its stage" % how, not is_instance_valid(land))
	t.eq("%s: far lands left" % how, _lands().size(), left)
	_quiet(how)


func _quiet(how: String) -> void:
	t.eq("%s: the engine says nothing" % how, complaints.said, [] as Array[String])


func _to_the_title(how: String) -> void:
	var land: Node3D = await _in_the_fight("title, " + how)
	g.flow.show_title()
	await _stands_again("title, " + how, land)


func _new_try(how: String) -> void:
	how = "new try, " + how
	var land: Node3D = await _in_the_fight(how)
	g.flow.retry_stage()
	await _frames(3)
	var lands := _lands()
	t.check("%s: the fight has the one land again" % how, g.flow.state_name() == "boss" and lands == [land] and _towers(land), "%s %s" % [g.flow.state_name(), lands])
	g.flow.show_title()
	await _stands_again(how, land)


# The Crown comes after the Islands, so it stays built while the ball is there.
func _to_the_park_before(how: String) -> void:
	how = "the park before, " + how
	var land: Node3D = await _in_the_fight(how)
	g.flow.enter_stage(ISLANDS, Vector3.ZERO, false)
	await _frames(3)
	var crown: Node3D = g.ctx.terrain.geometry_root(CROWN)
	var stages := _lands().map(func(node: Node) -> Node: return node.get_parent())
	t.check("%s: each park has its own land" % how, stages.size() == 2 and crown in stages
		and g.ctx.terrain.geometry_root(ISLANDS) in stages, str(stages))
	t.check("%s: the Crown's is the one it lent" % how, is_instance_valid(land) and land.get_parent() == crown
		and land.transform == Transform3D.IDENTITY and not _towers(land) and not land.is_visible_in_tree())
	_quiet(how)


func _to_a_far_park(how: String) -> void:
	how = "a far park, " + how
	var land: Node3D = await _in_the_fight(how)
	g.flow.enter_stage(DAM, Vector3.ZERO, false)
	t.check("%s: the land is not hung under a stage that goes" % how, not is_instance_valid(land) or land.is_queued_for_deletion())
	await _frames(1)
	var stage: Node3D = g.ctx.terrain.geometry_root(DAM)
	var standing := _lands()
	t.check("%s: only the new park's land stands" % how, standing.size() == 1 and standing[0].get_parent() == stage, str(standing))
	await _gone(how, land, 1)


func _lost_and_again(how: String) -> void:
	how = "lost, " + how
	var land: Node3D = await _in_the_fight(how)
	g.flow.end_run_summary(false)
	await _stands_again(how, land)
	g.flow.new_run()
	await _gone(how + ", new run", land, 1)


func _won() -> void:
	var how := "won"
	var land: Node3D = await _in_the_fight(how)
	g.run.set_max_hp(100000.0)
	var fight: Dictionary = await Harness.fight(g, Harness.module(g, 3), FIGHT_CAP)
	t.check("%s: the Mind falls" % how, fight.defeated, str(fight))
	var frames := 0
	while g.flow.state_name() != "summary" and frames < 60 * 60:
		await physics_frame
		frames += 1
	t.check("%s: the run is won" % how, g.flow.state_name() == "summary" and g.flow.run_won, g.flow.state_name())
	await _stands_again(how, land)


func _freed(how: String) -> void:
	how = "game freed, " + how
	var land: Node3D = await _in_the_fight(how)
	g.free()
	t.check("%s: at once" % how, not is_instance_valid(land))
	await _gone(how, land, 0)


# Every far land there is, but for those on their way out and those of the ending's own pictures. This game has no Camp.
func _lands() -> Array:
	return root.find_children("*", "Node3D", true, false).filter(func(node: Node) -> bool:
		return node.get_script() == FarLand and not _leaves(node) and not node.get_parent() is EndingPlaces)


func _leaves(node: Node) -> bool:
	while node != null:
		if node.is_queued_for_deletion():
			return true
		node = node.get_parent()
	return false


func _towers(land: Node3D) -> bool:
	land.finish()
	var towers := land.find_child("Towers", true, false) as Node3D
	return towers != null and towers.visible


func _frames(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame
