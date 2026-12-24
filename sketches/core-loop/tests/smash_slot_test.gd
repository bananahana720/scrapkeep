extends SceneTree
# The blow's place in the tool row: always there, dark and without a key on the ground, lit with the key that does it
# in the air and on a line. No tool of the row moves while the ball rolls, jumps, hooks, latches or slams.
# PLANT --plant-joins -> [no tool of the row moves]
# PLANT --plant-one-key -> [the right key in every state]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const AbilitySlots := preload("res://src/ui/ability_slots.gd")
const AbilityBar := preload("res://src/ui/ability_bar.gd")
const Augments := preload("res://src/movement/augments.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("smash_slot_test")
var _game
var _slots := AbilitySlots.new()
var _bar := AbilityBar.new()
var _machine := Node3D.new()


# A machine whose hook only holds, and one that a haul can reach.
class Post:
	extends Node3D
	var kind := "warden"

	func staggered() -> bool:
		return false


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for i in 3:
		await physics_frame
	SimClock.movie_input = true
	root.add_child(_bar)
	root.add_child(_machine)
	_bar.resting = false
	# From standing still to rolling the keys leave the row.
	_smash()
	for i in 120:
		_bar.step(1.0 / Engine.physics_ticks_per_second)
	for device: String in ["kbm", "pad"]:
		Glyphs.device = device
		for hz: int in [60, 90, 120]:
			await _walk(hz)
	Glyphs.reset_for_tests()
	_blink()
	SimClock.reset_for_tests()
	_bar.free()
	_machine.free()
	quit(_t.verdict())


func _pass_blink() -> void:
	for i in ceili((AbilitySlots.BLINK_MS + 20) * Engine.physics_ticks_per_second / 1000.0):
		await physics_frame


func _put(what: String) -> void:
	var kit = _game.player.kit
	kit.slamming = what == "slam"
	kit.hooked = what in ["world", "latch", "haul"]
	kit.on_body = what in ["latch", "haul"]
	kit.anchor_body = _machine if kit.on_body else null
	kit.line_state = Augments.LINE_SMASH if what == "haul" else Augments.LINE_LATCHED
	_game.player.state.grounded = what == "roll"


func _smash() -> Dictionary:
	var row: Array = _slots.slots(_game)
	if _t.plant_active("--plant-joins"):
		row = row.filter(func(entry): return entry.get("slot", "") != "smash" or entry.state != "unavailable")
	row.append(AbilitySlots.ultimate_slot(_game))
	_bar.update_slots(row, Color.WHITE)
	for entry in row:
		if entry.get("slot", "") == "smash":
			if _t.plant_active("--plant-one-key"):
				entry["key"] = Glyphs.of("winch")
			return entry
	return {}


func _walk(hz: int) -> void:
	var want := {"roll": "", "jump": Glyphs.of("haul"), "slam": Glyphs.of("haul"), "world": Glyphs.of("winch"), "latch": Glyphs.of("winch"), "haul": Glyphs.of("winch")}
	var keys := {}
	var states := {}
	var signs := {}
	var places := {}
	var moved := []
	var widest := 0
	for what: String in ["roll", "jump", "world", "jump", "latch", "haul", "jump", "slam", "roll"]:
		# The light holds for a moment after a move is over.
		await _pass_blink()
		_put(what)
		var entry := _smash()
		for i in hz / 2:
			_bar.step(1.0 / hz)
			for tool in _bar.slots:
				var name := AbilityBar.slot_name(tool)
				var middle: float = _bar.socket_on_screen(name).get_center().x
				if places.has(name) and not is_equal_approx(places[name], middle):
					moved.append("%s at %s: %.1f, was %.1f" % [name, what, middle, places[name]])
				places[name] = middle
			widest = maxi(widest, _bar.slots.filter(func(tool): return _bar.key_presence(AbilityBar.slot_name(tool)) > 0.0 and not _bar.key_hidden(tool)).size())
		keys[what] = entry.get("key", "gone")
		states[what] = AbilityBar.usable(entry) if not entry.is_empty() else false
		signs[what] = AbilitySlots.sign_of(entry) if not entry.is_empty() else null
	_t.eq("%s, %d Hz: the right key in every state" % [Glyphs.device, hz], keys, want)
	_t.eq("%s, %d Hz: it is lit when the move is possible, and only then" % [Glyphs.device, hz], states, {"roll": false, "jump": true, "slam": true, "world": true, "latch": true, "haul": true})
	_t.check("%s, %d Hz: the line's own move has another sign than the slam" % [Glyphs.device, hz], signs.latch != signs.jump and signs.latch == signs.haul and signs.slam == signs.jump)
	_t.check("%s, %d Hz: no tool of the row moves" % [Glyphs.device, hz], moved.is_empty() and places.size() >= 5, "%d places, %s" % [places.size(), moved.slice(0, 3)])
	_t.check("%s, %d Hz: one key at most under the row" % [Glyphs.device, hz], widest == 1, "%d" % widest)
	_bar.key_elsewhere = true
	_put("jump")
	_smash()
	_bar.step(1.0 / hz)
	var away: float = _bar.key_presence("smash")
	_bar.key_elsewhere = false
	_bar.step(1.0 / hz)
	var held: float = _bar.key_presence("smash")
	for i in hz:
		_bar.step(1.0 / hz)
	_t.check("%s, %d Hz: its key waits while one stands out there, a moment longer, and then comes" % [Glyphs.device, hz], away == 0.0 and held == 0.0 and _bar.key_presence("smash") > 0.9, "%.2f, %.2f, %.2f" % [away, held, _bar.key_presence("smash")])


# A machine that holds the ball but cannot be hauled into gives the slot nothing to do. And a short bounce is no blink.
func _blink() -> void:
	var post := Post.new()
	root.add_child(post)
	_put("latch")
	_game.player.kit.grip = "flail"
	_game.player.kit.anchor_body = post
	var refused: String = _game.player.smash_move()
	_t.eq("on a line that cannot haul it does nothing", refused, "")
	_game.player.kit.grip = ""
	_put("jump")
	var before := _smash()
	_put("roll")
	var touch := _smash()
	_t.check("a touch of the ground does not put it out at once", AbilityBar.usable(before) and AbilityBar.usable(touch), "%s, %s" % [before, touch])
	post.free()
