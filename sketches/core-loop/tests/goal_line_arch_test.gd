# smoke: fixed-fps=90 timeout=600s (four parks, a won fight each at three clocks)
extends SceneTree

# After a won fight the goal line asks for a prize arch. Where none is in the picture, because they are still to rise or
# lie behind the ball, some other opening could be taken for the one meant. So the line stays until an arch has been
# in the picture, can be read once more from then on, and goes as ever.
# One park alone: --only=<stage>.
# PLANT --plant-stuck -> [park_dam 60 Hz: once an arch was seen, the line goes], [park_dam 90 Hz: once an arch was seen, the line goes], [park_dam 120 Hz: once an arch was seen, the line goes]
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Objectives := preload("res://src/core/objectives.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const PARKS := [1, 2, 3, 4]
# Past the arches, looking on: all of them lie behind the ball.
const PAST_M := 14.0
const BEFORE_M := 45.0
# Longer than the line stands by itself.
const AWAY_S := 7.0
# From the first sight of an arch the line can be read this long at least, and is gone this long after.
const READ_S := 3.0
const GONE_S := 6.5

var _t := T.new("goal_line_arch_test")
var _game
var _line


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.size = Vector2i(1280, 720)
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.force_warden = true
	_t.check("the words name the prize, not any gate", Objectives.words("roll_gate").contains("prize"), Objectives.words("roll_gate"))
	var only := Array(OS.get_cmdline_user_args()).filter(func(word: String) -> bool: return word.begins_with("--only="))
	for stage: int in PARKS:
		if not only.is_empty() and int(only[0].trim_prefix("--only=")) != stage:
			continue
		for hz: int in RATES:
			Engine.physics_ticks_per_second = hz
			await _park(stage, hz)
	Engine.physics_ticks_per_second = 60
	quit(_t.verdict())


func _park(stage: int, hz: int) -> void:
	var slots: Array = await _won(stage)
	var label := "%s %d Hz" % [_game.ctx.terrain.map().title, hz]
	if not _t.check("%s: the park has arches" % label, not slots.is_empty()):
		return
	var middle: Dictionary = slots[slots.size() >> 1]
	var least := 1.0
	var from := -1.0
	for i in int(AWAY_S * hz):
		_look(middle, PAST_M)
		await physics_frame
		if _up() >= 1.0 and from < 0.0:
			from = i / float(hz)
		if from >= 0.0:
			least = minf(least, _up())
	_t.check("%s: looking away, the line stays" % label, from >= 0.0 and from < 4.0 and least >= 1.0, "from %.1f s on, lowest %.2f" % [from, least])
	var read := 0.0
	for i in int(GONE_S * hz):
		_look(middle, -BEFORE_M)
		if T.plant_active("--plant-stuck"):
			_line.stays = true
		await physics_frame
		read += 1.0 / hz if _up() >= 0.9 else 0.0
	_t.check("%s: with an arch in the picture the line can still be read" % label, read >= READ_S, "%.1f s" % read)
	_t.check("%s: once an arch was seen, the line goes" % label, _up() <= 0.0, "%.2f" % _up())
	for i in hz:
		_look(middle, PAST_M)
		await physics_frame
	_t.check("%s: looking away again does not call it back" % label, _up() <= 0.0, "%.2f" % _up())


func _won(stage: int) -> Array:
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in 1200:
		if _game.run.stage == stage and _game.ctx.terrain.is_ready(stage) and is_instance_valid(_game.flow.warden):
			break
		await physics_frame
	_line = _game.hud.find_children("*", "Control", true, false).filter(func(node: Node) -> bool: return node.has_method("saying") and node.has_method("drawn_words"))[0]
	var slots: Array = _game.ctx.terrain.map().gate_slots
	if slots.is_empty():
		return slots
	for i in 20:
		_look(slots[slots.size() >> 1], PAST_M)
		await physics_frame
	# In a fight as long as a real one the park's own first words are over.
	_game.hud.first_words.begin({}, true)
	_game.flow.unseal()
	return slots


# The ball lies `on` metres past the arch, or before it, and the view goes along the way through it.
func _look(slot: Dictionary, on: float) -> void:
	var way: Vector3 = slot["facing"]
	var at := Vector3(slot["at"].x, 0.0, slot["at"].y) + way * on
	_game.player.reset_to(_game.ctx.terrain.drop_point(at.x, at.z, 1.05), Vector3.ZERO)
	_game.camera.snap(way)


# How clearly the line stands with the words for the arches, from 0 to 1.
func _up() -> float:
	return _line.modulate.a if _line.is_visible_in_tree() and _line.words == Objectives.words("roll_gate") else 0.0
