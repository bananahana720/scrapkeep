extends SceneTree
# guards: src/dev/dev_fight.gd _cmd_hull register_extra
# guards: src/ui/instruments/cog_counter.gd _init

const BallGauge := preload("res://src/ui/ball_gauge.gd")
const RunState := preload("res://src/core/run_state.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Palette := preload("res://src/core/palette.gd")
const CogCounter := preload("res://src/ui/instruments/cog_counter.gd")
const Kit := preload("res://src/ui/instruments/instrument_kit.gd")
const WordBudget := preload("res://src/ui/word_budget.gd")

# Health, armour and money never read as one another (playtest entry 7): health is the arc round
# the heart, armour the plates outside it, money a cog with a number, and none of them needs a word.

var _game
var _frames := 0
var _failures := 0


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _report(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _process(_delta: float) -> bool:
	if _game.flow == null:
		return false
	_frames += 1
	if _frames == 1:
		_game.ctx.calm = true
		_game.player.source = Intent.Scripted.new()
		_game.flow.press_start()
		_game.flow.choose_class(0)
		return false
	if _frames == 2:
		_game.run.armor_mode = true
		return false
	if _frames < 5:
		return false
	var hud = _game.hud
	var gauge = hud._health
	var run: RunState = _game.run
	run.hp = run.max_hp
	run.armor_mode = false
	run.damage(run.max_hp * 0.2, "test")
	run.armor_mode = true
	var screen: Node = hud
	screen._process(0.0)
	# Long after the blow, only what can still be won is lit.
	var dial: BallGauge = gauge
	dial.propagate_call("_process", [3.0])
	_report("the gauge is told what striking back would win", dial.lost().y > dial.fraction, "open to %.2f of %.2f" % [dial.lost().y, dial.fraction])
	var chip = hud._cogs
	var said: Dictionary = WordBudget.count(gauge)
	_report("the gauge says it without a word", int(said["hud"]) == 0, "%s" % [said["items"]])
	_report("the dial carries health and armour at once", gauge.drawn_marks() and gauge.fraction > 0.0 and gauge.armour >= 0.0,
		"arc at %.2f, plates %.2f" % [gauge.fraction, gauge.armour])
	# Money is a cog and a number in the one cream; what sets it apart is the cog, not a colour.
	_report("the purse is a cog in cream", chip.word_colors() == [Palette.LEDGER_CREAM] and chip is CogCounter and Kit.flat("counter_gear") != null, "%s" % [chip.word_colors()])
	print("hud_icon_distinct_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	_game.free()
	quit(0 if _failures == 0 else 1)
	return true
