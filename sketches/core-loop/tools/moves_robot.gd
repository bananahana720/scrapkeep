extends "res://tools/table_robot.gd"

# The fighting robot, and what its throws strike. It leaps where nothing is near, and on the beat it throws the machine that
# rings at the thickest group in reach. It measures what the moves of the ball are worth; no test judges by it.
# With moves in hand it waits for two machines in reach; SAVES=0 throws always. CLOCK=180 begins at the third minute of the park.
#   LEADS=0 aims at where a machine is, not where it will be. ALONE=0 lets the gun go off with a throw. DIAL=0 takes the moves out. AIM=near throws at the nearest one instead. LEAPS=0 leaves the leaps out.
#   SKILL=average misses the beat or the press in half of the cases, leaps half as often, and aims at the nearest one at once.
# More settings by environment: see table_robot.gd. Start it the same way, with PLAN=fight.
@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast", "unsafe_call_argument")
const MusicBeat := preload("res://src/core/music_beat.gd")
const BEAT_S := 0.465
# How long after a throw a hit still is its doing, the reach of a throw, and how close machines stand in one group.
const STRIKES_S := 1.6
const REACH_M := 34.0
const GROUP_M := 12.0
# It takes so long to turn before it presses: a machine rings for 1.2 s.
const RINGS_S := 1.0
const LEAPS_FROM_MPS := 17.0
const CLEAR_M := 30.0
const WATCHES_S := 0.6
const PULLS_AFTER_S := 0.3
const BURSTS_AT_M := 5.0
const SECOND_LEAP := 24
const AVERAGE := 0.5


# One throw on the beat.
class Throw:
	var at_s := 0.0
	var moves := 0
	var bursts := false
	# Whether this machine came back from the throw before.
	var again := false
	var in_reach := 0
	var struck := {}
	# The machine it aimed at: how many degrees off the throw left, how far and how much higher it stood.
	var way := Vector3.ZERO
	var aimed: Node3D
	var off := -1.0
	var far := 0.0
	var up := 0.0
	# How close it came to that one, and how far that one had moved by then.
	var least := INF
	var moved := 0.0
	var stood := Vector3.ZERO
	var from := Vector3.ZERO
	var id := 0
	# What ended it, and how far it came.
	var ends := ""
	var flew := 0.0
	# When the machine it was meant for was beaten, and whether by this throw.
	var aimed_id := 0
	var gone_s := -1.0
	var last := Vector3.ZERO
	var vel := Vector3.ZERO
	var left := 0.0


var throws: Array[Throw] = []
var kinds := {}
var lost := 0
var _moves_now := 0
var _best: Node3D
var _rang := 0
var _rang_back := false
var _ticks := 0.0
var _alive_sum := 0.0
var _lines := 0
var _since_leap := 0
# How the moves went that were in hand: when the first came and the last, and what ended them.
var _since_move := 0.0
var _last_move := 0.0
var _carried_s := 0.0
var _ends := {}
# What became of the machines that rang: how many while moves were in hand, and how many of each were not thrown.
var _ring_id := 0
var _ring_moves := 0
var _ring_threw := false
var _ring_open := 0
var _ring_dull := false
var _rings := {false: 0, true: 0}
var _missed := {false: 0, true: 0}
var _saved := 0
var _hurt_at := -INF
var _airborne_at := -INF
var _returning := 0
var _returns := 0
var _caught := 0
var _beacon := false
var _near_beacon := false
var _beacons := 0
var _pulls := 0
var _struck_before := 0
var _struck_home := 0
var _taken := 0
# How many presses threw one machine at least, two, three.
var _presses := {}
var _in_press := 0
var _pressed_at := -1.0


func _enter() -> void:
	ChallengeDials.set_overrides({"park.moves": float(setting("DIAL", "1")), "beat.throw_alone": float(setting("ALONE", "1")), "beat.leads": float(setting("LEADS", "1"))}, true)
	await super()
	ctx.root.get(&"world").director.set_clock(float(setting("CLOCK", "180")))
	if setting("STYLE", "") != "":
		ctx.spawner.machine_throw.style = func() -> String: return setting("STYLE", "")
	MusicBeat.heard = func() -> Vector2: return Vector2(fposmod(clock, BEAT_S), BEAT_S)
	ctx.events.table_move.connect(func(kind: String, _steps: int) -> void:
		if kind == "":
			lost += 1
			_ended_moves("a blow" if clock - _hurt_at < 0.1 else "a poor landing" if clock - _airborne_at < 0.3 else "other")
		else:
			if _last_move == 0.0:
				_since_move = clock
			_last_move = clock
			_lines += int(ctx.spawner.machine_throw.sends_next() == 1)
			kinds[kind] = int(kinds.get(kind, 0)) + 1)
	ctx.events.machine_thrown.connect(_on_thrown)
	ctx.events.player_blow.connect(func(_blow: Dictionary) -> void: _hurt_at = clock)
	ctx.events.enemy_pinned.connect(func(victim: Node3D, _damage: float) -> void:
		if not throws.is_empty() and clock - throws.back().at_s <= STRIKES_S:
			throws.back().struck[victim.get_instance_id()] = true)


# Tally: a player who is good rolls over the beacon when someone stands round it. An average one does in half of the cases.
func _note_beacon() -> void:
	var beacon: Object = ctx.spawner.throw_beacon
	if beacon.stands() != _beacon:
		_beacon = not _beacon
		_beacons += int(_beacon)
		_taken += int(not _beacon and _near_beacon)
	if _beacon and (_beacons % 2 == 0 if _average() else _gathers(beacon.place())):
		var to: Vector3 = (beacon.place() - ball.ball_position()).slide(Vector3.UP)
		_near_beacon = to.length() < 6.0
		if to.length() > 1.0:
			_push(to.normalized(), false)


func _gathers(at: Vector3) -> bool:
	return get_nodes_in_group("enemy").any(func(foe: Node3D) -> bool: return not foe.is_dead() and foe.global_position.distance_to(at) < 8.0)


func _note_returns(throwing: Object) -> void:
	var now: int = throwing.returning.size()
	if now > _returning:
		_returns += 1
	elif now < _returning:
		_caught += int(throwing.ringing != null and throwing.ringing.worn > 0)
	_returning = now


func _average() -> bool:
	return setting("SKILL", "") == "average"


func _ended_moves(why: String) -> void:
	if _last_move == 0.0:
		return
	_ends[why] = int(_ends.get(why, 0)) + 1
	_carried_s += clock - _since_move
	_last_move = 0.0


# Follows the machine that rings from the first tick to the last.
func _note_ring(rings: Object) -> void:
	var id: int = rings.id if rings != null else 0
	if id == _ring_id:
		_ring_moves = maxi(_ring_moves, _moves_now)
		if rings != null:
			_ring_open = maxi(_ring_open, _others().size())
		return
	if _ring_id != 0:
		_rings[_ring_moves > 0] += 1
		if not _ring_threw:
			_missed[_ring_moves > 0] += 1
			_saved += int(_ring_moves > 0 and _ring_open < 2)
	_ring_id = id
	_ring_moves = _moves_now
	_ring_threw = false
	_ring_open = 0
	_ring_dull = _average() and rng.randf() < AVERAGE


func _on_thrown(enemy: Node3D, from: Vector3, way: Vector3, on_beat: bool) -> void:
	_ring_threw = true
	if clock != _pressed_at:
		_pressed_at = clock
		_in_press = 0
	_in_press += 1
	_presses[_in_press] = int(_presses.get(_in_press, 0)) + 1
	# One press may throw three.
	if not on_beat or (not throws.is_empty() and throws.back().at_s == clock):
		return
	var one := Throw.new()
	one.at_s = clock
	one.moves = _moves_now
	if _moves_now > 0:
		_ended_moves("a throw")
	one.in_reach = _others().size()
	one.way = way
	one.again = _rang_back
	if is_instance_valid(_best):
		one.aimed = _best
		one.off = rad_to_deg(way.slide(Vector3.UP).angle_to((_best.global_position - from).slide(Vector3.UP)))
		one.far = _best.global_position.distance_to(from)
		one.up = _best.global_position.y - from.y
		one.aimed_id = _best.get_instance_id()
		one.stood = _best.global_position
	one.from = from
	one.id = enemy.get_instance_id() if enemy != null else _rang
	throws.append(one)


# The machines in reach of a throw and in sight, without the one that rings.
func _others() -> Array[Node3D]:
	var rings: Object = ctx.spawner.machine_throw.ringing
	var out: Array[Node3D] = []
	for foe: Node3D in get_nodes_in_group("enemy"):
		if not foe.is_dead() and (rings == null or foe.get_instance_id() != rings.id) and foe.global_position.distance_to(ball.ball_position()) <= REACH_M and in_sight(ball.ball_position(), foe.global_position):
			out.append(foe)
	return out


func _physics_process(delta: float) -> bool:
	var out := super(delta)
	if not ready or out:
		return out
	_ticks += 1.0
	_alive_sum += get_nodes_in_group("enemy").size()
	_watch()
	var throwing: Object = ctx.spawner.machine_throw
	_moves_now = throwing.sends_next()
	if not ball.state.grounded:
		_airborne_at = clock
	if _moves_now == 0 and _last_move != 0.0 and clock - _last_move > 0.1:
		_ended_moves("their time")
	_note_ring(throwing.ringing)
	if throwing.ringing != null:
		_rang = throwing.ringing.id
		_rang_back = throwing.ringing.back or throwing.ringing.worn > 0
	_note_returns(throwing)
	# Tarn: a player who is good goes to the place where the machine comes down. An average one does in half of the cases.
	_note_beacon()
	if not throws.is_empty() and not throwing.returning.is_empty() and throws.back().struck.size() > _struck_before:
		_struck_home += throws.back().struck.size() - _struck_before
		_struck_before = throws.back().struck.size()
	if throwing.coming() != null and (not _average() or _returns % 2 == 0):
		var to: Vector3 = (throwing.coming().to - ball.ball_position()).slide(Vector3.UP)
		if to.length() > 2.0:
			_push(to.normalized(), false)
	if throwing.ringing != null:
		for key: String in ["fire_held", "fire_pressed", "boost_pressed"]:
			src.hold.erase(key)
			src.press.erase(key)
		# It turns as soon as one rings, as a player does, and presses on the beat.
		_look()
		var waits := _moves_now > 0 and setting("SAVES", "1") != "0" and not _average() and _others().is_empty()
		if throwing.ringing.left < RINGS_S and MusicBeat.on_time() and not waits and not _ring_dull:
			src.press["fire_pressed"] = true
	elif setting("LEAPS", "1") == "1":
		_leap()
	# It waits for its throw to arrive, as a player does. The driver would press again in the next tick.
	if throwing.ringing == null and not throws.is_empty() and clock - throws.back().at_s < WATCHES_S:
		for key: String in ["fire_held", "fire_pressed"]:
			src.hold.erase(key)
			src.press.erase(key)
		# Patch: it pulls what flies home on the next beat. An average one does as soon as it struck or is late.
		if setting("STYLE", "") == "pulls" and not throws.is_empty() and throwing.flying(0) != null and clock - throws.back().at_s > PULLS_AFTER_S and (MusicBeat.on_time() or _average()):
			src.press["fire_pressed"] = true
			_pulls += 1
			_struck_before = throws.back().struck.size()
		if setting("STYLE", "") == "bursts" and not throws.back().bursts and _is_among_them(throwing):
			src.press["fire_pressed"] = true
			throws.back().bursts = true
	return out


# Kest: it bursts what flies as soon as that is among the machines. A skilled one waits for the beat or the last of them.
func _is_among_them(throwing: Object) -> bool:
	var places: Array[Vector3] = []
	var thrown := {}
	while throwing.flying(places.size()) != null:
		var flies: Object = throwing.flying(places.size())
		places.append(flies.at())
		if flies.lives():
			thrown[flies.enemy] = true
	for at in places:
		var near := get_nodes_in_group("enemy").filter(func(foe: Node3D) -> bool: return not foe.is_dead() and not thrown.has(foe) and foe.global_position.distance_to(at) <= BURSTS_AT_M)
		if near.size() >= 2 or (not near.is_empty() and (_average() or MusicBeat.on_time())):
			return true
	return false


# How the throw goes on: how close it comes to the machine it was meant for, and what ends it.
func _watch() -> void:
	if throws.is_empty() or throws.back().ends != "":
		return
	var one: Throw = throws.back()
	if clock - one.at_s > STRIKES_S:
		one.ends = "its time"
		return
	var hulk := _hulk_of(one.id)
	var at := Vector3.INF
	if not hulk.is_empty():
		at = hulk["at"]
		one.last = at
		one.vel = hulk["vel"]
		one.left = hulk["left"]
	elif is_instance_id_valid(one.id) and not instance_from_id(one.id).is_dead():
		at = instance_from_id(one.id).global_position
		one.left = 0.0
	elif one.left > 0.05:
		one.ends = _ended_by(one)
		return
	elif one.last != Vector3.ZERO:
		one.ends = "its time"
		return
	one.flew = one.from.distance_to(at)
	if one.gone_s < 0.0 and one.aimed_id != 0 and (not is_instance_id_valid(one.aimed_id) or instance_from_id(one.aimed_id).is_dead()):
		one.gone_s = clock - one.at_s
	if is_instance_valid(one.aimed) and not one.aimed.is_dead() and at.distance_to(one.aimed.global_position) < one.least:
		one.least = at.distance_to(one.aimed.global_position)
		one.moved = one.aimed.global_position.distance_to(one.stood)


func _hulk_of(id: int) -> Dictionary:
	for hulk: Dictionary in ctx.spawner.machine_throw.sent:
		if hulk.get("of") == id and float(hulk["left"]) > 0.0 and hulk.has("thrown") and hulk.has("whole"):
			return hulk
	return {}


func _ended_by(one: Throw) -> String:
	var ray := PhysicsRayQueryParameters3D.create(one.last, one.last + one.vel * 0.05, 1)
	var wall := root.world_3d.direct_space_state.intersect_ray(ray)
	if wall.is_empty():
		return "no wall"
	return "the ground" if wall["normal"].y > 0.7 else "a wall"


func _look() -> void:
	var best: Node3D = null
	var most := -INF
	var others := _others()
	for foe in others:
		var far := foe.global_position.distance_to(ball.ball_position())
		var counts := -far / REACH_M
		if setting("AIM", "group") == "group" and not _average():
			counts += others.filter(func(other: Node3D) -> bool: return other.global_position.distance_to(foe.global_position) <= GROUP_M).size()
		if counts > most:
			most = counts
			best = foe
	_best = best
	if best != null:
		var to := best.global_position - ball.ball_position()
		camera.yaw = atan2(-to.x, -to.z)


func _leap() -> void:
	_since_leap += 1
	var foe := _foe(ball.ball_position())
	if ball.state.grounded and ball.planar_velocity().length() > LEAPS_FROM_MPS and (foe == null or foe.global_position.distance_to(ball.ball_position()) > CLEAR_M):
		if not _average() or rng.randf() < AVERAGE / 60.0:
			src.press["jump_pressed"] = true
		_since_leap = 0
	elif _since_leap == SECOND_LEAP and not ball.state.grounded:
		src.press["jump_pressed"] = true


func _report() -> void:
	print("PULLS %d, struck on the way home %d" % [_pulls, _struck_home])
	print("BEACONS %d, rolled over %d, machines in a press %s" % [_beacons, _taken, _presses])
	print("RETURNS %d, caught %d" % [_returns, _caught])
	super()
	MusicBeat.heard = Callable()
	for with_moves: bool in [false, true]:
		var some := throws.filter(func(one: Throw) -> bool: return (one.moves > 0) == with_moves)
		var two := some.filter(func(one: Throw) -> bool: return one.struck.size() >= 2).size()
		var group := some.filter(func(one: Throw) -> bool: return one.in_reach >= 2).size()
		var struck: int = some.reduce(func(sum: int, one: Throw) -> int: return sum + one.struck.size(), 0)
		print("THROWS %s moves: %d, two or more in reach %d, struck two or more %d, struck in all %d" % ["with" if with_moves else "without", some.size(), group, two, struck])
	var lines: Array[Dictionary] = []
	var open := false
	for one in throws:
		if not (one.again and open):
			open = one.moves > 0
			if open:
				lines.append({})
		if open:
			lines.back().merge(one.struck)
	print("LINES %d, struck two or more %d, struck in all %d" % [lines.size(), lines.filter(func(hit: Dictionary) -> bool: return hit.size() >= 2).size(), lines.reduce(func(sum: int, hit: Dictionary) -> int: return sum + hit.size(), 0)])
	var at_one := throws.filter(func(one: Throw) -> bool: return one.aimed_id != 0)
	print("THROWS aimed at a machine: %d, struck that one %d, struck any %d" % [at_one.size(), at_one.filter(func(one: Throw) -> bool: return one.struck.has(one.aimed_id)).size(), at_one.filter(func(one: Throw) -> bool: return not one.struck.is_empty()).size()])
	if setting("TRACE", "") != "":
		for one in throws:
			print("THROW %.1f s, %d moves, %d in reach, %.0f degrees off, %.0f m, %.1f up, %.0f m/s, struck %d, passed at %.1f m when that had moved %.1f m, flew %.0f m, ended by %s, its mark was gone after %.2f s, %s" % [one.at_s, one.moves, one.in_reach, one.off, one.far, one.up, one.way.length(), one.struck.size(), one.least, one.moved, one.flew, one.ends, one.gone_s, "struck by it" if one.struck.has(one.aimed_id) else "not struck by it"])
	var ends := {}
	for one in throws:
		ends[one.ends] = int(ends.get(one.ends, 0)) + 1
	print("ALIVE on average %.1f, lines called %d" % [_alive_sum / maxf(1.0, _ticks), _lines])
	print("THROWS end by %s" % ends)
	print("RINGS without moves %d, not thrown %d; with moves %d, not thrown %d, of these %d with fewer than two in reach" % [_rings[false], _missed[false], _rings[true], _missed[true], _saved])
	print("CARRIED %.1f s of %.1f s, ended by %s" % [_carried_s, clock, _ends])
	print("MOVES %s, lost %d, beaten %d" % [kinds, lost, beaten])
