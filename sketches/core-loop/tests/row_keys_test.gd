# smoke: timeout=900s fixed-fps=60 (the real game, three pilots, headless)
extends SceneTree

# The tool row's pictures and keys, pressed. On the ground, in the air, in the air over a cracked plate, on a held
# line and on a wall, every key written in the row is pressed as a player presses it, and what happens has to be
# what its tool says. Ctrl stands only while a press slams, under the weight on a plate; Shift only under the ball
# at speed. For the three pilots whose move wore the hook, and with the slam moved to another key.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const Icons := preload("res://src/ui/icons.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const Augments := preload("res://src/movement/augments.gd")
const AbilityBar := preload("res://src/ui/ability_bar.gd")
const AbilitySlots := preload("res://src/ui/ability_slots.gd")

const STEP_RATES := [60, 90, 120]

const PILOTS := ["pylon_engineer", "tarn", "line_splicer"]
const PLATE := "headrace_slam_plate"
const SELECTS := ["weapon", "special", "line"]
const HIGH := 14.0
# The dam's ball falls at more than twice the usual weight: thrown up over the plate, it is
# still well in the air when the key is pressed, a second later.
const HOP := 10.0

var t := T.new("row_keys_test")
var game
var player
var bar
var keyboard
var _heard := {}
var _ground := Vector3.ZERO
var _plate := Vector3.ZERO


# What slam_key() reads of a game, with the ground under the test's hand.
class Holder:
	extends Control

	class Kit:
		var hooked := false
		var mounted := false

		func on(_augment) -> bool:
			return true

	class Ball:
		var kit := Kit.new()
		var state := {"grounded": true}

		func slam_key_busy() -> bool:
			return false

		func in_set_piece() -> bool:
			return false

	class Fake:
		var player := Ball.new()

	var game := Fake.new()


func _initialize() -> void:
	_bumps()
	for pilot: String in PILOTS:
		await _pilot(pilot, false)
	await _pilot(PILOTS[0], true)
	quit(t.verdict())


func _open(pilot: String) -> void:
	seed(1)
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	player = game.player
	player.source = Intent.Scripted.new()
	game.flow.press_start()
	var index := 0
	for i in game.flow.classes.size():
		if game.flow.classes[i].id == pilot:
			index = i
	game.flow.choose_class(index)
	for i in 2000:
		await physics_frame
		if i > 40 and game.ctx.terrain.is_ready(1):
			break
	game.run.set_max_hp(99999.0)
	keyboard = Intent.Keyboard.new()
	keyboard.tuning = game.tuning
	bar = game.hud.ability_bar
	for slot in ["weapon", "movement", "special", "smash", "line", "ultimate"]:
		game.hud.profile.mark_discovered("tool:" + slot)
	var box: AABB = game.ctx.destructibles.bounds_of(PLATE)
	_plate = Vector3(box.get_center().x, box.end.y, box.get_center().z)
	_ground = player.shown_position()
	_ground.y = game.ctx.terrain.height(_ground.x, _ground.z) + 1.05
	game.events.hook_thrown_empty.connect(func(): _heard["threw"] = true)
	game.events.verb_failed.connect(func(verb: String, _reason: String, _at: Vector3): _heard[verb] = true)


func _pilot(pilot: String, moved: bool) -> void:
	await _open(pilot)
	var kept := InputMap.action_get_events("cl_haul")
	if moved:
		var other := InputEventKey.new()
		other.physical_keycode = KEY_G
		InputMap.action_erase_events("cl_haul")
		InputMap.action_add_event("cl_haul", other)
	var name := pilot + (", slam on G" if moved else "")
	var states := ["ground", "air", "plate"]
	if player.kit.on(Augments.GRAPPLE):
		states.append("line")
	if player.kit.on(Augments.PYLON):
		states.append("wall")
	for state: String in states:
		await _state(state)
		t.check("%s, %s: the ball is where the state says" % [name, state], player.state.grounded == (state in ["ground", "wall"]),
			"grounded %s at %s" % [player.state.grounded, player.shown_position()])
		if state == "air" and pilot == PILOTS[0]:
			await _flight(name)
			await _state(state)
		var row := _written()
		var slam := Glyphs.of("haul")
		var free := state in ["air", "plate"]
		t.check("%s, %s: %s stands under the slam only while a press slams" % [name, state, slam],
			row.has("smash") and (row["smash"].key == slam) == free and row.values().filter(func(e): return e.key == slam).size() == int(free),
			str(_keys_of(row)))
		_pictures("%s, %s" % [name, state], state, row, slam)
		for slot: String in row:
			await _press_shown("%s, %s" % [name, state], state, slot, row[slot].key)
		if not free and state != "line":
			await _state(state)
			t.check("%s, %s: and pressing %s there does not slam" % [name, state, slam], not (await _press(slam)).slam, slam)
	t.check("%s: a line and a wall were tried" % name, pilot == "tarn" or "line" in states and "wall" in states, str(states))
	InputMap.action_erase_events("cl_haul")
	for event in kept:
		InputMap.action_add_event("cl_haul", event)
	game.queue_free()
	await physics_frame
	await physics_frame


# A ride over bumps, hops shorter than the wait, writes no key. A real flight writes it by 0.2 s.
func _bumps() -> void:
	for hz: int in STEP_RATES:
		var holder := Holder.new()
		root.add_child(holder)
		var row: Control = AbilityBar.new()
		holder.add_child(row)
		row.set_process(false)
		row.set_physics_process(false)
		row.resting = false
		var ball = holder.game.player
		var written := 0
		var flight := -1.0
		var after := func(grounded: bool) -> bool:
			ball.state.grounded = grounded
			row._physics_process(1.0 / hz)
			var entry := AbilitySlots.slot("arc_slam", "ab_sable_smash", AbilitySlots.slam_key(holder.game), 0.0, 1, 1, "ready")
			entry["slot"] = "smash"
			row.update_slots([entry], Color.WHITE, "ring")
			row.step(1.0 / hz)
			return row.drawn_words().has("Ctrl")
		for hop in 6:
			for tick in int(0.14 * hz):
				written += int(after.call(false))
			for tick in 2:
				written += int(after.call(true))
		for tick in hz:
			if after.call(false):
				flight = float(tick + 1) / hz
				break
		var gone: bool = not after.call(true)
		t.check("%d Hz: bumps write no slam key, a flight writes it by 0.2 s, the ground takes it at once" % hz,
			written == 0 and flight > 0.0 and flight <= 0.2 and gone, "written %d ticks on bumps, in flight after %.3f s, gone %s" % [written, flight, gone])
		holder.queue_free()


# Held still, so that the row rests and writes all its keys.
func _state(state: String) -> void:
	player.source = Intent.Scripted.new()
	player.kit.mounted = false
	player.reset_to(_ground, Vector3.ZERO)
	player.body().gravity_scale = 1.0
	await _wait(0.3)
	match state:
		"air":
			player.body().gravity_scale = 0.0
			player.reset_to(_ground + Vector3.UP * HIGH, Vector3.ZERO)
		"plate":
			player.body().gravity_scale = 0.0
			player.reset_to(_plate + Vector3.UP * HIGH, Vector3.UP * HOP)
		"line":
			player.reset_to(_ground + Vector3.UP * HIGH, Vector3.ZERO)
			await _wait(0.1)
			player.grapple_to(_ground + Vector3.UP * (HIGH + 12.0), Vector3.DOWN)
		"wall":
			player.body().gravity_scale = 0.0
			player.reset_to(_ground + Vector3.UP * HIGH, Vector3.ZERO)
			player.kit.mounted = true
	game.camera.snap(Vector3.FORWARD)
	for slot: String in AbilityState.SLOTS:
		var tool = player.abilities.slot(slot)
		tool.charges = tool.max_charges
	await _wait(1.0)


# The same in the running game, on a ball that is moving.
func _flight(name: String) -> void:
	await _state("ground")
	player.body().gravity_scale = 0.0
	player.reset_to(_ground + Vector3.UP * HIGH, Vector3.FORWARD * 14.0)
	await _wait(0.2)
	var words: PackedStringArray = bar.drawn_words()
	t.check("%s: a moving ball in the air reads the slam's key by 0.2 s" % name,
		words.has(Glyphs.of("haul").trim_prefix("key_").capitalize()), str(words))


func _wait(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame
	await process_frame
	await process_frame


# The tools of the row that have a key written under them.
func _written() -> Dictionary:
	var out := {}
	for entry in bar.slots:
		if not bar.key_hidden(entry) and bar.key_presence(bar.slot_name(entry)) > 0.0:
			out[bar.slot_name(entry)] = entry
	# A tool with no key still has its place and its picture.
	for entry in bar.slots:
		if bar.slot_name(entry) == "smash" and not out.has("smash"):
			out["smash"] = entry
	return out


func _keys_of(row: Dictionary) -> Dictionary:
	var out := {}
	for slot in row:
		out[slot] = row[slot].key
	return out


func _picture(entry: Dictionary) -> String:
	return String(entry.get("shape", Icons.glyph_of(entry["icon"])))


func _pictures(label: String, state: String, row: Dictionary, slam: String) -> void:
	var smash := _picture(row["smash"]) if row.has("smash") else ""
	t.check("%s: the weight on a plate is the slam's alone, and a held line shows the winch" % label,
		smash == ("reel" if state == "line" else "slam") and row.keys().all(func(s): return s == "smash" or _picture(row[s]) != "slam")
		and (state != "line" or row["smash"].key == Glyphs.of("winch")) and (state == "line" or row["smash"].key in ["", slam]),
		"%s under %s" % [smash, row["smash"].key if row.has("smash") else "-"])
	for slot in row:
		if row[slot].key == Glyphs.of("boost"):
			t.check("%s: over Shift the ball at speed" % label, _picture(row[slot]) == "ball", _picture(row[slot]))


func _key(glyph: String, down: bool) -> void:
	var event: InputEvent
	if glyph in ["key_lmb", "key_rmb"]:
		event = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT if glyph == "key_lmb" else MOUSE_BUTTON_RIGHT
	else:
		event = InputEventKey.new()
		event.physical_keycode = OS.find_keycode_from_string(glyph.trim_prefix("key_").replace("_", " "))
		event.keycode = event.physical_keycode
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


# What a press of this key really does, read from the game.
func _press(glyph: String) -> Dictionary:
	var moving = player.abilities.slot(AbilityState.MOVEMENT)
	var charges: int = moving.charges
	var lined: bool = player.kit.hooked
	player.source = keyboard
	await _wait(0.1)
	_heard = {}
	var did := {"slam": false, "move": false, "line": false, "winch": false, "picked": "", "ult": false}
	if player.body().gravity_scale == 0.0 and not player.kit.mounted:
		player.body().gravity_scale = 0.2
	_key(glyph, true)
	for i in Engine.physics_ticks_per_second / 3:
		await physics_frame
		did.slam = did.slam or player.kit.slamming
		did.move = did.move or moving.charges < charges or moving.active
		did.line = did.line or _heard.has("threw") or _heard.has("harpoon") or player.kit.hooked and not lined
		did.winch = did.winch or player.kit.winching or _heard.has("winch")
		did.ult = did.ult or _heard.has("ultimate") or player.abilities.casting != ""
	did.picked = player.abilities.selected
	_key(glyph, false)
	await _wait(0.2)
	player.source = Intent.Scripted.new()
	return did


func _press_shown(label: String, state: String, slot: String, glyph: String) -> void:
	if glyph == "" or slot.begins_with("active"):
		return
	await _state(state)
	if slot in SELECTS:
		# The tool in hand has the trigger under it. With another in hand its own number stands there.
		if player.abilities.selected == slot:
			t.eq("%s: the %s tool in hand has the trigger" % [label, slot], glyph, Glyphs.of("fire"))
		player.abilities.selected = SELECTS[(SELECTS.find(slot) + 1) % SELECTS.size()]
		await _wait(0.1)
		glyph = _written()[slot].key
	var did := await _press(glyph)
	var ok := true
	match slot:
		"smash":
			ok = did.winch and not did.slam if state == "line" else did.slam
		"movement":
			# On a held line the hook button works the line that is already out, which counts as the move.
			ok = did.line or did.move if glyph == "key_rmb" else did.move
		"ultimate":
			ok = did.ult
		"fire":
			pass
		_:
			ok = did.picked == slot
	t.check("%s: %s does what the %s tool says" % [label, glyph, slot], ok, str(did))
	if slot != "smash":
		t.check("%s: and %s does not slam" % [label, glyph], not did.slam, str(did))
