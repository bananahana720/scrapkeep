extends SceneTree

const Destructibles := preload("res://src/world/destructibles.gd")
const Effects := preload("res://src/combat/effects.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const ShotChips := preload("res://src/combat/shot_chips.gd")
const T := preload("res://tests/support/t.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

# What a hit throws off: it leaves to the side and up, never along the line of fire, from a fixed pool, for a moment.

var _t := T.new("shot_chips_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var effects := Effects.new()
	root.add_child(effects)
	effects.setup()
	var chips := effects.get_node("ShotChips") as ShotChips
	_t.check("starts cold", not chips.visible and not chips.is_processing() and chips.live() == 0)
	_t.check("drawn under the danger marks",
		chips.get_children().all(func(v): return v.material_override.render_priority < Threat.LINE_UNDER_PRIORITY))
	_machine(chips, effects)
	_wall(chips, effects)
	_charge(chips, effects)
	for hz in [60, 90, 120]:
		_spent(chips, effects, hz)
	_gentle(chips, effects)
	for stuff in Destructibles.STUFF.values():
		_t.check("%s has something to throw" % stuff, ShotChips.THROWN.has(stuff))
	var shares: Array = EventKinds.FORCE_CLASS.map(func(row): return row["chips"])
	_t.check("the heavier the machine, the more comes off", shares[0] < shares[1] and shares[1] < shares[2], str(shares))
	effects.free()
	quit(_t.verdict())


func _machine(chips: ShotChips, effects: Node3D) -> void:
	var sides := {}
	for shot in 6:
		effects.strike("metal", Vector3.ZERO, Vector3.FORWARD)
		var way := signf(chips.last[0].x)
		sides[way] = true
		_t.check("shot %d: every bit leaves up and to one side, none along the shot" % shot,
			chips.last.all(func(v): return v.y > 3.0 and signf(v.x) == way and absf(v.z) < 0.1), str(chips.last))
	_t.eq("one shot after another throws to either side", sides.size(), 2)
	effects.clear()


func _wall(chips: ShotChips, effects: Node3D) -> void:
	effects.strike("rock", Vector3.ZERO, Vector3.FORWARD, Vector3.BACK)
	_t.check("a wall throws its bits back out of itself", chips.last.all(func(v): return v.z > 0.0 and v.y > 0.0), str(chips.last))
	effects.strike("", Vector3.ZERO, Vector3.FORWARD, Vector3.BACK)
	effects.clear()
	effects.strike("", Vector3.ZERO, Vector3.FORWARD, Vector3.BACK)
	_t.eq("an unknown face throws nothing", chips.live(), 0)


func _charge(chips: ShotChips, effects: Node3D) -> void:
	effects.strike("water", Vector3.ZERO, Vector3.FORWARD)
	var one := chips.live()
	effects.clear()
	effects.blast(Vector3(0.0, 500.0, 0.0), 3.0, "water")
	_t.check("a charge throws far more than a shot", chips.live() > one * 2, "%d against %d" % [chips.live(), one])
	_t.check("and all round", chips.last.any(func(v): return v.x > 0.5) and chips.last.any(func(v): return v.x < -0.5)
		and chips.last.any(func(v): return v.z > 0.5) and chips.last.any(func(v): return v.z < -0.5))
	effects.clear()
	effects.blast(Vector3(0.0, 500.0, 0.0), 3.0)
	_t.eq("a charge on nothing known throws only its smoke", chips.live(), 0)
	effects.clear()


# Held fire for longer than the clock's turn, then silence.
func _spent(chips: ShotChips, effects: Node3D, hz: int) -> void:
	var most := 0
	for i in roundi((ShotChips.CLOCK + 2.0) * hz):
		if i % roundi(0.2 * hz) == 0:
			effects.strike("metal", Vector3.ZERO, Vector3.FORWARD)
		chips._process(1.0 / hz)
		most = maxi(most, chips.live())
	_t.check("held fire stays inside the pool at %d Hz" % hz, most > 9 and most < ShotChips.PIECES / 2, str(most))
	for i in ceili(0.75 * hz):
		chips._process(1.0 / hz)
	_t.check("and is gone soon after at %d Hz" % hz, chips.live() == 0 and not chips.visible and not chips.is_processing())


func _gentle(chips: ShotChips, effects: Node3D) -> void:
	effects.strike("metal", Vector3.ZERO, Vector3.FORWARD)
	var full := chips.live()
	effects.clear()
	FlashGuard.on = true
	effects.strike("metal", Vector3.ZERO, Vector3.FORWARD)
	_t.check("Reduce Flashes throws fewer sparks", chips.live() < full, "%d against %d" % [chips.live(), full])
	FlashGuard.on = false
	effects.clear()
