extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const WordBudget := preload("res://src/ui/word_budget.gd")

# The stalled player gets a physical signal, even with a heavy build.

const LIGHT := 37.0
const HEAVY := 160.0
const TICKS := 90

var _game
var _double
var _boss
var _failures := 0
var _prompts: Array = []


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _report(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _words() -> String:
	return String(EventKinds.UI_ROWS[Rules.SCUTTLE_HINT]["hud"])


func _hints() -> int:
	return _prompts.count(Rules.SCUTTLE_HINT)


func _aloft() -> Vector3:
	return _boss.arena.global_position + Vector3.UP * 40.0


# Runs the fight for `seconds` with the ball held over the middle, or until `stop` is true.
func _fight(seconds: float, stop := Callable()) -> void:
	for i in int(seconds * TICKS):
		Harness.put_ball(_game, _aloft())
		await physics_frame
		if stop.is_valid() and stop.call():
			return


func _scuttle(punch: float) -> void:
	_game.flow.retry_stage()
	_game.run.heal(1000.0)
	_double.punch_override = punch
	_prompts.clear()
	_game.hud.clear_toasts()
	_boss.jump_to_phase(3)


func _ram_hull(punch: float) -> Dictionary:
	_double.strike(_boss.ship.hull, "ram", _double.force_for("ram", punch))
	return _double.strikes[_double.strikes.size() - 1]["result"]


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_double = Harness.install(_game)
	_boss = _game.boss
	_game.player.source = Intent.Scripted.new()
	_game.events.prompt_shown.connect(func(id: String): _prompts.append(id))
	Harness.start_run(_game)
	Harness.enter(_game, Vector3(18.0, 0.0, 0.0))
	await physics_frame
	_check_row()
	await _check_other_phases()
	for punch in [LIGHT, HEAVY]:
		_scuttle(punch)
		await _fight(2.5)
		_ram_hull(punch)
		await _fight(1.0)
		_report("the hull never gives text instructions", _hints() == 0 and _boss.take_hint() == "", str(_prompts))
		var motion: int = _boss.works.reminders
		_boss.works.nudge(15.0, _boss.ship.hull)
		_report("no early nudge", _boss.works.reminders == motion, str(_boss.works.reminders))
		_boss.works.nudge(1.6, _boss.ship.hull)
		_boss.works.nudge(1.0, _boss.ship.hull)
		_report("one nudge after twenty seconds without progress", _boss.works.reminders == motion + 1, str(_boss.works.reminders))
	print("brindle_scuttle_hint_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	quit(0 if _failures == 0 else 1)


func _check_row() -> void:
	var row: Dictionary = EventKinds.UI_ROWS.get(Rules.SCUTTLE_HINT, {})
	var words := WordBudget.words_in(String(row.get("hud", "")))
	var ok: bool = not row.is_empty() and words > 0 and words <= 4 and row.get("color") is Color and row.get("shape", "") in EventKinds.SHAPES
	for field in EventKinds.FIELDS:
		ok = ok and row.has(field)
	_report("the hint is a UI row of four words or fewer", ok, "%s: \"%s\" (%d words)" % [Rules.SCUTTLE_HINT, row.get("hud", ""), words])


# A turned hit in the Requisition or the Furnace is those phases' own lesson: no Scuttle hint.
func _check_other_phases() -> void:
	_double.punch_override = LIGHT
	_prompts.clear()
	var turned := 0
	for phase in [1, 2]:
		_boss.jump_to_phase(phase)
		await _fight(FightPhases.TRANSITION_SECONDS + 0.5)
		var result := _ram_hull(LIGHT)
		if not result["full"]:
			turned += 1
		await _fight(1.0)
	_report("no hint outside the Scuttle", turned == 2 and _hints() == 0 and _boss.take_hint() == "",
		"%d hull hits turned in phases 1 and 2, %d hints" % [turned, _hints()])
