extends SceneTree
# smoke: timeout=600s

# The loaded cart on the Pit's direct line, on the real ground with the real ball.
# 1. A ball that hits it at two speeds, in its middle and half a ball off, at 60 and 120 Hz, keeps KEEP of the speed it
#    has without the cart, is not thrown up and does not stop. The cart leaves and runs ahead of it.
# 2. Its rails stop no ball, straight or aslant, and nowhere hang over the ground.
# 3. It always breaks up at the same place, short of the Warden's ground.
# 4. A slow ball that comes past beside it is not held up, and one that rolls into it sends it off: at 2 to 28 m/s and
#    three physics rates it keeps KEEP of its speed.
# 5. It pays its scrap once, from behind and from the front, where a chock lies before it.
# PLANT --plant-wall -> [60 Hz, 16 m/s, 0.0 m off: the hit takes at most a twentieth of the speed], [60 Hz: a ball at 2 m/s sends the cart off and rolls on]: a solid stays where the cart stood
# PLANT --plant-high -> [moab_bench_cart, each rail: no rail hangs over the ground or is lost in it]: the rails lie 0.12 m higher

const Game := preload("res://src/game.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 3
const CART := "moab_bench_cart"
const KEEP := 0.95
const RUN_UP_M := 6.5
# Seconds after the hit in which the ball is watched.
const WATCH_S := 1.2
# So far a rail may stand over the ground, and so far be lost in it.
const HANG_M := 0.10
const LOST_M := 0.15
const ROLLS := [2.0, 3.0, 4.0, 8.0, 14.0, 28.0]

var _t := T.new("pit_cart_line_test")
var _game
var _row := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	await _until(func() -> bool: return _game.flow != null)
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _ticks(20)
	var map = _game.ctx.terrain.map_for(STAGE)
	_row = map.park.fall_rows.filter(func(row: Dictionary) -> bool: return row.id == CART)[0]
	var ends: Array[Vector3] = []
	for hz: int in [60, 120]:
		Engine.physics_ticks_per_second = hz
		for speed: float in [16.0, 25.0]:
			for off: float in [0.0, _radius()]:
				ends.append(await _check_hit(hz, speed, off))
	for speed: float in [12.0, 20.0]:
		ends.append(await _check_hit(120, speed, -_radius()))
	Engine.physics_ticks_per_second = 60
	_check_end(ends, map.park.landmark)
	_check_rails()
	await _check_aslant()
	await _check_past()
	await _check_every_speed()
	_game.queue_free()
	quit(_t.verdict())


func _radius() -> float:
	return 1.0


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _until(done: Callable, ticks := 1800) -> bool:
	for i in ticks:
		if done.call():
			return true
		await physics_frame
	return done.call()


func _fresh() -> void:
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	await _until(func() -> bool: return _game.ctx.terrain.is_ready(STAGE) and _game.world.falls != null)
	await _ticks(4)


func _height(x: float, z: float) -> float:
	return _game.ctx.terrain.height(x, z)


func _clear_cart() -> void:
	for part: String in _game.world.falls.parts_of(CART):
		_game.ctx.destructibles.settle_broken(part)


# Speed and climb of the ball, one pair a tick, and whether the cart went.
func _roll(from: Vector2, way: Vector2, speed: float, seconds: float) -> Dictionary:
	var ahead := Vector3(way.x, 0.0, way.y).normalized()
	_game.player.reset_to(Vector3(from.x, _height(from.x, from.y) + 1.05, from.y), ahead * speed)
	var flat: Array[float] = []
	var up: Array[float] = []
	var hit := -1
	for i in int(seconds * Engine.physics_ticks_per_second):
		await physics_frame
		var v: Vector3 = _game.player.state.velocity
		flat.append(Vector2(v.x, v.z).length())
		up.append(v.y)
		if hit < 0 and _game.world.falls.state_of(CART) != "held":
			hit = i
	return {"flat": flat, "up": up, "hit": hit, "at": _game.player.shown_position(), "scrap": int(_game.ctx.destructibles.loot().scrap)}


func _check_hit(hz: int, speed: float, off: float) -> Vector3:
	var tag := "%d Hz, %d m/s, %.1f m off" % [hz, int(speed), off]
	var from := Vector2(float(_row.at[0]) + off, float(_row.at[1]) - RUN_UP_M)
	var seconds := RUN_UP_M / speed + WATCH_S
	await _fresh()
	_clear_cart()
	var bare := await _roll(from, Vector2(0.0, 1.0), speed, seconds)
	await _fresh()
	if "--plant-wall" in OS.get_cmdline_user_args():
		_plant_wall()
	var got := await _roll(from, Vector2(0.0, 1.0), speed, seconds)
	_t.check("%s: the cart breaks loose" % tag, got.hit >= 0)
	var least := 1.0
	var thrown := 0.0
	for i in range(maxi(got.hit, 0), got.flat.size()):
		least = minf(least, got.flat[i] / bare.flat[i])
		thrown = maxf(thrown, got.up[i] - bare.up[i])
	_t.check("%s: the hit takes at most a twentieth of the speed" % tag, least >= KEEP, "least share %.3f" % least)
	_t.eq("%s: the cart pays its scrap once" % tag, got.scrap - bare.scrap, int(_row.scrap_reward))
	_t.check("%s: the ball is not thrown up" % tag, thrown < 0.5, "%.2f m/s" % thrown)
	print("MEASURE %s: keeps %.1f %%, up %.2f m/s, side %.2f m, without the cart %.1f m/s at the end, with it %.1f" % [
		tag, least * 100.0, thrown, got.at.x - bare.at.x, bare.flat[-1], got.flat[-1]])
	_t.check("%s: the cart comes to its end" % tag, await _until(func() -> bool: return _game.world.falls.state_of(CART) == "down", hz * 20))
	return _game.world.falls.rest_of(CART)


func _plant_wall() -> void:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(3.0, 2.4, 1.0)
	wall.add_child(shape)
	_game.world.falls.add_child(wall)
	wall.global_position = Vector3(float(_row.at[0]), _height(float(_row.at[0]), float(_row.at[1])) + 1.2, float(_row.at[1]))


func _check_end(ends: Array[Vector3], landmark: Dictionary) -> void:
	var apart := 0.0
	for end in ends:
		apart = maxf(apart, end.distance_to(ends[0]))
	print("MEASURE ends of %d runs: %s" % [ends.size(), str(ends)])
	_t.check("ten runs, one place where it breaks up", ends.size() == 10 and apart < 0.01, "%.2f m apart" % apart)
	var room := Vector2(ends[0].x - float(landmark.at[0]), ends[0].z - float(landmark.at[1])).length() - float(landmark.reach_m)
	_t.check("that is short of the Warden's ground", room > 20.0, "%.0f m" % room)


# Every rail track of the stage as it is laid: the middle of its two rails against the ground under it, and for this
# cart's own track each rail by itself.
func _check_rails() -> void:
	var laid := _game.world.falls.get_node("Load_" + CART) as Node3D
	var solid: Array = laid.find_children("*", "CollisionObject3D", true, false).filter(func(body: Node) -> bool: return body.collision_layer != 0)
	_t.check("nothing of the track or the wreck is solid", solid.is_empty(), str(solid))
	var tracks := 0
	for row: Dictionary in _game.ctx.terrain.map_for(STAGE).park.fall_rows:
		if row.kind != "rail_cart":
			continue
		tracks += 1
		var pieces: Array[Transform3D] = _game.world.falls.get_node("Load_%s/Rails" % row.id).get_meta("placements")
		var middle: Array[Transform3D] = []
		for i in range(0, pieces.size(), 2):
			middle.append(Transform3D(pieces[i].basis, (pieces[i].origin + pieces[i + 1].origin) * 0.5))
		_check_laid(row.id + ", the middle", middle)
		if row.id == CART:
			_check_laid(row.id + ", each rail", pieces)
	_t.eq("the stage has three rail tracks", tracks, 3)


func _check_laid(tag: String, pieces: Array[Transform3D]) -> void:
	var over := -INF
	var under := INF
	var where := Vector2.ZERO
	var lift := 0.12 if "--plant-high" in OS.get_cmdline_user_args() else 0.0
	for piece in pieces:
		for i in 9:
			var at := piece * Vector3(0.0, 0.0, i / 8.0 - 0.5)
			var gap := at.y + lift - _height(at.x, at.z)
			if gap > over:
				over = gap
				where.x = at.z
			if gap < under:
				under = gap
				where.y = at.z
	print("MEASURE %s: %d pieces, %.2f m over the ground at z %.0f, %.2f m under it at z %.0f" % [tag, pieces.size(), over, where.x, -under, where.y])
	_t.check("%s: no rail hangs over the ground or is lost in it" % tag, over <= HANG_M and -under < LOST_M, "%.2f over, %.2f under" % [over, -under])


# The stage as it is without the cart and its track.
func _fresh_bare() -> void:
	var rows: Array = _game.ctx.terrain.map_for(STAGE).park.fall_rows
	var place := rows.find(_row)
	rows.remove_at(place)
	await _fresh()
	rows.insert(place, _row)
	_t.check("the bare stage has no cart", _game.world.falls.get_node_or_null("Load_" + CART) == null)


# Over the track, straight and aslant, against the same line on the bare ground.
func _check_aslant() -> void:
	var bare := {}
	for with_track: bool in [false, true]:
		if with_track:
			await _fresh()
		else:
			await _fresh_bare()
		for degrees: float in [0.0, 20.0, 60.0]:
			var way := Vector2(0.0, 1.0).rotated(deg_to_rad(degrees))
			var got := await _roll(Vector2(0.0, -136.0) - way * 6.0, way, 16.0, 0.8)
			if not with_track:
				bare[degrees] = got
				continue
			var off := 0.0
			for i in got.up.size():
				off = maxf(off, maxf(absf(got.up[i] - bare[degrees].up[i]), absf(got.flat[i] - bare[degrees].flat[i])))
			print("MEASURE rails at %d degrees: %.2f to %.2f m/s, %.3f m/s from the bare ground at most" % [int(degrees), got.flat[0], got.flat[-1], off])
			_t.check("the ball rolls over the rails at %d degrees as over bare ground" % int(degrees), off < 0.05, "%.3f m/s" % off)


func _check_past() -> void:
	await _fresh()
	var past := await _roll(Vector2(3.2, -158.0), Vector2(0.0, 1.0), 4.0, 3.5)
	_t.check("a slow ball gets past beside the cart", past.at.z > -148.0 and _game.world.falls.state_of(CART) == "held", str(past.at))
	_t.eq("a cart nobody touched pays nothing", past.scrap, 0)
	for off: float in [0.0, 1.1]:
		await _fresh()
		var front := await _roll(Vector2(off, -143.0), Vector2(0.0, -1.0), 12.0, 1.0)
		_t.check("met from the front, %.1f m off, the cart goes" % off, front.hit >= 0)
		_t.eq("met from the front, %.1f m off, it pays its scrap once" % off, front.scrap, int(_row.scrap_reward))


# From a crawl to a boosted roll, into the middle of the cart. At every tick the ball keeps its share of the speed it has
# at that tick on the same stage without the cart.
func _check_every_speed() -> void:
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _fresh_bare()
		var bare := {}
		for speed: float in ROLLS:
			bare[speed] = await _roll(Vector2(0.0, -156.5), Vector2(0.0, 1.0), speed, 2.0)
		for speed: float in ROLLS:
			await _fresh()
			if "--plant-wall" in OS.get_cmdline_user_args():
				_plant_wall()
			var got := await _roll(Vector2(0.0, -156.5), Vector2(0.0, 1.0), speed, 2.0)
			var least := INF
			for i in got.flat.size():
				least = minf(least, got.flat[i] / maxf(bare[speed].flat[i], 0.01))
			var behind: float = bare[speed].at.z - got.at.z
			print("MEASURE %d Hz, the middle at %d m/s: the cart goes at tick %d, the ball keeps %.1f %%, ends %.2f m behind the bare roll" % [
				hz, int(speed), got.hit, least * 100.0, behind])
			_t.check("%d Hz: a ball at %d m/s sends the cart off and rolls on" % [hz, int(speed)],
				got.hit >= 0 and least >= KEEP and absf(behind) < 0.2, "keeps %.3f, %.2f m behind" % [least, behind])
	Engine.physics_ticks_per_second = 60
