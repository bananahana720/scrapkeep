extends SceneTree
# smoke: timeout=1500s fixed-fps=90 --table=park (the real parks, every pilot, 60, 90 and 120 Hz)

# A cache for a boost (its park row says `bar: "blazing"`). On the live Dam, where the slope brings a plain roll as fast
# as a boosted one:
# - Every pilot opens it with the pilot's own boost key, pressed once on the way down, and one part comes out.
# - Without a boost a slow and a fast roll both go straight through and leave with at least 95 % of the speed the same
#   roll has through the open cache. The part stays sealed in, and the cage above swings.
# - The boost is ready again before a second try could reach the wall: nobody waits long.
# - The sign names the key only while a press counts, and shows when a boost would open the cache.
# - A slam does not open it, and a plain cache still opens for an ordinary ram.
# - The Sinkhole's cache has rock behind it, so it is not open at both ends: a plain roll is stopped by its front.
# PLANT --plant-any-speed -> the row's rule is gone, and a plain roll takes the part.
# PLANT --plant-no-way-through -> the walls stay up before a plain roll, and it is stopped.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Activities := preload("res://src/world/activities.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const ROLL_M := 50.0
const PRESS_M := 26.0
const SHORT_M := 25.0
const FAST_MS := 40.0
const KEEPS := 0.95
const PAST_M := -12.0
const ROLL_S := 6.0
const READY_S := 5.0

var _t := T.new("blazing_cache_test")
var _game
var _src := Intent.Scripted.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var before := Engine.physics_ticks_per_second
	var pilots: Array = ClassDef.all()
	# One pilot alone, for a quick look: --pilot=<id>.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--pilot="):
			pilots = pilots.filter(func(def): return def.id == arg.trim_prefix("--pilot="))
	for i in pilots.size():
		await _start(pilots[i].id)
		for hz: int in RATES:
			Engine.physics_ticks_per_second = hz
			await _stage(1)
			await _pilot("%s, %d Hz" % [pilots[i].id, hz])
		Engine.physics_ticks_per_second = before
		if i == 0:
			await _stage(1)
			await _other_ways()
			await _stage(4)
			await _balcony()
			for stage: int in [3, 5]:
				await _stage(stage)
				await _level_lane()
		_game.free()
		await process_frame
	quit(_t.verdict())


func _start(pilot: String) -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_game.ctx.calm = true
	_game.flow.force_warden = false
	_game.player.source = _src
	_game.flow.press_start()
	_game.flow.choose_class(_game.flow.classes.find_custom(func(def): return def.id == pilot))
	_game.run.set_max_hp(99999.0)


func _stage(stage: int) -> void:
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	var waited := 0
	while waited < 900 and not (waited > 2 and _game.world.activities.is_built()):
		await physics_frame
		waited += 1
	for s in _barred():
		s.set_meta("boost_cache", true)
		if T.plant_active("--plant-any-speed"):
			s.rule.erase("boost_only")
		if T.plant_active("--plant-no-way-through"):
			s.rule["through"] = false


func _barred() -> Array:
	return _game.world.activities.sites.filter(func(s): return is_instance_valid(s) and (s.rule.has("boost_only") or s.has_meta("boost_cache")))


func _pilot(who: String) -> void:
	var barred := _barred()
	if not _t.check(who + ": the Dam has one cache for a boost", barred.size() == 1, str(barred.size())):
		return
	var s = barred[0]
	var slow := await _roll(s, _game.ctx.tuning.f("cruise"), false)
	_t.check(who + ": a plain roll goes through and leaves the part", slow.past and not s.done and s.pickup == null and s.wall.visible, str(slow))
	_t.check(who + ": the cage swings, and the sign stays dull", slow.swung and not slow.lit, str(slow))
	var fast := await _roll(s, FAST_MS, false)
	_t.check(who + ": a fast roll goes through and leaves the part", fast.past and not s.done and s.pickup == null, str(fast))
	await _until_ready()
	var parts: int = _game.run.parts.size()
	var hit := await _roll(s, _game.ctx.tuning.f("cruise"), true)
	_t.check(who + ": one press of the boost key opens it", s.done and not s.wall.visible and hit.past, str(hit))
	_t.check(who + ": the sign glows on the way to the wall", hit.lit, str(hit))
	_t.check(who + ": the part comes out", _game.run.parts.size() > parts or s.pickup != null, "%d parts, %d before" % [_game.run.parts.size(), parts])
	_src.hold = {}
	var wait := await _until_ready()
	_t.check(who + ": the boost is soon ready again", wait <= READY_S, "%.1f s" % wait)
	var slow_open := await _roll(s, _game.ctx.tuning.f("cruise"), false)
	var fast_open := await _roll(s, FAST_MS, false)
	_t.check(who + ": a plain roll keeps its speed", slow.out >= slow_open.out * KEEPS, "%.1f m/s, %.1f through the open cache" % [slow.out, slow_open.out])
	_t.check(who + ": a fast roll keeps its speed", fast.out >= fast_open.out * KEEPS, "%.1f m/s, %.1f through the open cache" % [fast.out, fast_open.out])


# From ROLL_M up the lane at `speed`, held down the lane, to well behind the cache. With `boosted` the pilot's boost key is
# pressed once, PRESS_M before the wall, and held as a player holds it.
func _roll(s, speed: float, boosted: bool, from_m := ROLL_M) -> Dictionary:
	var into: Vector3 = -s.global_basis.z.normalized()
	var from: Vector3 = s.global_position - into * from_m
	_src.hold = {}
	_game.player.reset_to(_game.ctx.terrain.drop_point(from.x, from.z, Tuning.RADIUS + 0.05), into * speed)
	_game.player.set_velocity_now(into * speed)
	_game.camera.snap(into)
	var seen := {"past": false, "out": 0.0, "lit": false, "swung": false, "at": 0.0}
	var pressed := false
	for i in int(ROLL_S * Engine.physics_ticks_per_second):
		var z: float = s.to_local(_game.player.shown_position()).z
		var hold := {"move": _stick(into)}
		if boosted and z < PRESS_M and z > 0.0:
			hold["shift_held"] = true
			hold["shift_pressed"] = not pressed
			pressed = true
		_src.hold = hold
		await physics_frame
		z = s.to_local(_game.player.shown_position()).z
		seen.at = z
		if s.lock != null:
			seen.lit = seen.lit or (z > 0.0 and s.lock.armed())
			seen.swung = seen.swung or s.lock.swinging()
		if z < PAST_M:
			seen.past = true
			seen.out = _game.player.state.velocity.dot(into)
			break
	_src.hold = {}
	return seen


# How long until the pilot's boost can be used again, in seconds.
func _until_ready() -> float:
	var waited := 0
	while not _game.player.verb_ready("boost") and waited < 20 * Engine.physics_ticks_per_second:
		await physics_frame
		waited += 1
	return float(waited) / Engine.physics_ticks_per_second


func _other_ways() -> void:
	var acts = _game.world.activities
	var s = _barred()[0]
	_game.player.reset_to(_game.ctx.terrain.drop_point(s.global_position.x, s.global_position.z + 40.0, 2.0))
	await _until_ready()
	acts._slammed(s.to_global(Vector3(0.0, 0.0, 3.0)), _game.player.slam_strength(_game.ctx.tuning.f("cruise")) * Activities.SLAM_MIN_PER_CRUISE * 1.5)
	await physics_frame
	_t.check("a slam does not open it", not s.done and s.wall.visible)
	var plain = acts.sites.filter(func(x): return is_instance_valid(x) and x.row_id == "rim_cache")[0]
	_t.check("a plain cache carries no cage and no sign", plain.lock == null and s.lock != null)
	var glyphs = _game.hud.key_glyphs
	var key: String = Glyphs.of("boost")
	var into: Vector3 = -s.global_basis.z.normalized()
	for row: Array in [[90.0, false], [24.0, true], [-4.0, false]]:
		var at: Vector3 = s.global_position - into * float(row[0])
		for i in 20:
			_game.player.reset_to(_game.ctx.terrain.drop_point(at.x, at.z, 1.05), into * 24.0)
			_game.camera.snap(into)
			await physics_frame
		_t.check("%.0f m before the wall the boost's key %s" % [row[0], "stands at the sign" if row[1] else "is not asked for"],
			(key in glyphs.shown_glyphs() and glyphs.prompt_point("boost").is_equal_approx(s.lock.sign_place())) == row[1],
			"%s, key %s" % [glyphs.shown_glyphs(), key])
	_game.player.reset_to(_game.ctx.terrain.drop_point(plain.global_position.x, plain.global_position.z + 40.0, 2.0))
	await _until_ready()
	var way: Vector3 = -plain.global_basis.z.normalized()
	var ram: float = acts.ram_bar() + 2.0
	_game.player.reset_to(_game.ctx.terrain.drop_point(plain.global_position.x - way.x * 7.0, plain.global_position.z - way.z * 7.0, 1.05), way * ram)
	for i in 60:
		_game.player.set_velocity_now(way * ram)
		await physics_frame
		if plain.done:
			break
	_t.check("a plain cache opens for an ordinary ram", plain.done, "%.1f m/s" % ram)


# The caches of the Pit and the Islands stand on level ground with a short way up to them.
func _level_lane() -> void:
	for s in _barred():
		var fast: float = _game.world.activities.ram_bar() * 2.0
		var plain := await _roll(s, fast, false, SHORT_M)
		_t.check("%s: a plain roll goes through and leaves the part" % s.row_id, plain.past and plain.swung and not s.done, str(plain))
		await _until_ready()
		var hit := await _roll(s, _game.ctx.tuning.f("cruise"), true, SHORT_M)
		_t.check("%s: a boost opens it" % s.row_id, s.done and hit.past, str(hit))
		await _until_ready()
		var open := await _roll(s, fast, false, SHORT_M)
		_t.check("%s: a plain roll keeps its speed" % s.row_id, plain.out >= open.out * KEEPS, "%.1f m/s, %.1f through the open cache" % [plain.out, open.out])


func _balcony() -> void:
	var s = _barred()[0]
	_t.check("the Sinkhole's cache is closed at the back", not bool(s.rule.get("through", false)), s.row_id)
	var into: Vector3 = -s.global_basis.z.normalized()
	var acts = _game.world.activities
	await _until_ready()
	await _ram(s, into, acts.ram_bar() * 1.6, false)
	_t.check("the Sinkhole's front holds a plain ram, and the cage swings", not s.done and s.wall.visible and s.wall.collision_layer != 0 and s.lock.swinging(),
		"done %s" % s.done)
	await _until_ready()
	await _ram(s, into, acts.ram_bar() * 1.1, true)
	_t.check("a boost opens it, and its back wall stands", s.done and not s.wall.visible and s.back_wall.visible and s.back_wall.collision_layer != 0,
		"done %s" % s.done)


func _ram(s, into: Vector3, speed: float, boosted: bool) -> void:
	for i in 5 * Engine.physics_ticks_per_second:
		if not s.lock.swinging():
			break
		await physics_frame
	var from: Vector3 = s.global_position - into * 11.0
	_game.player.reset_to(_game.ctx.terrain.drop_point(from.x, from.z, 1.05), into * speed)
	_game.player.set_velocity_now(into * speed)
	_game.camera.snap(into)
	for i in Engine.physics_ticks_per_second:
		_src.hold = {"move": _stick(into), "shift_held": boosted, "shift_pressed": boosted and i == 1}
		await physics_frame
		if s.done or s.lock.swinging():
			break
	_src.hold = {}


func _stick(wish: Vector3) -> Vector2:
	var yaw: float = _game.camera.yaw
	return Vector2(wish.dot(Vector3(cos(yaw), 0.0, -sin(yaw))), wish.dot(Vector3(-sin(yaw), 0.0, -cos(yaw)))).normalized()
