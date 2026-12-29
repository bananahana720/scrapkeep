# smoke: timeout=600s fixed-fps=15 (the real Pit and a run that is closed and continued, headless)
extends SceneTree

# The Pit's shaft is a hole 20 m deep with straight walls on the main line. A ball that drops in has to come out
# again and roll away, in every state of the stage in which nothing covers the hole. While the Warden's deck lies
# over it no air blows. The Continue here is a real one: the game is closed and the run read back from its file.

const Continued := preload("res://tests/support/continued_run.gd")
const Rig := preload("res://src/combat/pit_hoist_rig.gd")
const ShaftDraft := preload("res://src/world/shaft_draft.gd")
const T := preload("res://tests/support/t.gd")

const PIT := 3
const RATES := [60, 120]
const WAYS := ["wait", "forward", "jump", "round", "boost"]
const OUT_S := 6.0
# Long enough for a ball that turns on the side of the bowl to roll back into the hole.
const STAY_S := 14.0
const GRAVITY := 26.0

var _t: T
var _c
var _player


func _initialize() -> void:
	_t = T.new("pit_shaft_test")
	if _t.refused:
		return
	_c = Continued.new(self, "pit_shaft_test")
	_run.call_deferred()


func _run() -> void:
	_rules()
	var rate := Engine.physics_ticks_per_second
	await _c.start(PIT)
	_quiet()
	await _covered()
	await _killed_on_the_deck()
	_c.close()
	await _c.start(PIT)
	await _c.ticks(60)
	_c.game.flow.unseal()
	await _c.ticks(4)
	_c.game.flow.keep_now()
	_t.check("Continue after the win", await _c.again())
	await _c.built()
	_quiet()
	_t.check("the Warden stays beaten and its iron is not there", not is_instance_valid(_c.game.flow.warden) and not has_group(Rig.COVERS) and _c.game.flow.state_name() == "gates", _c.game.flow.state_name())
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		# A ball that rolls through a card of the open gate leaves the Pit: each rate starts with the cards put away.
		_c.game.build.gates.close()
		await _rolls_in(hz)
		for way: String in WAYS:
			await _gets_out(way, "%s, %d Hz" % [way, hz], Vector3(2.0, 0.0, 0.0))
	await _crosses_high()
	Engine.physics_ticks_per_second = rate
	_c.close()
	quit(_t.verdict())


func _quiet() -> void:
	_player = _c.game.player
	_c.game.ctx.calm = true
	_c.game.run.set_max_hp(99999.0)
	if T.plant_active("--plant-still-air"):
		_c.game.world.draft.shafts.clear()


func _mouth() -> Vector3:
	var at: Vector3 = _c.game.ctx.terrain.beacon_point(PIT)
	var rim: float = _c.game.ctx.terrain.height(at.x + 11.0, at.z)
	return Vector3(at.x, rim, at.z)


# From any place at any speed the push carries a ball on the way it goes, and never slows or turns it.
func _rules() -> void:
	var slow := []
	var turned := []
	for r: float in [0.0, 3.0, 6.0, 9.0]:
		for speed: float in [0.0, 1.0, 5.0, 14.0, 30.0]:
			for k in 8:
				var at := Vector2(0.0, r).rotated(TAU * k / 8.0)
				var going := Vector2(speed, 0.0)
				var push := ShaftDraft.away(at, going, Vector2.ZERO)
				var after := going + Vector2(push.x, push.z)
				if speed == 0.0 or speed >= ShaftDraft.DRIFTS_MPS:
					if after.length() < ShaftDraft.OUT_MPS - 0.01:
						slow.append([at, speed])
				if push.y != 0.0 or (speed >= ShaftDraft.DRIFTS_MPS and (absf(after.y) > 0.001 or after.x < speed - 0.001)):
					turned.append([at, speed])
	_t.eq("a thrown ball always leaves fast enough", slow, [])
	_t.eq("and is never slowed or turned", turned, [])
	_t.check("a ball that flies clear of the rim is left alone", ShaftDraft.clears(9.0, Vector3(-8.0, -3.5, 0.0), Vector3(40.0, 20.0, 0.0), GRAVITY))
	_t.check("one that would hit the wall is not", not ShaftDraft.clears(9.0, Vector3(-8.0, -12.0, 0.0), Vector3(20.0, 10.0, 0.0), GRAVITY))
	_t.check("nor one that is falling", not ShaftDraft.clears(9.0, Vector3(-8.0, -3.5, 0.0), Vector3(40.0, -1.0, 0.0), GRAVITY))


func _covered() -> void:
	var game = _c.game
	await _c.ticks(30)
	var mouth := _mouth()
	_t.check("the Warden's deck covers the shaft", is_instance_valid(game.flow.warden) and has_group(Rig.COVERS))
	_player.reset_to(mouth + Vector3.DOWN * 12.0, Vector3.ZERO)
	var fastest := -INF
	var steam := 0
	for i in 2 * Engine.physics_ticks_per_second:
		await physics_frame
		fastest = maxf(fastest, _player.body().linear_velocity.y)
		steam += game.world.draft.puffs.size()
	_t.check("no air blows under it", fastest < 5.0 and steam == 0, "fastest up %.1f m/s, %d puffs" % [fastest, steam])


# The Warden can die before its last prop is out. Then the iron goes at once and the shaft lies open.
func _killed_on_the_deck() -> void:
	var game = _c.game
	var warden = game.flow.warden
	_player.reset_to(_mouth() + Vector3(0.0, 4.0, -60.0), Vector3.ZERO)
	# The hoist opens its guard, and one blow takes more than it has left.
	warden.open_guard(2.0)
	await physics_frame
	_t.check("the hoist opens the Warden's guard", warden.staggered())
	warden.apply_posture_hit({"shatter": true, "take": 1, "dealt": 1000000.0})
	warden.take_damage(1000000.0)
	await _c.ticks(3 * Engine.physics_ticks_per_second)
	_t.check("the Warden dies with its deck whole and the way out opens", not is_instance_valid(warden) and not has_group(Rig.COVERS) and game.flow.state_name() == "gates", game.flow.state_name())
	await _gets_out("wait", "after a death on the deck", Vector3(2.0, 0.0, 0.0))


# Down the main line, hands off.
func _rolls_in(hz: int) -> void:
	var mouth := _mouth()
	var from := mouth + Vector3(0.0, 0.0, -45.0)
	from.y = _c.game.ctx.terrain.height(from.x, from.z) + 1.05
	_player.source.hold = {}
	_player.reset_to(from, Vector3(0.0, 0.0, 20.0))
	await _watch("wait", "rolls in along the main line, %d Hz" % hz)


func _gets_out(way: String, label: String, aside: Vector3) -> void:
	var at := _mouth() + aside
	at.y = _c.game.ctx.terrain.height(at.x, at.z) + 1.05
	_player.reset_to(at, Vector3.ZERO)
	await _watch(way, label)


# Plays one way of getting out, and then keeps its hands off to see that the ball does not come back.
func _watch(way: String, label: String) -> void:
	var game = _c.game
	var mouth := _mouth()
	var hz := float(Engine.physics_ticks_per_second)
	var deepest := 0.0
	var out := -1.0
	var turn := 0.0
	var leaves := 0.0
	var top := -INF
	game.camera.snap(Vector3.BACK)
	for i in roundi(OUT_S * hz):
		_play(way, i, hz, turn)
		turn += _player.body().linear_velocity.length() / 7.0 / hz + 0.3 / hz
		await physics_frame
		var local: Vector3 = _player.shown_position() - mouth
		deepest = minf(deepest, local.y)
		if deepest < -ShaftDraft.DEPTH:
			top = maxf(top, local.y)
		if deepest < -ShaftDraft.DEPTH and local.y > 0.0 and Vector2(local.x, local.z).length() > 12.0:
			out = i / hz
			var velocity: Vector3 = _player.body().linear_velocity
			leaves = Vector2(velocity.x, velocity.z).length()
			break
	_player.source.hold = {}
	var again := 0.0
	var way_out := PackedStringArray()
	for i in roundi(STAY_S * hz):
		await physics_frame
		if i % roundi(hz) == 0:
			var now: Vector3 = _player.shown_position() - mouth
			way_out.append("%.0f,%.0f,%.0f" % [now.x, now.y, now.z])
		again = minf(again, _player.shown_position().y - mouth.y)
	var end: Vector3 = _player.shown_position() - mouth
	_t.check("%s: out of the shaft" % label, out >= 0.0, "deepest %.1f m, top %.1f m, out after %.1f s with %.1f m/s" % [deepest, top, out, leaves])
	_t.check("%s: and stays out" % label, out >= 0.0 and again > -ShaftDraft.DEPTH, "ends %.0f m from the shaft with %.1f m/s, each second %s" % [Vector2(end.x, end.z).length(), _player.body().linear_velocity.length(), " ".join(way_out)])
	_t.check("%s: still in the Pit" % label, game.flow.stage() == PIT, "stage %s, %s" % [game.flow.stage(), game.flow.state_name()])


func _play(way: String, i: int, hz: float, turn: float) -> void:
	var clock := i / hz
	_player.source.hold = {} if way == "wait" else {"move": Vector2(0, 1)}
	if way in ["forward", "jump"] and i % roundi(hz) == 0:
		_c.game.camera.snap(Vector3.BACK.rotated(Vector3.UP, floorf(clock) * PI / 4.0))
	if way in ["round", "boost"]:
		_c.game.camera.snap(Vector3.BACK.rotated(Vector3.UP, turn))
	if way == "jump" and i % roundi(hz * 0.5) == 0:
		_player.source.press = {"jump_pressed": true}
	if way == "boost" and i % roundi(hz * 0.8) == 0:
		_player.source.press = {"boost_pressed": true, "movement_pressed": true, "jump_pressed": i % roundi(hz * 1.6) == 0}


# A ball that jumps the hole keeps its own flight.
func _crosses_high() -> void:
	var from := _mouth() + Vector3(0.0, 2.5, -12.0)
	_player.source.hold = {}
	_player.reset_to(from, Vector3(0.0, 9.0, 34.0))
	var kicked := false
	var before := 9.0
	var lowest := INF
	for i in roundi(0.8 * Engine.physics_ticks_per_second):
		await physics_frame
		var up: float = _player.body().linear_velocity.y
		var local: Vector3 = _player.shown_position() - _mouth()
		if absf(local.z) < 9.0:
			kicked = kicked or up > before + 1.0
			lowest = minf(lowest, local.y)
		before = up
	_t.check("a ball that flies over the hole is left alone", not kicked and lowest < INF, "lowest %.1f m over the rim" % lowest)
