extends SceneTree
# smoke: fixed-fps=60

# From the real key to the first thing that happens, for every key of a fight, in a real park, at 60, 90 and 120 ticks a
# second. The first tick after the press answers it, so a lost tick turns up here.
# PLANT --plant-late -> [the key answers in time]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const T := preload("res://tests/support/t.gd")


# Keeps the keys back for so many polls. For the planted fault.
class LateKeys:
	extends Intent.Source

	var keys: Intent.Source
	var held_back: Array = []

	func poll(out) -> void:
		keys.poll(out)
		held_back.append({"jump": out.jump_pressed, "shift": out.shift_pressed, "fire": out.fire_pressed, "fires": out.fire_held})
		var now: Dictionary = held_back.pop_front() if held_back.size() > 3 else {"jump": false, "shift": false, "fire": false, "fires": false}
		out.jump_pressed = now.jump
		out.shift_pressed = now.shift
		out.fire_pressed = now.fire
		out.fire_held = now.fires


const RATES := [60, 90, 120]
const FLAT_SHELF := Vector3(-45.0, 15.0, 6.0)
const ROLLS := 12.0
# A change of speed within one tick that only a key makes.
const JOLT := 3.0

var t := T.new("input_timeline_test")
var _game
var _player
var _told := ""


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _ticks(60)
	_game.run.set_max_hp(99999.0)
	var def: Resource = ClassDef.by_id("pylon_engineer")
	_game.run.class_def = def
	_player.fit_class(def)
	var keys := Intent.Keyboard.new()
	keys.tuning = _game.tuning
	_player.source = keys
	if T.plant_active("--plant-late"):
		_player.source = LateKeys.new()
		_player.source.keys = keys
	_game.events.shot_fired.connect(func(_id, _from, _to): _told = "shot")
	_game.events.active_fired.connect(func(_id, _at, _count): _told = "active")
	_game.events.ultimate_started.connect(func(_id, _path, _from, _to, _s): _told = "ultimate")
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _key(hz, "jump", KEY_SPACE)
		await _key(hz, "boost", KEY_SHIFT)
		await _key(hz, "slam", KEY_CTRL, 8.0)
		await _key(hz, "shot", MOUSE_BUTTON_LEFT)
		await _key(hz, "hook", MOUSE_BUTTON_RIGHT)
		await _key(hz, "active", KEY_F)
		await _key(hz, "ultimate", KEY_Q)
	_game.free()
	quit(t.verdict())


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func _key(hz: int, what: String, key: int, height := 0.0) -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	_player.kit.drop_line("reset")
	_player.reset_to(_game.ctx.terrain.drop_point(FLAT_SHELF.x, FLAT_SHELF.z, 1.0) + Vector3.UP * (0.1 + height), Vector3.FORWARD * ROLLS)
	_player.abilities.refill()
	_player.state.boost_cooldown = 0.0
	_game.combat.actives.rack("magnet_sling")
	_game.combat.actives.charges = 1
	_game.combat.ultimate.meter.locked = false
	_game.combat.ultimate.meter.refund(_game.combat.ultimate.meter.CAP)
	@warning_ignore("integer_division")
	await _ticks(hz / 4)
	await process_frame
	_told = ""
	var before: Vector3 = _player.body().linear_velocity
	var from := Engine.get_physics_frames()
	var after := -1
	_send(key, true)
	@warning_ignore("integer_division")
	for tick in hz / 2:
		await physics_frame
		var now: Vector3 = _player.body().linear_velocity
		var moved: bool = (now - before).length() > JOLT
		before = now
		if moved and (what == "jump" or what == "boost"):
			_told = "velocity"
		if what == "slam" and _player.kit.slamming:
			_told = "slam"
		if what == "hook" and (_player.kit.hooked or _player.kit.empty_age >= 0.0):
			_told = "hook"
		if _told != "":
			after = Engine.get_physics_frames() - from
			break
	_send(key, false)
	# The wait sees what a tick did at the start of the next one.
	var ticks := after - 1 if after >= 0 else -1
	t.check("the key answers in time", ticks == 1, "%s at %d Hz: tick %d, %.0f ms, %s" % [what, hz, ticks, 1000.0 * ticks / hz, _told])
	await _ticks(hz)


func _send(key: int, down: bool) -> void:
	var event: InputEvent
	if key == MOUSE_BUTTON_LEFT or key == MOUSE_BUTTON_RIGHT:
		event = InputEventMouseButton.new()
		event.button_index = key
	else:
		event = InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()
