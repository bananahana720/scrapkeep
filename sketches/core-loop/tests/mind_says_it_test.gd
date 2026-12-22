extends SceneTree

# The Mind shows what to do by itself. Its lines are written only for a player who is stuck, and no number or sound word is written over it when it opens or is hit.

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const BossRules := preload("res://src/boss/boss_rules.gd")
const MachineFx := preload("res://src/presentation/machine_fx.gd")
const Objectives := preload("res://src/core/objectives.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("mind_says_it_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.source = Intent.Scripted.new()
	Harness.boot(game)
	Harness.enter_world(game, 3)
	game.run.set_max_hp(100000.0)
	var mod = Harness.module(game, 3)
	while mod.job() != "mind_strike" or not mod.guard_open():
		await physics_frame
	await _lines(game, mod)
	await _hits(game, mod)
	await _behind(mod)
	game.free()
	quit(_t.verdict())


func _words(game) -> String:
	return String(game.hud.objective_reading()["words"])


func _lines(game, mod) -> void:
	var id: String = mod.job()
	_t.eq("in the fight nothing is written", _words(game), "")
	_t.eq("and the row is still known by its id", game.hud.objective_reading()["id"], id)
	var times := 0
	var over_marks := 0
	var said := ""
	for i in Engine.physics_ticks_per_second * 40:
		mod.guard.idle_cycles = 3
		await physics_frame
		var now := _words(game)
		if now != "":
			said = now if said == "" else said
			times += 1
			over_marks += 1 if get_node_count_in_group(Threat.GROUP) > 0 else 0
	mod.guard.idle_cycles = 0
	_t.check("a player who is stuck is told what to do", said != "", said)
	_t.check("for a few seconds in the whole fight", times <= Engine.physics_ticks_per_second * Objectives.StuckLine.SECONDS * 1.5, "%d ticks" % times)
	_t.eq("and never while a mark is on the ground", over_marks, 0)


# A blow on the open machine, first as it is, then with its mark taken off to prove that this would be seen.
func _hits(game, mod) -> void:
	# The game writes no numbers at all; here they are plugged in, so that the machine's own mark is what keeps them off.
	game.presentation.juice.number_sink = Callable(game.hud.damage_numbers, "add")
	_t.eq("nothing is written when it opens and is hit", await _written(game, mod), [])
	mod.warden.remove_meta(BossRules.QUIET_HITS)
	_t.check("without its mark, a number is written", not (await _written(game, mod)).is_empty())
	mod.warden.set_meta(BossRules.QUIET_HITS, true)


func _written(game, mod) -> Array:
	var out := []
	var hits := 0
	for i in 900:
		await physics_frame
		await process_frame
		if mod.guard_open() and i % 30 == 0:
			game.events.enemy_struck.emit(mod.warden, "ram", 60.0)
			# A plain ram takes nothing off the machine; this one carries its damage and has a number.
			game.events.enemy_struck.emit(mod.warden, "synergy", 60.0)
			hits += 1
		for label in game.presentation.find_children("*", "Label3D", true, false):
			if label.is_visible_in_tree() and label.text in MachineFx.WORDS.values() and not label.text in out:
				out.append(label.text)
		for row in game.hud.damage_numbers.shown():
			if row["team"] == "player" and not "number" in out:
				out.append("number")
	_t.check("the machine was hit while open", hits > 2, "%d" % hits)
	return out


func _behind(mod) -> void:
	mod.jump_to_phase(4)
	for i in 300:
		await physics_frame
	var arrow: Node3D = mod.gloves.back_arrow()
	var from := arrow.position * Vector3(1.0, 0.0, 1.0)
	_t.check("an arrow lies behind the last glove", arrow.visible and from.normalized().dot(-mod.gloves.facing) > 0.99, "%s, glove faces %s" % [from, mod.gloves.facing])
	_t.check("and points at the machine", arrow.basis.x.normalized().dot(mod.gloves.facing) > 0.99, "%s" % arrow.basis.x)
