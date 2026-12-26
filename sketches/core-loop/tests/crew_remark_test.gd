# PLANT --plant-over-warning -> [no remark while a warning is up]
# smoke: fixed-fps=90 timeout=240s
extends SceneTree

# A crew at its trade is overheard: its remark is said from the ball's side of the park, in the real
# run and through the rules for whose turn it is, and never while a warning lies on the ground.

const T := preload("res://tests/support/t.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

const SEED := 11
# The camp, the hello and the first cards have the screen before anybody else does.
const SETTLE_TICKS := 2300
const LISTEN_TICKS := 100
const CLEAR_TICKS := 400

var _t := T.new("crew_remark_test")
var _game
var _lines
var _said: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.run.run_seed_override = SEED
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	# The pilot's own first line would be said before any remark.
	ClearScreen.openings_heard(_game)
	_game.run.set_max_hp(99999.0)
	_game.ctx.calm = true
	await _ticks(SETTLE_TICKS)
	_lines = _game.find_child("Lines", true, false)
	var director = _lines.director
	director.picked.connect(func(_id: String, moment: String): _said.append(moment))
	var mark := _warning()
	await _overhear(director)
	_t.check("no remark while a warning is up", _said.is_empty(), str(_said))
	mark.queue_free()
	# What waited behind the warning may be said now too.
	await _ticks(CLEAR_TICKS)
	await _overhear(director)
	_t.check("a crew at its trade is heard once the ground is clear", _said.has("pack_idle") and _said.has("pack_work"), str(_said))
	_game.free()
	quit(_t.verdict())


# Machines whose trades have lines, one after the other, each to a chooser that owes nobody a rest
# and has said its hello before.
func _overhear(director) -> void:
	for kind in ["chaser", "lobber", "plated_brute", "ramp_flipper"]:
		for moment in ["pack_idle", "pack_work"]:
			# The line before is read to its end.
			for i in CLEAR_TICKS * 2:
				if not _lines.speaking():
					break
				await physics_frame
			await _ticks(2)
			director.start_run(SEED, 1, director.heard)
			_game.events.emit_signal(moment, kind, _game.player.shown_position() + Vector3(20.0, 0.0, 0.0))
			await _ticks(LISTEN_TICKS)


func _warning() -> Node3D:
	var mark := Hazard.new()
	mark.commit_annulus("test_mark", Threat.Type.INSTANT, _game.player.shown_position(), Vector2(0.0, 4.0), 0.0, 600.0, 1.0)
	_game.world.add_child(mark)
	if T.plant_active("--plant-over-warning"):
		mark.remove_from_group(Threat.GROUP)
	else:
		_t.check("the warning is one of the game's own", mark.is_in_group(Threat.GROUP))
	return mark


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame
