extends SceneTree
# smoke: fixed-fps=60 timeout=240s

# The use key takes a piece from a rack only while the player sees its sign with the key on it. A ball rolls past the free
# gift and past pieces with a price, slow and fast, on the middle line and beside it, at 60, 90 and 120 Hz.

const Continued := preload("res://tests/support/continued_run.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const SPEEDS := [8.0, 16.0, 26.0]
const LANES := [0.0, -4.0]
const AT := Vector2(-62.0, -70.0)
const APPROACH := 24.0
const PAST := 14.0
const COGS := 5000
# Long enough to see the key and press it.
const SEEN_S := 0.4

var _t := T.new("rack_key_needs_sign_test")
var _c
var _game
var _racks
var _rack


func _initialize() -> void:
	_c = Continued.new(self, "rack_key_needs_sign_test")
	_run.call_deferred()


func _run() -> void:
	await _c.start(1)
	_game = _c.game
	_racks = _game.build.racks
	_game.ctx.calm = true
	for hz in RATES:
		Engine.physics_ticks_per_second = hz
		for kind in ["gift", "shop"]:
			for speed: float in SPEEDS:
				for lane: float in LANES:
					await _roll_past(kind, speed, lane)
	Engine.physics_ticks_per_second = 90
	await _press("gift", false)
	await _press("shop", false)
	await _press("gift", true)
	await _press("shop", true)
	await _c.built()
	_c.close()
	quit(_t.verdict())


func _hang(kind: String) -> void:
	_racks.clear()
	_game.run.start_pick = {"options": ["hot_rivets", "cogs", "core"], "taken": "" if kind == "gift" else "cogs", "rerolls_left": 0}
	_game.run.cogs = COGS
	var foot: Vector3 = _game.ctx.terrain.drop_point(AT.x, AT.y, 0.0)
	_rack = _racks.hang_gift(foot, Vector3.BACK, 1) if kind == "gift" else _racks.hang_shop(foot, Vector3.BACK, 1)


func _start(kind: String, speed: float, lane: float) -> void:
	_hang(kind)
	var from: Vector3 = _game.ctx.terrain.drop_point(AT.x + lane, AT.y - APPROACH, 1.05)
	_game.player.reset_to(from, Vector3.BACK * speed)
	_game.camera.snap(Vector3.BACK)


# One step on. The ball keeps its line and speed, so that only the rack and its sign are judged.
func _step(speed: float) -> float:
	var body: RigidBody3D = _game.player.body()
	body.linear_velocity = Vector3(0.0, body.linear_velocity.y, speed)
	await physics_frame
	return _game.player.ball_position().z - AT.y


func _shown() -> bool:
	var plate = _game.hud.rack_name.plate
	return plate.visible and plate.keycap != ""


func _roll_past(kind: String, speed: float, lane: float) -> void:
	_start(kind, speed, lane)
	var unseen := 0
	var seen := 0
	var gone := -APPROACH
	for i in ceili((APPROACH + PAST) / speed * Engine.physics_ticks_per_second * 1.5):
		var past := await _step(speed)
		if past > PAST:
			break
		if _racks.can_buy():
			seen += int(_shown())
			unseen += int(not _shown())
			gone = past
	var said := "%s, %d Hz, %.0f m/s, %.0f m aside" % [kind, Engine.physics_ticks_per_second, speed, lane]
	_t.check("%s: the key never works without its sign" % said, unseen == 0, "%d ticks, last %.1f m past the hooks" % [unseen, gone])
	_t.check("%s: and works while it is seen" % said, seen >= (SEEN_S if speed < 20.0 or kind == "gift" else 0.1) * Engine.physics_ticks_per_second, "%d ticks" % seen)


# A real press, while the sign is up or once it has gone and the hooks are still near.
func _press(kind: String, up: bool) -> void:
	_start(kind, 12.0, 0.0)
	var was_up := false
	var cogs: int = _game.run.cogs
	var parts: int = _rack.hooks.filter(func(hook) -> bool: return hook.part != null).size()
	var pressed_at := INF
	for i in 5 * Engine.physics_ticks_per_second:
		var past := await _step(12.0)
		if past > PAST:
			break
		was_up = was_up or _shown()
		if pressed_at == INF and (was_up and _shown() if up else past > 0.0 and not _shown() and past < 8.0):
			pressed_at = past
			_game.player.source.press["mount_pressed"] = true
			_game.player.source.press["interact_pressed"] = true
	var left: int = _rack.hooks.filter(func(hook) -> bool: return hook.part != null).size()
	_t.check("%s: a press %s the sign %s" % [kind, "with" if up else "without", "takes it" if up else "takes nothing and costs nothing"],
		pressed_at != INF and was_up and (left < parts) == up and (up or _game.run.cogs == cogs), "pressed at %.1f m, pieces %d then %d, cogs %d" % [pressed_at, parts, left, _game.run.cogs])
