extends SceneTree

const Game := preload("res://src/game.gd")
const ActiveDefs := preload("res://src/combat/actives/active_defs.gd")
const Hud := preload("res://src/ui/hud.gd")
const BallGauge := preload("res://src/ui/ball_gauge.gd")
const Intent := preload("res://src/movement/intent.gd")
const Palette := preload("res://src/core/palette.gd")

# The HUD redraws only when a shown value changes (perf-lab H4). In a calm, idle scene
# the gauges, objective, ability bar, key glyphs, edge markers and the part name each draw
# (almost) nothing over a second of frames; a reading that changes draws on the next frame;
# an unchanged one, however often it is set, does not; a mounted plate relays the top out.
# While the ball mends by itself only the arc is drawn anew, at the gauge's slow pace; with little
# health left only what moves is: steam at that pace, the heart in its thumps.

const WARM := 120
const WINDOW := 60
const LATE := WARM + WINDOW + 8
const LONG := 2.0

var _game
var _failures := 0
var _frame := 0
var _started := false
var _draws := {}
var _watched := {}
var _runs := 0
var _plate: Control
var _late := ""
var _late_s := 0.0


func _initialize() -> void:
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


func _watch_gauge(gauge: Control) -> void:
	_watch("health", gauge)
	for part in gauge.find_children("*", "Node2D", true, false):
		if part.has_method("hold"):
			_watch("health " + part.name, part)
			part.draw.connect(func(): _draws["health"] += 1)


# The gauge in its two long states, `LONG` seconds each, however many frames that is.
func _gauge_at_work(delta: float) -> bool:
	var run = _game.run
	if _late == "":
		_late = "mending"
		_late_s = -0.5
		run.hp = run.max_hp * 0.6
	run.since_damage = 99.0 if _late == "mending" else 0.0
	if _late == "mending":
		run.hp += run.max_hp * 0.02 * delta
	var was := _late_s
	_late_s += delta
	if was < 0.0 and _late_s >= 0.0:
		_reset()
	if _late_s < LONG:
		return false
	var paced := ceili((_late_s + delta) * BallGauge.SLOW_HZ) + 1
	var drawn := {}
	for part in ["Body", "Arcs", "Heart", "Steam"]:
		drawn[part] = _count("health " + part)
	if _late == "mending":
		_report("mending", drawn["Arcs"] > 10 and drawn["Arcs"] <= paced and drawn["Body"] + drawn["Heart"] + drawn["Steam"] == 0, "%s in %.2f s, at most %d of the arc" % [drawn, _late_s, paced])
		_late = "low"
		_late_s = -1.0
		run.hp = run.max_hp * 0.2
		return false
	_report("little left", drawn["Steam"] > 10 and drawn["Steam"] <= paced and drawn["Heart"] > 0 and drawn["Body"] + drawn["Arcs"] == 0, "%s in %.2f s, at most %d of the steam" % [drawn, _late_s, paced])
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
		_watch_gauge(hud._health)
		_watch("part_name", hud.part_name)
		_watch("objective", hud._objective)
		_watch("ability_bar", hud.ability_bar)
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
	if _frame == WARM:
		_report("the idle objective is on screen", hud.objective_rect().has_area(), "objective %s" % hud.objective_rect())
		_reset()
		_runs = hud.layout_runs
	if _frame == WARM + WINDOW:
		for label in _draws:
			_report("idle " + label, _count(label) <= 2, "%s drew %d times over %d idle frames" % [label, _count(label), WINDOW])
		_report("idle layout", hud.layout_runs == _runs, "layout ran %d times over %d idle frames" % [hud.layout_runs - _runs, WINDOW])
		_reset()
		# Same reading set again and again: no draw.
		var gauge = hud._health
		for i in 5:
			gauge.set_health(gauge.fraction * 100.0, gauge.cap * 100.0, (1.0 - gauge.cap) * 100.0)
			gauge.set_armour(gauge.armour)
		return false
	if _frame == WARM + WINDOW + 2:
		_report("same reading", _count("health") == 0, "health drew %d times for 5 identical readings" % _count("health"))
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
		return false
	if _frame == WARM + WINDOW + 6:
		_report("changed fraction", _count("health") >= 1, "health drew %d times after its fill changed" % _count("health"))
		_reset()
		var bar = hud.ability_bar
		var slots: Array = bar.slots.duplicate(true)
		slots[0]["state"] = "cooling"
		slots[0]["cooldown_frac"] = 0.5
		bar.update_slots(slots, bar.tint, bar.motif)
		return false
	if _frame == LATE:
		_report("changed slot", _count("ability_bar") >= 1, "ability bar drew %d times after a slot went cooling" % _count("ability_bar"))
		return false
	if _frame > LATE and _gauge_at_work(delta):
		print("ui_redraw_gate_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
		quit(0 if _failures == 0 else 1)
		return true
	return false
