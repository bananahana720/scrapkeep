extends SceneTree
# smoke: fixed-fps=90 (the lamps dip for a tenth of a second, and a slow machine would step over them)

const Game := preload("res://src/game.gd")
const ActiveDefs := preload("res://src/combat/actives/active_defs.gd")
const Hud := preload("res://src/ui/hud.gd")
const GaugeFace := preload("res://src/ui/instruments/gauge_face.gd")
const T := preload("res://tests/support/t.gd")
const Reading := preload("res://src/ui/instruments/instrument_reading.gd")
const Intent := preload("res://src/movement/intent.gd")
const Palette := preload("res://src/core/palette.gd")

# The HUD redraws only when a shown value changes (perf-lab H4). In a calm, idle scene
# the dash, objective, key glyphs, edge markers and the part name each draw
# (almost) nothing over a second of frames; a reading that changes draws on the next frame;
# an unchanged one, however often it is set, does not; a mounted plate relays the top out.
# The gauge's hand, disc and lamps are told to its shader: while the ball mends, and with little
# health left, its face is not drawn anew and what it is told changes.

const WARM := 120
const WINDOW := 60
const LATE := WARM + WINDOW + 8
const LONG := 2.0
# The first tool clunks into its socket and the board rattles after it, for seconds and not for frames.
const RATTLES_AT_MOST := 1200

var _game
var _failures := 0
var _frame := 0
var _started := false
var _draws := {}
var _watched := {}
var _runs := 0
var _plate: Control
var _waited := 0
var _late := ""
var _late_s := 0.0
var _face: Control
var _who := {}
var _from := 0.0
var _lamps := {}


func _initialize() -> void:
	if T.new("ui_redraw_gate_test").refused:
		return
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _report(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _watch(label: String, item: CanvasItem) -> void:
	_draws[label] = 0
	_watched[label] = item
	item.draw.connect(func(): _draws[label] += 1)


func _count(label: String) -> int:
	return _draws[label]


func _reset() -> void:
	for label in _draws:
		_draws[label] = 0
	_who.clear()


# Everything the dash and the ball's own tubes are drawn from, under one name.
func _watch_display(display: Control) -> void:
	_draws["display"] = 0
	for part in display.find_children("*", "CanvasItem", true, false):
		var path := String(display.get_path_to(part))
		part.draw.connect(func():
			_draws["display"] += 1
			_who[path] = int(_who.get(path, 0)) + 1)
		if part is GaugeFace:
			_face = part


func _told(what: String) -> float:
	return (_face.material as ShaderMaterial).get_shader_parameter(what)


# No rattle, no tool still on its way back from the ball, and the dash has gone dim.
func _at_rest(reading: Reading) -> bool:
	return reading.rattle.still(0.0) and not reading.lively and reading.wake < Reading.ASLEEP + 0.02


# The gauge in its two long states, `LONG` seconds each, however many frames that is.
func _gauge_at_work(delta: float) -> bool:
	var run = _game.run
	if _late == "":
		_late = "mending"
		_late_s = -1.5
		run.hp = run.max_hp * 0.6
	run.since_damage = 99.0 if _late == "mending" else 0.0
	if _late == "mending":
		run.hp += run.max_hp * 0.02 * delta
	var was := _late_s
	_late_s += delta
	if was < 0.0 and _late_s >= 0.0:
		_reset()
		_from = _told("needle")
		_lamps.clear()
	_lamps[snappedf(_told("lamp"), 0.05)] = true
	if _late_s < LONG:
		return false
	var faces := _count("face")
	if _late == "mending":
		var rose := _told("needle") - _from
		_report("mending", faces == 0 and rose > 0.01, "the face drew %d times in %.2f s, the hand rose %.3f" % [faces, _late_s, rose])
		_late = "low"
		_late_s = -1.0
		run.hp = run.max_hp * 0.2
		return false
	_report("little left", faces == 0 and _lamps.size() > 6, "the face drew %d times in %.2f s, its lamps showed %d steps" % [faces, _late_s, _lamps.size()])
	return true


func _process(delta: float) -> bool:
	if _game.flow == null:
		return false
	if not _started:
		_started = true
		_game.ctx.calm = true
		_game.player.source = Intent.Scripted.new()
		# Measure a settled HUD. A new driver's opening cue temporarily hides the objective.
		for i in _game.hud.first_steps.RETIRE_AFTER["roll"]:
			_game.hud.profile.add_use("roll")
		_game.flow.press_start()
		_game.flow.choose_class(0)
		return false
	_frame += 1
	var hud = _game.hud
	if _frame == 1:
		hud.launch_card.visible = false
		_watch_display(hud.instrument_display)
		_watch("face", _face)
		_watch("part_name", hud.part_name)
		_watch("objective", hud._objective)
		_watch("key_glyphs", hud.key_glyphs)
		_watch("edge_markers", hud.edge_markers)
		# A chevron follows the camera, which still settles on the dam, so the idle scene keeps
		# nothing for one to point at: calm stands no sites, and the dam's cage is taken down.
		_game.world.rescue.clear()
		# The start lies on a slope: a ball that rolls moves the picture, and the lamp with it.
		_game.player.set_frozen(true)
		# A prompt that is shown follows the ball or aim point, so it legitimately redraws
		# as they move; retire them all and spend their first availability to test the idle case.
		for use in hud.key_glyphs.RETIRE_AFTER:
			for i in hud.key_glyphs.RETIRE_AFTER[use]:
				hud.profile.add_use(use)
		# The first availability of a run shows a retired prompt once, so spend it too.
		for verb in hud.key_glyphs.PROMPT_VERBS:
			hud.key_glyphs._first[verb] = false
		# E1-07 starts the starter active empty so it recharges through the opening seconds,
		# legitimately redrawing the ability bar; top it up to measure the calm idle window.
		var rack = _game.ctx.spawner.get("actives") if _game.ctx != null and _game.ctx.spawner != null else null
		if rack != null:
			rack.rack(ActiveDefs.STARTER, true)
	if _frame == WARM and _waited < RATTLES_AT_MOST and not _at_rest(hud.instrument_display.reading):
		_waited += 1
		_frame -= 1
		return false
	if _frame == WARM:
		_report("the idle objective is on screen", hud.objective_rect().has_area(), "objective %s" % hud.objective_rect())
		_reset()
		_runs = hud.layout_runs
	if _frame == WARM + WINDOW:
		for label in _draws:
			_report("idle " + label, _count(label) <= 2, "%s drew %d times over %d idle frames%s" % [label, _count(label), WINDOW, " by %s" % _who if label == "display" else ""])
		_report("idle layout", hud.layout_runs == _runs, "layout ran %d times over %d idle frames" % [hud.layout_runs - _runs, WINDOW])
		_reset()
		# Same reading set again and again: no draw.
		var gauge = hud._health
		for i in 5:
			gauge.set_health(gauge.fraction * 100.0, gauge.cap * 100.0, (1.0 - gauge.cap) * 100.0)
			gauge.set_armour(gauge.armour)
		return false
	if _frame == WARM + WINDOW + 2:
		_report("same reading", _count("face") == 0 and _count("display") <= 2, "the face drew %d times and the whole display %d for 5 identical readings" % [_count("face"), _count("display")])
		hud.part_name.show_part("boost_coil")
		_plate = Control.new()
		_plate.custom_minimum_size = Vector2(420.0, 44.0)
		hud.mount_plate(_plate)
		_runs = hud.layout_runs
		_plate.custom_minimum_size = Vector2(420.0, 60.0)
		return false
	if _frame == WARM + WINDOW + 4:
		_report("changed reading", _count("part_name") >= 1, "the part name drew %d times after a pickup" % _count("part_name"))
		var under: float = _plate.global_position.y + _plate.size.y + Hud.PLATE_GAP
		_report("relayout on size", hud.layout_runs > _runs and absf(hud.objective_rect().position.y - under) < 0.5,
			"layout ran %d times after the plate's minimum size changed, the objective at %.1f against the plate's end plus the gap %.1f" % [hud.layout_runs - _runs, hud.objective_rect().position.y, under])
		# The run itself loses it: the display reads the run and would set a bare gauge back.
		_game.run.hp = _game.run.max_hp * 0.4
		_from = _told("needle")
		return false
	if _frame == WARM + WINDOW + 6:
		_report("changed fraction", _told("needle") < _from, "the hand went from %.3f to %.3f" % [_from, _told("needle")])
		_reset()
		var bar = hud.ability_bar
		var slots: Array = bar.slots.duplicate(true)
		slots[0]["state"] = "cooling"
		slots[0]["cooldown_frac"] = 0.5
		bar.update_slots(slots, bar.tint, bar.motif)
		return false
	if _frame == LATE:
		_report("changed slot", _count("display") >= 1, "the dash drew %d times after a slot went cooling" % _count("display"))
		return false
	if _frame > LATE and _gauge_at_work(delta):
		print("ui_redraw_gate_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
		quit(0 if _failures == 0 else 1)
		return true
	return false
