extends SceneTree

# Nobody is in two places at once (rescue_site.gd): a caged pilot sits in the cage until they have been freed once or
# are driving. After that one of the park's own neighbours sits there. Opening the cage pays the same either way.
# A park that has no neighbour for it stands no cage once it has been opened, and its pilot counts as home.
# The Pit's cage hangs on its counterweight and is tested there.

const ClassDef := preload("res://src/core/class_def.gd")
const AmbientKinds := preload("res://src/core/ambient_kinds.gd")
const RunState := preload("res://src/core/run_state.gd")
const RescueSites := preload("res://src/world/rescue_site.gd")
const Game := preload("res://src/game.gd")
const Ending := preload("res://src/ui/ending_sequence.gd")
const Intent := preload("res://src/movement/intent.gd")

const CAGES := [
	{"stage": 1, "quest": "rivet", "pilot": "runner_gunner", "who": "dam_judge"},
	{"stage": 5, "quest": "isles", "pilot": "tally", "who": "rope_hand"},
]
const GUESTS := {
	"park_dam": {"kind": "weir_keeper", "who": "dam_judge"},
	"park_islands": {"kind": "net_weaver", "who": "rope_hand"},
}

const GREETED_S := 25.0
const QUIET_S := 4.0

var _t := preload("res://tests/support/t.gd").new("cage_guest_test")
var _game
var _rescued: Array = []
# What the neighbours were heard to say.
var _thanks: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.events.rescue_completed.connect(func(quest: String): _rescued.append(quest))
	_game.ctx.lines.director.picked.connect(func(id: String, moment: String):
		if moment == "cage_thanks":
			_thanks.append(id))
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.ctx.calm = true
	_game.world.rescue.guests = func(map: String) -> Dictionary: return GUESTS.get(map, {})
	for row: Dictionary in CAGES:
		await _one(row)
	_game.world.rescue.guests = func(_map: String) -> Dictionary: return {}
	for row: Dictionary in CAGES:
		await _without_a_neighbour(row)
	_game.free()
	quit(_t.verdict())


func _one(row: Dictionary) -> void:
	var def = ClassDef.by_id(row["pilot"])
	var quest: String = row["quest"]
	await _enter(row["stage"], ClassDef.by_id("pylon_engineer"))
	var rescue = _game.world.rescue
	_t.eq("%s, never freed: the pilot sits there" % quest, rescue.guest_in(quest), "")
	_t.check("%s, never freed: drawn as the pilot" % quest, rescue.cage(quest).find_child("RescuedPilot", true, false) != null)

	await _enter(row["stage"], def)
	_expect_guest(quest, "driving")

	_game.ctx.profile.unlock_pilot(def.id)
	var neighbours: Callable = rescue.guests
	rescue.guests = func(_map: String) -> Dictionary: return {}
	await _enter(row["stage"], ClassDef.by_id("pylon_engineer"))
	_t.check("%s, free by another way, no neighbour: the cage still stands to be opened" % quest, rescue.cage(quest) != null)
	_t.check("%s: and its pilot is not home before that" % quest, not Ending.home_pilots(_game).has(def.id), str(Ending.home_pilots(_game)))
	rescue.guests = neighbours

	await _enter(row["stage"], ClassDef.by_id("pylon_engineer"))
	_expect_guest(quest, "freed earlier")

	# Whoever greets the player in a new park has finished: nobody talks over a line.
	# So have the pilot's own first words, which may come behind the greeting and the goal. No machine is about, or a find or a
	# fallen crew brings a card or a word of its own just then.
	var bubble = _game.get_node("Workshop").bubble
	var quiet := 0
	for i in roundi(3.0 * GREETED_S * Engine.physics_ticks_per_second):
		for enemy in get_nodes_in_group("enemy"):
			enemy.free()
		quiet = quiet + 1 if bubble.open_for_line(false) and not _game.ctx.lines.speaking() else 0
		if i > GREETED_S * Engine.physics_ticks_per_second and quiet > QUIET_S * Engine.physics_ticks_per_second:
			break
		await physics_frame
	_rescued.clear()
	_thanks.clear()
	var cage = rescue.cage(quest)
	var ahead: Vector3 = -_game.camera.yaw_basis().z
	ahead = Vector3(ahead.x, 0.0, ahead.z).normalized()
	var ball: Vector3 = cage.global_position - ahead * 5.0
	_game.player.reset_to(_game.ctx.terrain.drop_point(ball.x, ball.z, 1.05), Vector3.ZERO)
	for i in 10:
		await physics_frame
	cage.fire()
	cage.tick(RescueSites.BREAK_SECONDS + 0.1)
	_t.check("%s: no other goal while they say thank you" % quest, rescue.thanking() and _calls() == 0, str(_calls()))
	_t.check("%s: they are out of the cage" % quest, _game.presentation.neighbours.freed() != null and cage.find_child("CageGuest", true, false) == null)
	_t.eq("%s: opening it for a neighbour still completes the rescue" % quest, _rescued, [quest])
	_t.check("%s: nobody thanks before they stand in the open" % quest, _thanks.is_empty(), str(_thanks))
	for i in roundi((RescueSites.THANKS_S + 0.5) * Engine.physics_ticks_per_second):
		await physics_frame
	_t.check("%s: three seconds later the goals are back" % quest, not rescue.thanking() and _calls() > 0, str(_calls()))
	_t.check("%s: and the right one says thank you once, seen by the ball" % quest, _thanks.size() == 1 and _thanks[0].begins_with(row["who"] + "."), str(_thanks))


# Its pilot was let out of it in an earlier run (_one saw to that), and the park has nobody else to sit there.
func _without_a_neighbour(row: Dictionary) -> void:
	var quest: String = row["quest"]
	var opened := ClassDef.unlock_row("rescue:" + quest)
	_t.check("%s: _one opened this cage" % quest, _game.ctx.profile.earned(opened), opened)
	await _enter(row["stage"], ClassDef.by_id("pylon_engineer"))
	_t.check("%s, opened in an earlier run, no neighbour: no cage and no call to it" % quest, _game.world.rescue.cage(quest) == null and _game.world.rescue.waiting().is_empty())
	_t.check("%s: and its pilot is home for the supper" % quest, Ending.home_pilots(_game).has(row["pilot"]), str(Ending.home_pilots(_game)))


# How many places beside the way call the player.
func _calls() -> int:
	return _game.hud.edge_markers.targets().filter(func(target: Dictionary) -> bool: return target.has("activity") or target.has("job_step") or target["kind"] == "rescue_completed").size()


func _expect_guest(quest: String, why: String) -> void:
	var rescue = _game.world.rescue
	var kind: String = rescue.guest_in(quest)
	var world: int = _game.ctx.stages.world_of(_game.ctx.run.stage)
	_t.check("%s, %s: a neighbour of that world sits there" % [quest, why], kind != "" and int(AmbientKinds.row(kind).get("world", 0)) == world, kind)
	var cage = rescue.cage(quest)
	_t.check("%s, %s: the pilot does not" % [quest, why], cage.find_child("RescuedPilot", true, false) == null)
	_t.check("%s, %s: somebody is drawn" % [quest, why], cage.find_child("CageGuest", true, false) != null
		and cage.find_child("CageGuest", true, false).get_child_count() == 1)


# A new run with this pilot, on this stage.
func _enter(stage: int, def) -> void:
	_game.ctx.run.class_def = def
	_game.ctx.run.extra[RunState.FREED_KEY] = []
	_game.events.run_started.emit(def.id)
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in 30:
		await physics_frame
