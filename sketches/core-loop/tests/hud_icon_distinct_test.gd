extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Palette := preload("res://src/core/palette.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const WordBudget := preload("res://src/ui/word_budget.gd")

# Health, armour and money never read as one another (playtest entry 7): health is the needle on
# the dial, armour the plates round its rim, money a cog in steel, and none of them needs a word.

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
	var chip = hud._cogs
	var said: Dictionary = WordBudget.count(gauge)
	_report("the gauge says it without a word", int(said["hud"]) == 0, "%s" % [said["items"]])
	_report("the dial carries health and armour at once", gauge.drawn_marks() and gauge.fraction > 0.0 and gauge.armour >= 0.0,
		"needle at %.2f, plates %.2f" % [gauge.fraction, gauge.armour])
	var mass_color: Color = EventKinds.color("scrap_collected")
	# W1-21: the chip wears the cog's steel, off Brindle's brass (VISUAL-LANGUAGE palette table).
	_report("chip wears the cog's steel", chip.COLOR == Palette.STEEL and chip.COLOR != mass_color and chip.COLOR != Palette.BRASS,
		"chip %s, steel %s, mass %s" % [chip.COLOR.to_html(), Palette.STEEL.to_html(), mass_color.to_html()])
	print("hud_icon_distinct_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	_game.free()
	quit(0 if _failures == 0 else 1)
	return true
