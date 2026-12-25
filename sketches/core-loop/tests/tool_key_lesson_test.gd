extends SceneTree

# The key of a tool stands under it, also while the ball rolls, until its player has really used the tool three times. Only a
# tool that can be used now has one, and a player who has finished a run has none.

const T := preload("res://tests/support/t.gd")
const AbilityBar := preload("res://src/ui/ability_bar.gd")
const MetTools := preload("res://src/ui/met_tools.gd")

var _t := T.new("tool_key_lesson_test")


class Profile:
	var glyph_uses := {}
	var seen := []

	func uses(id: String) -> int:
		return int(glyph_uses.get(id, 0))

	func add_use(id: String) -> int:
		glyph_uses[id] = uses(id) + 1
		return glyph_uses[id]

	func discovered(id: String) -> bool:
		return id in seen

	func mark_discovered(id: String) -> void:
		seen.append(id)


func _initialize() -> void:
	_run.call_deferred()


func _tool(slot: String, state := "ready") -> Dictionary:
	return {"id": slot, "slot": slot, "state": state, "charges": 1 if state == "ready" else 0, "max_charges": 1, "cooldown_frac": 0.0, "icon": "", "key": "key_" + slot[0]}


func _run() -> void:
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _taught(hz)
	Engine.physics_ticks_per_second = 90
	_counted_elsewhere()
	quit(_t.verdict())


func _show(bar, met, slots: Array) -> void:
	bar.update_slots(met.known(slots), Color.WHITE)
	bar.learning.assign(bar.slots.map(AbilityBar.slot_name).filter(met.learning))
	_wait(bar, 1.0)


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _taught(hz: int) -> void:
	var profile := Profile.new()
	var veteran := [false]
	var met := MetTools.new()
	met.setup(profile, null, func() -> bool: return veteran[0])
	var bar := AbilityBar.new()
	root.add_child(bar)
	bar.set_process(false)
	bar.resting = false
	for slot in ["active", "special"]:
		met.meet(slot)
	_show(bar, met, [_tool("active"), _tool("special")])
	_wait(bar, 2.0)
	_t.check("%d Hz: both keys stand on the way" % hz, bar.key_presence("active") == 1.0 and bar.key_presence("special") == 1.0)
	bar.key_elsewhere = true
	_t.eq("%d Hz: they do not come and go with a sign out there" % hz, bar.key_presence("active"), 1.0)
	bar.key_elsewhere = false
	bar.asked = "special"
	_show(bar, met, [_tool("active"), _tool("special")])
	_t.eq("%d Hz: what a thing asks for stays alone" % hz, bar.key_presence("active"), 0.0)
	bar.asked = ""
	_show(bar, met, [_tool("active"), _tool("special", "cooling")])
	_t.eq("%d Hz: a tool that refills has no key" % hz, bar.key_presence("special"), 0.0)
	# The key held down is one use, however often the tool fires.
	var before: int = profile.uses("tool:active")
	for i in 5:
		_show(bar, met, [_tool("active", "cooling")])
		await _ticks(roundi(hz * 0.1))
		_show(bar, met, [_tool("active")])
	_t.eq("%d Hz: one long press is one use" % hz, profile.uses("tool:active") - before, 1)
	# A tool just used shows its key for a moment anyway, so each look waits until that has gone.
	for i in 2:
		_wait(bar, 3.3)
		_t.eq("%d Hz: after %d uses the key still stands" % [hz, i + 1], bar.key_presence("active"), 1.0)
		await _ticks(hz)
		_show(bar, met, [_tool("active", "cooling")])
		_show(bar, met, [_tool("active")])
	_wait(bar, 3.3)
	_t.eq("%d Hz: after the third it is gone" % hz, bar.key_presence("active"), 0.0)
	bar.resting = true
	_wait(bar, 1.0)
	_t.eq("%d Hz: at rest it stands there as ever" % hz, bar.key_presence("active"), 1.0)
	_t.check("%d Hz: the other tool is still taught" % hz, met.learning("special"))
	veteran[0] = true
	_t.check("%d Hz: who has finished a run is taught nothing" % hz, not met.learning("special"))
	bar.free()


# A boost, a hook that held and the big one are counted by the event, so a hook that missed is no use.
func _counted_elsewhere() -> void:
	var profile := Profile.new()
	var met := MetTools.new()
	met.setup(profile, null, Callable())
	for i in 4:
		met.known([_tool("line")])
		met.known([_tool("line", "cooling")])
	_t.check("a hook that missed four times is still taught", met.learning("line"))
	for i in 3:
		profile.add_use("harpoon")
	_t.check("after three that held it is not", not met.learning("line"))
	_t.check("the slam keeps its own rule", not met.learning("smash"))


func _wait(bar, seconds: float) -> void:
	var step := 1.0 / Engine.physics_ticks_per_second
	for i in ceili(seconds / step):
		bar.step(step)
