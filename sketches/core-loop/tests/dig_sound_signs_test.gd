extends SceneTree
# smoke: timeout=300s
# guards: src/combat/lamp_swarm.gd _commit

# What the Dig's machines and falls say by sound is there to be seen for as long as it sounds: each one is played for
# real in the yard, and its sign is looked for on every tick from the sound's start to the blow.
# PLANT --plant-no-sign -> [its lane lies on the ground from the sound to the dive]: nothing that is drawn is found

@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "untyped_declaration")

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const FoleyAudio := preload("res://src/presentation/foley_audio.gd")
const WindupRows := preload("res://src/presentation/windup_rows.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const WarningGap := preload("res://src/world/events/warning_gap.gd")
const CaveIns := preload("res://src/world/events/cave_ins.gd")
const Roster := preload("res://src/combat/roster.gd")

# The yard's flat, empty ground.
const MIDDLE := Vector2(0.0, -40.0)
const WINDUPS := {"burrower": Vector3(10.0, 0.0, 3.0), "drill_crew": Vector3(9.0, 0.0, 2.0), "lamp_swarm": Vector3(9.0, 0.0, 2.0)}
const WAIT_S := 14.0


class YardGame extends Game:
	func _chosen_table():
		return YardTable


var game
var t := T.new("dig_sound_signs_test")
var ball := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _boot()
	for kind: String in WINDUPS:
		await _windup(kind)
	await _formation()
	await _prop()
	await _cave_in()
	game.free()
	quit(t.verdict())


func _boot() -> void:
	game = YardGame.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null or game.camera == null or game.presentation == null:
		await physics_frame
	var yard = Yard.hook(game, "one_chaser", 11)
	while yard.pack.is_empty():
		await physics_frame
	yard.set_physics_process(false)
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.run.set_max_hp(99999.0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	ball = game.ctx.terrain.drop_point(MIDDLE.x, MIDDLE.y, 1.05)
	await _fresh()
	ball = game.player.ball_position()


func _fresh() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	game.presentation.vfx.clear()
	game.player.reset_to(ball)
	for i in 30:
		await physics_frame
	root.remove_meta(WarningGap.LAST_META)


func _at(offset: Vector3) -> Vector3:
	var at := ball + offset
	at.y = game.ctx.terrain.height(at.x, at.z) + 1.0
	return at


func _seen(view) -> bool:
	return not T.plant_active("--plant-no-sign") and view is Node3D and is_instance_valid(view) and view.is_visible_in_tree()


func _started(sound: String, mark: int) -> bool:
	return game.presentation.audio.cues_since(mark).any(func(cue): return cue[1] == sound and cue[2] == "now")


func _glyph(shape: String) -> bool:
	return not T.plant_active("--plant-no-sign") and game.presentation.vfx.sign_up(shape, EventKinds.role_color("hazard"))


# The glyph of the wind-up comes with its sound, and it or the mark on the ground stands until the blow.
func _windup(kind: String) -> void:
	await _fresh()
	var row: Dictionary = WindupRows.ROWS[kind]
	var mark: int = game.presentation.audio.cue_log_total
	var unit = game.combat.spawn_enemy(kind, _at(WINDUPS[kind]))
	unit.hp = 100000.0
	var sounded := false
	for i in int(WAIT_S * Engine.physics_ticks_per_second):
		await physics_frame
		if _started(row["sound"], mark):
			sounded = true
			break
	if not t.check("%s winds up and is heard" % kind, sounded, row["sound"]):
		return
	t.check("%s: its sign comes with the sound" % kind, _glyph(row["shape"]), row["shape"])
	var ticks := 0
	var bare := 0
	var lasts := minf(unit.warn_seconds, SfxBank.stream(row["sound"]).get_length())
	while ticks < int(lasts * Engine.physics_ticks_per_second) - 2:
		ticks += 1
		bare += int(not _glyph(row["shape"]) and not _seen(unit.telegraph()))
		await physics_frame
	t.check("%s: and something shows it all the time it sounds" % kind, ticks > 10 and bare == 0, "%d of %d ticks bare" % [bare, ticks])


func _formation() -> void:
	await _fresh()
	var drone = game.combat.spawn_enemy("swarm_remnant", _at(Vector3(16.0, 3.0, 0.0)))
	var swarm = drone.swarm
	var sound := String(Roster.row("swarm_remnant")["tag"])
	var mark: int = game.presentation.audio.cue_log_total
	for i in int(WAIT_S * Engine.physics_ticks_per_second):
		await physics_frame
		if swarm.state == swarm.State.LOCKED and _started(sound, mark):  # gone-name-ok
			break
	if not t.check("the formation locks and is heard", swarm.state == swarm.State.LOCKED and _started(sound, mark), sound):  # gone-name-ok
		return
	var ticks := 0
	var bare := 0
	while swarm.state == swarm.State.LOCKED:  # gone-name-ok
		ticks += 1
		bare += int(not _seen(swarm.lane()))
		await physics_frame
	t.check("its lane lies on the ground from the sound to the dive", ticks > 10 and bare == 0, "%d of %d ticks bare" % [bare, ticks])


func _prop() -> void:
	await _fresh()
	var crew = game.combat.spawn_enemy("prop_crew", _at(Vector3(14.0, 0.0, 0.0)))
	for i in 10:
		await physics_frame
	await _fall("the prop", crew.knock_prop(), "prop_crew_strain")


func _cave_in() -> void:
	await _fresh()
	var caves := CaveIns.new()
	caves.world = game.world
	game.world.add_child(caves)
	await _fall("the cave-in", caves.surface_at(_at(Vector3(14.0, 0.0, 0.0))), "cave_in_rumble")
	caves.free()


# The ground is marked where the rock comes down, from the tick the sound starts to the landing.
func _fall(label: String, fall: Node3D, sound: String) -> void:
	if not t.check(label + " comes down", fall != null):
		return
	var landed := [false]
	fall.landed.connect(func(_crushed, _hit): landed[0] = true)
	var ticks := 0
	var bare := 0
	var early := 0
	for i in 6 * Engine.physics_ticks_per_second:
		await physics_frame
		if landed[0] or not is_instance_valid(fall):
			break
		var heard: bool = not root.find_children("Foley_" + sound, "AudioStreamPlayer3D", true, false).is_empty()
		ticks += int(heard)
		bare += int(heard and not _seen(fall.hazard))
		early += int(heard and fall.hazard == null)
	t.check(label + " is heard", ticks > 10 and FoleyAudio.stream(sound) != null, "%d ticks" % ticks)
	t.check(label + ": its mark lies there all the while", ticks > 0 and bare == 0 and early == 0, "%d of %d ticks bare" % [bare, ticks])
