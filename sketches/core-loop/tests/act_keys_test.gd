extends SceneTree

# smoke: timeout=300s fixed-fps=60 (every wait is counted in physics frames)

# PLANT --plant-no-act -> [every line that names a move has its key]
# PLANT --plant-keys-stay -> [after a slam the words stand alone]
# PLANT --plant-no-begin -> [the next fight shows it again]

# A line that asks for a slam, a hook or a shot has the key beside it, until the player has done that once in this fight.
# In the great fight of the third park the line stands above the bar for as long as the plate is cracked.
# Evidence limit: the keys the plate, the line and the mark are drawn from, and the room they take, not pixels.

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Floors := preload("res://src/boss/waking_floors.gd")
const Waking := preload("res://src/boss/waking.gd")
const Objectives := preload("res://src/core/objectives.gd")
const ActKeys := preload("res://src/ui/act_keys.gd")
const EdgeMarkers := preload("res://src/ui/edge_markers.gd")
const T := preload("res://tests/support/t.gd")

const MOVES := {"slam": "haul", "hook": "harpoon", "swing": "harpoon", "release": "harpoon", "shoot": "fire"}

var t := T.new("act_keys_test")
var game
var boss


func _initialize() -> void:
	_rows()
	_run.call_deferred()


func _rows() -> void:
	var bare: Array[String] = []
	for id: String in Objectives.ROWS:
		var acts := [] if T.plant_active("--plant-no-act") else Objectives.acts(id)
		for word in Objectives.words(id).to_lower().replace(",", "").split(" "):
			if MOVES.has(word) and not acts.has(MOVES[word]):
				bare.append("%s: %s" % [id, word])
	t.check("every line that names a move has its key", bare.is_empty(), str(bare))
	for step in 3:
		t.eq("a line with steps has the key of its step %d" % step, Objectives.acts("line_fight", step), [["harpoon"], ["harpoon"], ["fire"]][step])
	t.eq("the mark on the skip says how to slam it", Objectives.tag_acts("skip"), ["haul"])


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	Harness.boot(game)
	Harness.enter_world(game, 2)
	boss = Harness.module(game, 2)
	game.run.max_hp = 100000.0
	game.run.hp = 100000.0
	await _ticks(200)
	boss.set_physics_process(false)
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _fight(" at %d Hz" % hz)
	Engine.physics_ticks_per_second = 90
	game.free()
	quit(t.verdict())


func _fight(at: String) -> void:
	game.events.boss_arena_entered.emit()
	var floors: Floors = boss.floors
	floors.leaves.fill(Floors.WHOLE)
	await _stand()
	t.eq("a line that rolling answers has no key" + at, [boss.goal_words(), _plate()], ["Crack a floor plate", []])
	floors.leaves[4] = Floors.CRACK
	await _stand()
	t.eq("the line asks for a slam" + at, boss.goal_words(), Waking.CRACKED_CALL)
	t.eq("on the ground the jump is lit and the slam comes after it" + at, _plate(), [["key_space", true], ["key_ctrl", false]])
	var plate = game.hud.boss_plate
	t.check("the plate has room for both" + at, plate.size.x >= plate.name_width() + ActKeys.width(plate.keys) and plate.size.x == game.hud.boss_plate.rest_size().x, str(plate.size))
	var chip: float = EdgeMarkers.tag_rect(Rect2(0, 0, 40, 40), "SLAM").size.x
	t.check("so has the mark on a thing to slam" + at, chip > EdgeMarkers.tag_rect(Rect2(0, 0, 40, 40), "RAM").size.x + ActKeys.width(plate.keys), "%.0f px" % chip)
	var bare := false
	for i in roundi(Engine.physics_ticks_per_second * 4.0):
		await physics_frame
		bare = bare or _plate().size() != 2
	t.check("they stay for as long as nobody slams" + at, not bare)
	game.player.reset_to(game.player.shown_position() + Vector3.UP * 9.0, Vector3.ZERO)
	await _ticks(6)
	t.eq("in the air the slam is lit" + at, _plate(), [["key_space", false], ["key_ctrl", true]])
	game.events.slammed.emit(game.player.shown_position(), 1.0, 1.0)
	await _stand()
	t.eq("a slam that did nothing to a plate leaves the keys" + at, _plate().size(), 2)
	if not T.plant_active("--plant-keys-stay"):
		boss.slams_counted += 1
	await _stand()
	t.eq("after a slam the words stand alone" + at, [_plate(), boss.goal_words()], [[], Waking.CRACKED_CALL])
	t.check("and the mark too" + at, EdgeMarkers.tag_rect(Rect2(0, 0, 40, 40), "SLAM").size.x < chip)
	if not T.plant_active("--plant-no-begin"):
		game.events.boss_arena_entered.emit()
	await _stand()
	t.eq("the next fight shows it again" + at, _plate().size(), 2)


func _plate() -> Array:
	return game.hud.boss_plate.keys.map(func(cap): return [cap.key, cap.now])


func _stand() -> void:
	game.player.reset_to(boss.arena_center() + Vector3.UP * (boss.floors.floor_height(1) + 1.0) + boss.floors.target(1), Vector3.ZERO)
	await _ticks(60)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame
