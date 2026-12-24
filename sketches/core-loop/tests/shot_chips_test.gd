extends SceneTree

const Destructibles := preload("res://src/world/destructibles.gd")
const Effects := preload("res://src/combat/effects.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const ShotChips := preload("res://src/combat/shot_chips.gd")
const T := preload("res://tests/support/t.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

# What a charge throws off the thing it lay against: out to both sides and up, never between the player and what was
# hit, from a fixed pool, for a moment.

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
	_charge(chips, effects)
	for hz in [60, 90, 120]:
		_spent(chips, effects, hz)
	_gentle(chips, effects)
	for stuff in Destructibles.STUFF.values():
		_t.check("%s has something to throw" % stuff, ShotChips.THROWN.has(stuff))
	effects.free()
	quit(_t.verdict())


func _charge(chips: ShotChips, effects: Node3D) -> void:
	for stuff in ShotChips.THROWN:
		effects.clear()
		effects.blast(Vector3(0.0, 500.0, 0.0), 3.0, stuff)
		_t.check("a charge throws %s to both sides and none down the player's line" % stuff,
			chips.last.any(func(v): return v.x > 2.0) and chips.last.any(func(v): return v.x < -2.0)
			and chips.last.all(func(v): return absf(v.x) > absf(v.z)), str(chips.last))
	for stuff in ["sand", "rock"]:
		effects.clear()
		effects.blast(Vector3(0.0, 500.0, 0.0), 3.0, stuff)
		_t.check("four clods of %s at most" % stuff, chips.last.size() <= 4, str(chips.last.size()))
	effects.clear()
	effects.blast(Vector3(0.0, 500.0, 0.0), 3.0)
	_t.eq("a charge on nothing known throws only its smoke", chips.live(), 0)
	effects.clear()


# Charges one after another for longer than the clock's turn, then silence.
func _spent(chips: ShotChips, effects: Node3D, hz: int) -> void:
	var most := 0
	for i in roundi((ShotChips.CLOCK + 2.0) * hz):
		if i % roundi(0.5 * hz) == 0:
			effects.blast(Vector3(0.0, 500.0, 0.0), 3.0, "metal")
		chips._process(1.0 / hz)
		most = maxi(most, chips.live())
	_t.check("a run of charges stays inside the pool at %d Hz" % hz, most > 9 and most < ShotChips.PIECES / 2, str(most))
	for i in ceili(0.75 * hz):
		chips._process(1.0 / hz)
	_t.check("and is gone soon after at %d Hz" % hz, chips.live() == 0 and not chips.visible and not chips.is_processing())


func _gentle(chips: ShotChips, effects: Node3D) -> void:
	effects.blast(Vector3(0.0, 500.0, 0.0), 3.0, "metal")
	var full := chips.live()
	effects.clear()
	FlashGuard.on = true
	effects.blast(Vector3(0.0, 500.0, 0.0), 3.0, "metal")
	_t.check("Reduce Flashes throws fewer sparks", chips.live() < full, "%d against %d" % [chips.live(), full])
	FlashGuard.on = false
	effects.clear()
