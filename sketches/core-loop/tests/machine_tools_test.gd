extends SceneTree
# smoke: fixed-fps=90 timeout=300s
# Every real attack of the third world's crew machines, once in the machine and once in the body it replaced:
# what the old one put into the world is there with the new one, and no line reads a part that is gone.

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const T := preload("res://tests/support/t.gd")

# The attacks of each kind, and the thing it must have out in the world during each.
const ATTACKS := {
	"line_cutter": {"line": "CutterRing", "boomerang": "CutterRing"},
	"anchor_crew": {"jerk": "CableView", "tow": "CableView"},
	"kite_drone": {"dive": "", "slipstream": "SlipstreamWake"},
	"ballast_heavy": {"slam": "", "counter_tug": "Stake"},
	"gap_net": {"single": "BattenStay", "shock_net": "BattenStay"},
}
# Parts of the old bodies that have another name now, or that belong to the old body alone.
const RENAMED := {"CutterDisc": "CutterRing"}
const OLD_BODY_ONLY := ["DeckContact"]
# The ball's own things, the ring of its hook and what flies off it when it is hit. They come and go beside any enemy.
const OF_THE_BALL := ["Starboard", "Port", "Accretion", "Juice", "HeroChunks_chunk_small", "SynergyRing"]
const LOOK_EVERY := 5
const START := Vector2(-45.0, -40.0)
const AWAY := {"line_cutter": 14.0, "anchor_crew": 10.0, "kite_drone": 12.0, "ballast_heavy": 5.0, "gap_net": 9.0}
const LONGEST_S := 8.0

var t := T.new("machine_tools_test")
var plant := T.plant_active("--plant-lost-tools")
var game
var hz := 90
var errors := Errors.new()


class YardGame extends Game:
	func _chosen_table():
		return YardTable


class Errors extends Logger:
	var seen: Array[String] = []

	func _log_error(function: String, file: String, line: int, code: String,
			rationale: String, _editor_notify: bool, error_type: int,
			_traces: Array[ScriptBacktrace]) -> void:
		if error_type == Logger.ERROR_TYPE_SCRIPT:
			seen.append("%s:%d %s %s %s" % [file.get_file(), line, function, code, rationale])


func _initialize() -> void:
	SimClock.ticks = true
	EnemyClips.headless = true
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _boot() -> void:
	game = YardGame.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null or game.camera == null or game.presentation == null:
		await physics_frame
	var yard = Yard.hook(game, "one_hooker")
	while yard.pack.is_empty():
		await physics_frame
	yard.set_physics_process(false)
	hz = Engine.physics_ticks_per_second
	game.player.source = Intent.Scripted.new()
	game.run.set_max_hp(99999.0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float): pass


func _ground(x: float, z: float) -> Vector3:
	return game.ctx.terrain.drop_point(x, z, 1.05)


func _spawn(kind: String):
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	await _frames(roundi(hz * 0.2))
	game.player.reset_to(_ground(START.x, START.y))
	var at := _ground(START.x, START.y + float(AWAY[kind]))
	var unit = game.combat.spawn_enemy(kind, at + Vector3.UP * 0.2)
	unit.hp = 100000.0
	unit.max_hp = 100000.0
	await _frames(4)
	if kind == "ballast_heavy":
		# The yard has no rim, and without one it lies beached and never pulls.
		unit.beached = false
		# Its stake goes in on the side away from the ball, which would break it out.
		unit.rim = {"at": unit.global_position, "dir": Vector3.FORWARD}
	return unit


func _start(unit, attack: String) -> void:
	match attack:
		"tow":
			game.player.reset_to(_ground(START.x, START.y), Vector3(20.0, 0.0, 0.0))
			unit.take_in_tow()
			return
		"line":
			unit.follow_up_due = true
	if "next_attack" in unit:
		unit.next_attack = attack
	unit.prime_attack()


# What it shows outside its body: name of the nearest node that has one.
func _outside(unit, before: Dictionary) -> Dictionary:
	var out := {}
	for view: VisualInstance3D in game.find_children("*", "VisualInstance3D", true, false):
		if not view.is_visible_in_tree() or before.has(view.get_instance_id()) and not unit.is_ancestor_of(view):
			continue
		var loose: bool = not unit.visual_root().is_ancestor_of(view)
		var label := ""
		var node: Node = view
		while node != game and node != unit:
			loose = loose or node is Node3D and node.top_level
			if label == "" and not String(node.name).begins_with("@"):
				label = String(node.name)
			node = node.get_parent()
		label = RENAMED.get(label, label).rstrip("_0123456789")
		if loose and label != "" and not label in OF_THE_BALL:
			out[label] = view.global_position.distance_to(unit.global_position)
	return out


func _attack(unit, attack: String) -> Dictionary:
	var before := {}
	for view in game.find_children("*", "VisualInstance3D", true, false):
		before[view.get_instance_id()] = true
	_start(unit, attack)
	var seen := {}
	var began := attack == "tow"
	var over := 0
	for tick in roundi(LONGEST_S * hz):
		await physics_frame
		# What it threw out may still be seen for a moment after its blow.
		if began and unit.phase != unit.Phase.LIVE:
			over += 1
		if unit.phase == unit.Phase.LIVE or attack == "tow" and unit.towing() or began and over <= LOOK_EVERY:
			began = true
			if tick % LOOK_EVERY != 0:
				continue
			var out := _outside(unit, before)
			for label in out:
				seen[label] = maxf(float(seen.get(label, 0.0)), out[label])
		elif began:
			break
	seen["began"] = began
	return seen


func _kind(kind: String, machine_on: bool) -> Dictionary:
	MachineBody.enabled = machine_on
	var found := {}
	for attack: String in ATTACKS[kind]:
		var unit = await _spawn(kind)
		if machine_on:
			t.check("%s stands there as a machine" % kind, unit.machine != null)
		found[attack] = await _attack(unit, attack)
		# Beaten in the middle of the next one.
		_start(unit, attack)
		for tick in roundi(LONGEST_S * hz):
			await physics_frame
			if not is_instance_valid(unit) or unit.phase == unit.Phase.LIVE or unit.has_method("towing") and unit.towing():
				break
		await _frames(6)
		if is_instance_valid(unit):
			unit.take_damage(1.0e9)
		await _frames(hz)
	return found


func _run() -> void:
	await _boot()
	for kind: String in ATTACKS:
		var old := await _kind(kind, false)
		errors.seen.clear()
		OS.add_logger(errors)
		var now := await _kind(kind, true)
		OS.remove_logger(errors)
		for attack: String in ATTACKS[kind]:
			var want: String = ATTACKS[kind][attack]
			if plant:
				now[attack].erase(want)
			t.check("%s: %s really happens in both bodies" % [kind, attack], old[attack].began and now[attack].began)
			var lost: Array = old[attack].keys().filter(func(label): return not now[attack].has(label) and not label in OLD_BODY_ONLY)
			t.check("%s: %s leaves nothing out that the old body showed" % [kind, attack], lost.is_empty(), "lost %s; old %s; now %s" % [lost, old[attack], now[attack]])
			t.check("%s: %s shows its %s" % [kind, attack, want], want == "" or now[attack].has(want), str(now[attack]))
		t.check("%s runs without a script error" % kind, errors.seen.is_empty(), str(errors.seen.slice(0, 3)))
	MachineBody.enabled = true
	game.free()
	quit(t.verdict())
