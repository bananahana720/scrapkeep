extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Effects := preload("res://src/combat/effects.gd")
const BlastWeight := preload("res://src/combat/blast_weight.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const T := preload("res://tests/support/t.gd")

# The two marks a pilot leaves on the ground.
#   - Kest's charge raises smoke, dust, rubble and a burn: it comes in over several frames, never
#     bright, gentler with Reduce Flashes, drawn under every danger mark, gone when its time is up,
#     and set off by a real charge but not by an item's borrowed spark.
#   - Tally's plate keeps its mark for as long as it pulls, not for one flash, and a reset drops it.

var _t := T.new("pilot_marks_test")
var _game


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _settle(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await process_frame
		left -= _game.get_process_delta_time()


func _run() -> void:
	while _game.flow == null:
		await process_frame
	await _frames(5)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.ctx.profile.unlock_pilot("tally")
	_game.flow.press_start()
	var tally := 0
	for i in _game.flow.classes.size():
		if _game.flow.classes[i].id == "tally":
			tally = i
	_game.flow.choose_class(tally)
	await _settle(1.0)
	var combat = _game.ctx.spawner
	_check_blast()
	await _check_charges(combat)
	await _check_plate(combat)
	quit(_t.verdict())


func _weight_of(effects: Node3D) -> BlastWeight:
	return effects.get_node("BlastWeight") as BlastWeight


func _check_blast() -> void:
	var effects := Effects.new()
	root.add_child(effects)
	effects.setup()
	var weight := _weight_of(effects)
	_t.check("an unused blast submits no geometry", weight.get_children().all(func(v): return not v.is_visible_in_tree()))
	effects.blast(Vector3(0.0, 500.0, 0.0), 3.0)
	_t.check("a live blast is visible", weight.get_children().all(func(v): return v.is_visible_in_tree()))
	_t.eq("a charge raises one blast", weight.showing(), 1)
	_t.eq("nothing is there on the frame it goes off", weight.drawn().x, 0.0)
	weight._process(1.0 / 60.0)
	var first := weight.drawn().x
	var peak := weight.drawn()
	for i in 11:
		weight._process(1.0 / 60.0)
		peak = Vector2(maxf(peak.x, weight.drawn().x), maxf(peak.y, weight.drawn().y))
	_t.check("then it stands there", peak.x > 0.7, str(peak))
	_t.check("having swelled in, not popped", first < peak.x * 0.5, "%.2f then %.2f" % [first, peak.x])
	_t.check("and it is dust and smoke, never light", peak.y < 0.6, "%.2f" % peak.y)
	var drawn_under := weight.get_children().all(func(v): return v.material_override.render_priority < Threat.LINE_UNDER_PRIORITY)
	_t.check("all of it drawn under the danger marks", drawn_under)
	for view in weight.get_children():
		var stone := view.material_override as BaseMaterial3D
		if stone != null:
			_t.check("rubble does not mask depth-tested warnings", stone.depth_draw_mode == BaseMaterial3D.DEPTH_DRAW_DISABLED)
	effects.clear()
	_t.eq("a cleared stage takes it away", weight.showing(), 0)
	_t.check("a cleared stage hides the blast meshes", not weight.is_visible_in_tree())
	FlashGuard.on = true
	effects.blast(Vector3(0.0, 500.0, 0.0), 3.0)
	for i in 12:
		weight._process(1.0 / 60.0)
	_t.check("Reduce Flashes makes it gentler", weight.drawn().x < peak.x * 0.7, "%.2f against %.2f" % [weight.drawn().x, peak.x])
	FlashGuard.on = false
	for hz in [60, 90, 120]:
		effects.clear()
		effects.blast(Vector3(0.0, 500.0, 0.0), 3.0)
		var lasted := 0.0
		while weight.showing() > 0 and lasted < 6.0:
			weight._process(1.0 / hz)
			lasted += 1.0 / hz
		_t.near("it is gone on time at %d Hz" % hz, lasted, BlastWeight.LIFE, 2.0 / hz)
		_check_clears(weight, effects, hz)
		_t.check("expired meshes are hidden at %d Hz" % hz, not weight.is_visible_in_tree())
	effects.free()


# In a fight the machine wins over the smoke, so whatever the charge hit is seen flying or reeling.
func _check_clears(weight: BlastWeight, effects: Node3D, hz: int) -> void:
	for reach: float in [2.0, 3.0, 6.0]:
		effects.clear()
		effects.blast(Vector3(0.0, 500.0, 0.0), reach)
		var burst := 0.0
		var chest := 0.0
		var feet := 0.0
		var head := 0.0
		for i in ceili(BlastWeight.LIFE * hz) - 1:
			weight._process(1.0 / hz)
			var t := (i + 1.0) / hz
			if t <= BlastWeight.BURST_HOLD + 0.02:
				burst = maxf(burst, weight.covers(0.0, 2.0))
			if t >= BlastWeight.CLEAR_AT:
				chest = maxf(chest, weight.covers(1.6, BlastWeight.CLEAR_UP))
				head = maxf(head, weight.covers(BlastWeight.CLEAR_UP, 40.0))
			if t >= 0.5:
				feet = maxf(feet, weight.covers(0.0, BlastWeight.CLEAR_UP))
		var said := "burst %.2f, chest %.2f, feet %.2f, head %.2f" % [burst, chest, feet, head]
		_t.check("a %.0f m charge blows hard and then shows what it hit at %d Hz" % [reach, hz],
			burst > 0.8 and chest < 0.02 and feet < 0.02 and head > 0.35, said)
	effects.clear()


func _check_charges(combat) -> void:
	var weight := _weight_of(combat.effects)
	combat.effects.clear()
	var at: Vector3 = _game.player.shown_position() + Vector3(8.0, 0.0, 0.0)
	var charge: Dictionary = combat.sticky.drop(at, 1.0, 3.0, 30.0, 0.0)
	charge["_source"] = "item_proc"
	combat.detonate_charge(combat.sticky.take(charge))
	_t.eq("an item's borrowed spark stays light", weight.showing(), 0)
	charge = combat.sticky.drop(at, 1.0, 3.0, 30.0, 0.0)
	combat.detonate_charge(combat.sticky.take(charge))
	_t.eq("a real charge is heavy", weight.showing(), 1)
	await _settle(0.4)
	_t.check("and it plays out in the game", weight.showing() == 1 and weight.drawn().x > 0.3, str(weight.drawn()))
	combat.effects.clear()


func _box(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	body.add_child(shape)
	root.add_child(body)
	body.global_position = at
	return body


func _check_plate(combat) -> void:
	var fx = _game.presentation.vfx.hero_fx
	var at: Vector3 = _game.player.shown_position() + Vector3(6.0, 0.0, 0.0)
	_t.check("the plate is laid", combat.tally.run_gather(at, true))
	_t.eq("and marked", fx.tally_plate_ids(), ["gather"])
	await _settle(Weapons.GATHER_SECONDS * 0.6)
	_t.eq("still marked while it pulls", fx.tally_plate_ids(), ["gather"])
	await _settle(Weapons.GATHER_SECONDS * 0.6)
	_t.eq("and unmarked when it stops", fx.tally_plate_ids(), [])
	combat.tally.run_gather(at, true)
	combat.spawn_enemy("chaser", at + Vector3.RIGHT * 2.0)
	for cancel in [true, false]:
		_game.events.ultimate_started.emit("plate_flywheel", "line", at, at + Vector3.RIGHT, 2.75)
		for beat in [1, 2]:
			combat.tally.tech("plate_flywheel", beat, at, Vector3.RIGHT, 1.0)
		_t.eq("two knots beside Gather", fx.tally_plate_ids().size(), 3)
		if not combat.tally.fly_plates().is_empty():
			combat.tally.fly_plates()[0]["until"] = combat.sim_clock()
			combat.tally.step(0.0, [])
			_t.eq("an expired knot loses its mark", fx.tally_plate_ids().size(), 2)
			combat.tally.tech("plate_flywheel", 3, at, Vector3.RIGHT, 1.0)
			_t.eq("the next knot keeps both active marks", fx.tally_plate_ids().size(), 3)
		if cancel:
			_game.events.ultimate_cancelled.emit("plate_flywheel", "test", false)
			_t.eq("cancel removes only Flywheel marks", fx.tally_plate_ids(), ["gather"])
		else:
			combat.tally.landing("plate_flywheel", at, 1.0, 1.0)
			_t.eq("landing removes only Flywheel marks", fx.tally_plate_ids(), ["gather"])
	combat.tally.reset()
	_t.eq("a reset takes the mark with the plate", fx.tally_plate_ids(), [])

	var high := at + Vector3.UP * 400.0
	var floor_body := _box(high + Vector3.DOWN * 0.5, Vector3(20.0, 1.0, 20.0))
	var wall := _box(high + Vector3(3.0, 1.0, 0.0), Vector3(2.0, 2.0, 20.0))
	await _settle(0.2)
	fx.set_tally_plate("wall", high, 4.0, 1.0)
	_t.check("the plate runs into a wall and does not climb it", fx.tally_plate_highest("wall") < 0.1,
		"%.2f" % fx.tally_plate_highest("wall"))
	fx.drop_tally_plates()
	floor_body.free()
	wall.free()
