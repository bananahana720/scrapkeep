extends SceneTree

# A Warden wears the hook's mark on a place high over a crowd. Who looks near that place means it: neither a small machine
# under the crosshair nor a beaten one that serves as a hook point takes the hook. Who looks away from it gets what is there.
# A post of the park in front of it, right under the crosshair, still gives a swing.
# The rope goes through no machine: with one in its way the hook's own mark goes to that one. What it shows the press takes.
# PLANT --plant-no-mark -> [near the marked place, the Warden takes the hook]

const T := preload("res://tests/support/t.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Augments := preload("res://src/movement/augments.gd")
const Harpoon := preload("res://src/movement/harpoon.gd")
const Intent := preload("res://src/movement/intent.gd")

const RATES := [60, 90, 120]
const BALL := Vector3(0.0, 200.0, 0.0)
const EYE := Vector3(0.0, 1.0, 5.0)
# The place on the Warden, and how far under it the Warden stands on the ground.
const PLACE := Vector3(0.0, 204.0, -28.0)
const FOOT := Vector3(0.0, 199.0, -28.0)
const WARDEN_RADIUS := 2.2
const SMALL := 0.8


class Machine extends StaticBody3D:
	var radius := SMALL
	var kind := "drone"
	var threat_level := 1.0
	var spec := {}

	func anchor_point(_point: Vector3, _from = null) -> Vector3:
		return global_position

	func anchor_velocity() -> Vector3:
		return Vector3.ZERO


class Big extends Machine:
	var marked := true

	func draws_hook() -> bool:
		return true

	func marks_hook() -> bool:
		return marked and not T.plant_active("--plant-no-mark")


var t := T.new("harpoon_marked_warden_test")
var _player
var _source := Intent.Scripted.new()
var _tuning := Tuning.new()
var _warden: Big
var _live: Machine
var _beaten: Machine
var _others: Array[Machine] = []
var _post := StaticBody3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var events := GameEvents.new()
	root.add_child(events)
	_player = PlayerBall.new()
	root.add_child(_player)
	_player.setup(_tuning, events, Vector3.ZERO)
	_player.source = _source
	_warden = _machine(Big.new(), WARDEN_RADIUS)
	_warden.set_meta(Augments.BODY_FROM, FOOT)
	_live = _machine(Machine.new(), SMALL)
	# As off_shift.gd leaves a beaten machine: no enemy any more, but the hook holds on to it.
	_beaten = _machine(Machine.new(), SMALL)
	_beaten.remove_from_group("enemy")
	_beaten.collision_layer = Augments.GRAPPLE_HANDLE_MASK
	_beaten.add_to_group(Augments.WORLD_ANCHOR_GROUP)
	_beaten.add_to_group(Augments.ANCHOR_GROUP)
	_beaten.add_to_group(Augments.BEATEN_GROUP)
	for i in 6:
		_others.append(_machine(Machine.new(), SMALL))
	var mount := Node3D.new()
	mount.set_meta("anchor_posts", 1)
	root.add_child(mount)
	_post.collision_layer = Augments.WORLD_MASK
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	box.shape.size = Vector3(0.6, 8.0, 0.6)
	_post.add_child(box)
	mount.add_child(_post)
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _near(hz)
		await _away(hz)
		await _in_the_way(hz)
		await _lock_gone(hz)
		await _lock_stays(hz)
		await _post_before(hz)
		await _rests(hz)
		await _press(hz)
	quit(t.verdict())


func _machine(body: Machine, radius: float) -> Machine:
	body.radius = radius
	body.collision_layer = Augments.ENEMY_MASK
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	shape.shape.radius = radius
	body.add_child(shape)
	body.add_to_group("enemy")
	root.add_child(body)
	return body


# A look so many degrees beside the nearer edge of the marked place.
func _look(edge_deg: float, side: float) -> Vector3:
	var to := PLACE - BALL - EYE
	return to.normalized().rotated(Vector3.UP, side * (deg_to_rad(edge_deg) + atan(WARDEN_RADIUS / to.length())))


# A crowd on the ground, off to both sides of the aim, and everything else out of the way.
func _clear() -> void:
	_warden.marked = true
	_warden.global_position = PLACE
	for i in _others.size():
		_others[i].global_position = Vector3(-14.0 - 2.0 * i if i % 2 == 0 else 14.0 + 2.0 * i, 200.0, -18.0 - 3.0 * i)
	for body: Machine in [_live, _beaten]:
		body.global_position = BALL + Vector3(0.0, 0.0, 60.0)
	_post.global_position = BALL + Vector3(0.0, 0.0, 80.0)
	_player.release_grapple()
	_player.chain.reset()
	_player.reset_to(BALL)
	_player.kit.rewind_left = 0.0


func _settle() -> void:
	await physics_frame
	await physics_frame
	_forget()


func _forget() -> void:
	_player.kit.aim = Augments.no_aim()
	_player.kit.lock_body = null
	_player.kit.lock_best.clear()


func _aim(look: Vector3) -> Dictionary:
	_player.kit.aim = Harpoon.target(_player.kit, _tuning, root.get_world_3d().direct_space_state, get_nodes_in_group("enemy"),
		BALL + EYE, look, BALL)
	return _player.kit.aim


func _name(body) -> String:
	return {_warden: "the Warden", _live: "the small machine", _beaten: "the beaten one"}.get(body, "nothing" if body == null else "another")


func _near(hz: int) -> void:
	for small: Machine in [_live, _beaten]:
		var wrong := PackedStringArray()
		for edge: float in [0.0, 2.0, 4.0, 5.5]:
			for side: float in [-1.0, 1.0]:
				for metres: float in [14.0, 24.0, 40.0]:
					_clear()
					small.global_position = BALL + EYE + _look(edge, side) * metres
					await _settle()
					var got = _aim(_look(edge, side)).get("body")
					if got != _warden:
						wrong.append("%.1f deg %.0f m: %s" % [edge * side, metres, _name(got)])
		t.check("near the marked place, the Warden takes the hook", wrong.is_empty(), "%d Hz, %s under the crosshair: %d of 24 wrong %s" % [
				hz, _name(small), wrong.size(), ", ".join(wrong.slice(0, 4))])


func _away(hz: int) -> void:
	for small: Machine in [_live, _beaten]:
		for side: float in [-1.0, 1.0]:
			_clear()
			small.global_position = BALL + EYE + _look(11.0, side) * 24.0
			await _settle()
			var got = _aim(_look(11.0, side)).get("body")
			t.check("away from it, what stands under the crosshair does", got == small, "%d Hz, %s: %s" % [hz, _name(small), _name(got)])
		_clear()
		_warden.marked = false
		small.global_position = BALL + EYE + _look(0.0, 1.0) * 20.0
		await _settle()
		var plain = _aim(_look(0.0, 1.0)).get("body")
		t.check("with no mark on the Warden too", plain == small, "%d Hz, %s: %s" % [hz, _name(small), _name(plain)])


func _in_the_way(hz: int) -> void:
	_clear()
	_live.global_position = BALL.lerp(PLACE, 0.45)
	await _settle()
	var look := (_live.global_position - BALL - EYE).normalized()
	var got = _aim(look).get("body")
	t.check("the rope goes through no machine: the one in its way is shown", got == _live, "%d Hz: %s" % [hz, _name(got)])


# The machine the hook aims at is destroyed while another one stands in the way to the marked place.
func _lock_gone(hz: int) -> void:
	var doomed := _machine(Machine.new(), SMALL)
	_clear()
	_live.global_position = BALL.lerp(PLACE, 0.45)
	doomed.global_position = BALL + EYE + _look(3.0, 1.0) * 14.0
	await _settle()
	_aim(_look(3.0, 1.0))
	var locked: bool = is_same(_player.kit.lock_body, doomed)
	doomed.free()
	var aim = _aim((_live.global_position - BALL - EYE).normalized())
	var got = aim.get("body") if aim is Dictionary else null
	t.check("the locked machine is gone: the aim goes on to the one that is there",
		locked and got == _live and is_same(_player.kit.lock_body, _live), "%d Hz, locked before: %s, now: %s" % [hz, locked, _name(got)])


# Just past the edge of the locked machine, with one farther off right under the crosshair.
func _lock_stays(hz: int) -> void:
	_clear()
	_live.global_position = BALL.lerp(PLACE, 0.45)
	var look := _look(3.0, 1.0)
	var locked := _others[0]
	var behind := _others[1]
	locked.global_position = BALL + EYE + look.rotated(Vector3.UP, deg_to_rad(0.3) + asin(SMALL / 14.0)) * 14.0
	behind.global_position = BALL + EYE + look * 24.0
	await _settle()
	var fresh = _aim(look).get("body")
	_forget()
	_player.kit.lock_body = locked
	var kept = _aim(look).get("body")
	t.check("a locked machine that is still there keeps the lock", fresh == behind and kept == locked,
		"%d Hz, without a lock the one behind: %s, with it the locked one: %s" % [hz, fresh == behind, kept == locked])


func _post_before(hz: int) -> void:
	for metres: float in [14.0, 45.0]:
		_clear()
		_post.global_position = BALL + EYE + _look(3.0, 1.0) * metres
		await _settle()
		var aim := _aim(_look(3.0, 1.0))
		var swing := aim.has("hook_point") and not aim.has("body")
		t.check("a post before the Warden under the crosshair gives a swing, one behind it does not", swing == (metres < 28.0),
			"%d Hz, %.0f m: %s" % [hz, metres, "the post" if swing else _name(aim.get("body"))])
	_clear()
	_post.global_position = BALL + EYE + _look(3.0, 1.0) * 14.0
	await _settle()
	var most := 0
	for step in 40:
		most = maxi(most, _flips(func(shake: float): return _aim(_look(3.0 + step * 0.1 + shake * 0.3, 1.0)).get("body")))
	t.check("a trembling aim at the post's edge does not jump", most <= 1, "%d Hz: %d changes at one place" % [hz, most])


# A hand that trembles, and a machine that trembles at the edge of the rope's way: one change at most.
func _rests(hz: int) -> void:
	for small: Machine in [_live, _beaten]:
		_clear()
		small.global_position = BALL + EYE + _look(7.0, 1.0) * 24.0
		await _settle()
		var most := 0
		for step in 60:
			most = maxi(most, _flips(func(shake: float): return _aim(_look(4.0 + step * 0.1 + shake * 0.3, 1.0)).get("body")))
		t.check("a trembling aim never makes the mark jump to and fro", most <= 1, "%d Hz, %s: %d changes at one place" % [hz, _name(small), most])
	_clear()
	await _settle()
	var worst := 0
	var way := BALL.lerp(PLACE, 0.45)
	for step in 20:
		var last = null
		var flips := 0
		for shake in 10:
			_live.global_position = way + Vector3.RIGHT * (0.3 + step * 0.06 + (0.08 if shake % 2 == 0 else -0.08))
			await physics_frame
			var body = _aim((PLACE - BALL - EYE).normalized()).get("body")
			flips += int(shake > 0 and body != last)
			last = body
		worst = maxi(worst, flips)
	t.check("nor does a machine at the edge of the rope's way", worst <= 1, "%d Hz: %d changes at one place" % [hz, worst])


func _flips(look: Callable) -> int:
	var last = null
	var out := 0
	for shake in 24:
		var body = look.call(1.0 if shake % 2 == 0 else -1.0)
		out += int(shake > 0 and body != last)
		last = body
	return out


# The aim wanders from the marked place out to a machine and back, and the press comes at another moment each time.
func _press(hz: int) -> void:
	for small: Machine in [_live, _beaten]:
		var wrong := 0
		var took := {}
		for moment in 10:
			_clear()
			small.global_position = BALL + EYE + _look(11.0, 1.0) * 24.0
			await _settle()
			var ticks := roundi((0.1 + moment * 0.08) * hz)
			var shown = null
			for tick in ticks:
				_player.reset_to(BALL)
				shown = _aim(_look(11.0 * sin(PI * tick / hz), 1.0)).get("body")
				if tick == ticks - 1:
					_source.hold = {"harpoon_held": true}
					_source.press = {"harpoon_pressed": true}
				await physics_frame
			await physics_frame
			_source.hold = {}
			var body = _player.kit.anchor_body if _player.kit.hooked else null
			took[body] = true
			wrong += int(body == null or body != shown)
		t.check("the press takes what the mark showed", wrong == 0, "%d Hz, %s: %d of 10 wrong" % [hz, _name(small), wrong])
		t.check("both were taken", took.has(_warden) and took.has(small), "%d Hz: %s" % [hz, ", ".join(took.keys().map(_name))])
