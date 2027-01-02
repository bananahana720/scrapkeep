extends SceneTree
@warning_ignore_start("unsafe_method_access", "untyped_declaration", "return_value_discarded")

# A player who beats few machines used to meet more and more of them. The crowd stops growing at a number, and from
# then on a pack that is far away and out of the picture leaves before the next one comes. Who makes room is off the count
# of all that live in the same step, or the next group still finds the park full.
# guards: src/world/world.gd _step_director
# guards: src/world/world.gd _make_room
# PLANT --plant-late-count -> [who makes room for a horde is off the count of all in the same step]: only the near count is told
# PLANT --plant-late-far -> [and off the count of those far off]: that count waits for the next look round

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Director := preload("res://src/world/director.gd")
const World := preload("res://src/world/world.gd")
const Rhythm := preload("res://src/world/crowd_rhythm.gd")
const Cards := preload("res://src/world/director_cards.gd")
const Sight := preload("res://src/world/late_sight.gd")
const Parks := preload("res://src/core/park_defs.gd")

# One number at every grade a player can pick: what a park costs to draw does not grow with the grade.
const MOST := 24
const MOST_BY_GRADE := [MOST, MOST, MOST, MOST, MOST, MOST]
# From here on the park counts as full.
const FULL := 0.8
const FAR_M := 200.0
const NEAR_M := 50.0
# Longer than the rest a start gives, in which nobody comes and nobody leaves.
const WAIT_S := 20.0
# When the camera turns round, and how long after it the pack that was ahead must still be there.
const TURN_S := 1.0
const UNSEEN_S := 4.5

var _t := T.new("crowd_stops_test")
# Puts the pack that must first be in the picture beside the camera as well.
var _plant := T.plant_active("--plant-unseen")
var _game
var _at := Vector3.ZERO


func _initialize() -> void:
	if T.plant_active("--plant-late-count"):
		_change(World, "		pack_mind.alive_in_all -= gone\n", "")
	if T.plant_active("--plant-late-far"):
		_change(World, "		pack_mind.far_off -= gone\n", "")
	_limit()
	_run.call_deferred()


func _change(code: GDScript, was: String, now: String) -> void:
	_t.check("the fault is planted", code.source_code.contains(was))
	code.source_code = code.source_code.replace(was, now)
	code.reload()


func _limit() -> void:
	var may_grow := 0
	for row in Parks.DEFS:
		for tier in 6:
			var d := Director.new(3)
			d.set_run_tier_reader(func() -> int: return tier)
			d.use_row(row)
			d.threat = row.threat
			var limit: int = MOST_BY_GRADE[tier]
			var most := 0
			var unlike := []
			for s in range(0, 900, 15):
				d.stage_time = s
				most = maxi(most, d.cap())
				if d.cap() != mini(limit, d.asked_crowd()):
					unlike.append(s)
			_t.check("%s, tier %d: the crowd stops at %d" % [row.map, tier, limit], most == limit, "%d" % most)
			_t.eq("%s, tier %d: before that it is as large as the clock asks" % [row.map, tier], unlike, [])
			d.stage_time = 900.0
			_t.check("%s, tier %d: with the crowd at its limit the park counts as full" % [row.map, tier], d.pressure(limit) >= FULL, "%.2f" % d.pressure(limit))
			@warning_ignore("integer_division")
			_t.check("%s, tier %d: with a tenth of them beaten it is not" % [row.map, tier], d.pressure(limit * 9 / 10) < FULL, "%.2f" % d.pressure(limit * 9 / 10))
			d.spike = true
			@warning_ignore("integer_division")
			_t.check("%s, tier %d: the last push makes it count as full, even with a third of them beaten" % [row.map, tier], d.pressure(limit * 2 / 3) >= FULL, "%.2f" % d.pressure(limit * 2 / 3))
			d.spike = false
			d.stage_time = 0.0
			_t.check("%s, tier %d: a small crowd at the start counts for as much as it is" % [row.map, tier], is_equal_approx(d.pressure(d.asked_crowd()), 0.7), "%.2f" % d.pressure(d.asked_crowd()))
			# A park whose clock asks for more than MOST from its first seconds has no time in which its crowd may still grow.
			var grown := _sends_away(d, 0.0)
			_t.check("%s, tier %d: a crowd that may still grow sends nobody away" % [row.map, tier], grown == (d.asked_crowd() > MOST), "%s, asked %d after 10 s" % [grown, d.asked_crowd()])
			may_grow += int(d.asked_crowd() <= MOST)
			_t.eq("%s, tier %d: a crowd that may not grow does" % [row.map, tier], _sends_away(d, 900.0), true)
			d.authored = row.packs.filter(func(pack: Dictionary) -> bool: return pack.kinds.size() > 1)
			_t.eq("%s, tier %d: one place left is not enough for a pack, so somebody goes" % [row.map, tier], _sends_away(d, 900.0, 1), true)
	_t.check("there is a park and grade whose crowd still grows at the start", may_grow > 0, "%d" % may_grow)
	_t.check("machines called for by Overtime still find room", Cards.horde_cap_for(1, 1.0 + 900.0 * Cards.ELAPSED_COEFF_RATE) > MOST)


# Whether a crowd with so many places left makes room at some step of the next ten seconds.
func _sends_away(d: Director, from_s: float, places := 0) -> bool:
	d.stage_time = from_s
	d.arrivals.clear()
	var hz := Engine.physics_ticks_per_second
	for _i in 10 * hz:
		d.advance(1.0 / hz, d.cap() - places, Vector2.ZERO, Vector2.ZERO, Vector2(0.0, 1.0))
		if d.needs_room(d.cap() - places):
			return true
	return false


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	while not _game.ctx.terrain.is_ready(1):
		await physics_frame
	_game.run.set_max_hp(1.0e9)
	_at = _game.player.shown_position()
	await _wait(0.5)
	# Both first, while the run is still at its start: the long part below ends with the gates up, where no horde is.
	await _who_counts()
	await _left_for_a_horde()
	await _clear()
	_game.world.director.paused = true
	_game.world.director.stage_time = 600.0
	# Every step of the clock sends one machine of its own. Let those of the skipped minutes land first.
	await _wait(Director.ARRIVAL + 0.5)
	for enemy in get_nodes_in_group("enemy"):
		if enemy.has_meta("pack_seq"):
			_game.world.dismiss(enemy)
	var ahead: Vector3 = _game.ctx.heading()
	var aside := ahead.cross(Vector3.UP)
	var away := _pack(9001, aside, FAR_M - 40.0, 3)
	var open := _open_place(ahead)
	var seen := _pack(9002, aside if _plant else open, FAR_M if _plant else open.length(), 3)
	var elite := _pack(9003, aside, FAR_M + 20.0, 2, "elite_pack")
	var called := _pack(9004, aside, FAR_M + 20.0, 2, "called_by")
	var wounded := _pack(9005, aside, FAR_M + 20.0, 2)
	wounded[0].hp *= 0.5
	var close := []
	var n := 0
	while n < MOST and _game.world.director_held() < MOST:
		close.append_array(_pack(9100 + n, Vector3(cos(n * 2.4), 0.0, sin(n * 2.4)), NEAR_M, 1))
		n += 1
	# This is about the clock and the room it makes. A horde has rules of its own (horde_packs_test.gd).
	_game.world.director.rhythm = null
	_game.world.director.paused = false
	var most := 0
	for i in int(WAIT_S * Engine.physics_ticks_per_second):
		if i == int(TURN_S * Engine.physics_ticks_per_second):
			_game.camera.yaw += PI
		if i == int((TURN_S + UNSEEN_S) * Engine.physics_ticks_per_second):
			_t.eq("a far pack nobody sees leaves", _left(away), 0)
			_t.eq("one just gone out of the picture stays", _left(seen), 3)
		await _wait(0.0)
		most = maxi(most, _game.world.director_held())
	_t.eq("one long out of the picture leaves too", _left(seen), 0)
	_t.eq("a wounded one stays", _left(wounded), 2)
	_t.eq("an elite one stays", _left(elite), 2)
	_t.eq("one that was called for stays", _left(called), 2)
	_t.eq("those near the ball stay", _left(close), close.size())
	# In a park that is not full the director counts only those near the ball, so the living ones are counted here.
	var _held: int = _game.world.director_held()
	var all: int = _game.world.director.alive_in_all + _game.world.director.arrivals.size()
	_t.check("new ones came in its place, and never more than %d" % MOST, all > MOST - 6 and most <= MOST, "%d now, %d at most" % [all, most])
	_game.free()
	quit(_t.verdict())


# Who takes one of the park's places: the living of its packs however far, and who stands at a post only while near.
func _who_counts() -> void:
	_game.world.director.paused = true
	await _clear()
	var aside: Vector3 = _game.ctx.heading().cross(Vector3.UP)
	var counted := func() -> int:
		var _held: int = _game.world.director_held()
		return _game.world.director.alive_in_all
	var none: int = counted.call()
	var posted := _pack(-1, aside, Director.HOLD_M + 20.0, 2)
	_t.eq("machines at a post far from the ball take no place", counted.call() - none, 0)
	var near := _pack(-1, -aside, NEAR_M + 20.0, 2)
	_t.eq("those at a post near it do", counted.call() - none, 2)
	var far := _pack(9200, aside, Director.HOLD_M + 20.0, 2)
	_t.eq("and so do those of a pack, however far", counted.call() - none, 4)
	for enemy in posted + near + far:
		enemy.queue_free()


# A horde that waits for room sends away what it has left far behind, in the picture or not. Without one, what the player
# can see stays.
func _left_for_a_horde() -> void:
	# In a park that is being played: with the gates up no horde is sent.
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	for i in 3:
		await physics_frame
	while not _game.ctx.terrain.is_ready(1):
		await physics_frame
	await _wait(0.5)
	_at = _game.player.shown_position()
	for horde: bool in [false, true]:
		_game.world.director.rhythm = null
		_game.world.director.paused = true
		await _clear()
		var way := _open_way()
		if horde:
			# One group of a horde is sent while there is room, then the park is filled.
			var rhythm := Rhythm.new(1)
			_game.world.director.rhythm = rhythm
			_game.world.director.paused = false
			rhythm.phase = Rhythm.Phase.SIGN
			rhythm.called = 1
			await _wait(0.2)
			rhythm.phase = Rhythm.Phase.HORDE
		var far := _pack(9300, way, way.length(), 3)
		var nearer := _pack(9301, way, 85.0, 3)
		var elite := _pack(9302, way, way.length(), 2, "elite_pack")
		# One elite among ordinary ones.
		var mixed := _pack(9303, way, way.length(), 3)
		mixed[0].set_meta("elite_pack", true)
		for n in MOST:
			var _held: int = _game.world.director_held()
			if _game.world.director.alive_in_all >= MOST:
				break
			_pack(9400 + n, Vector3(cos(n * 2.4), 0.0, sin(n * 2.4)), NEAR_M, 1)
		await _count_as_they_go(horde, 0.6)
		if horde:
			_t.eq("while a horde waits, a pack left far behind goes though the player sees it", _left(far), 0)
		else:
			_t.eq("with no horde a far pack in the picture stays", _left(far), 3)
		_t.eq("%s: a nearer one in the picture stays" % ("horde" if horde else "no horde"), _left(nearer), 3)
		_t.eq("%s: an elite one stays" % ("horde" if horde else "no horde"), _left(elite), 2)
		_t.eq("%s: the elite of a mixed pack stays, and the others %s" % (["horde", "go"] if horde else ["no horde", "stay too"]),
			[_left([mixed[0]]), _left(mixed.slice(1))], [1, 0 if horde else 2])


# Waits, and holds the director's count against the machines themselves after every step in which some made room. Who
# lands in a step is counted in the next one.
func _count_as_they_go(horde: bool, seconds: float) -> void:
	var steps := 0
	var wrong := []
	var wrong_far := []
	for _i in int(seconds * Engine.physics_ticks_per_second):
		var before := get_nodes_in_group("enemy").filter(_takes_a_place)
		await _wait(0.0)
		var left := before.filter(func(enemy) -> bool: return is_instance_valid(enemy) and not enemy.is_queued_for_deletion())
		if left.size() == before.size():
			continue
		steps += 1
		if _game.world.director.alive_in_all != left.size():
			wrong.append([before.size(), left.size(), _game.world.director.alive_in_all])
		var far := left.filter(_is_far).size()
		if _game.world.director.far_off != far:
			wrong_far.append([far, _game.world.director.far_off])
	if horde:
		_t.check("who makes room for a horde is off the count of all in the same step", steps > 0 and wrong.is_empty(),
			"%d steps, wrong as [before, after, counted]: %s" % [steps, wrong])
		_t.check("and off the count of those far off", wrong_far.is_empty(), "wrong as [far, counted]: %s" % [wrong_far])


func _is_far(enemy) -> bool:
	var spot: Vector3 = enemy.global_position
	return enemy.has_meta("pack_seq") and Vector2(spot.x - _at.x, spot.z - _at.z).length() > World.LEFT_M


func _takes_a_place(enemy) -> bool:
	var spot: Vector3 = enemy.global_position
	return not enemy.is_dead() and (enemy.has_meta("pack_seq") or Vector2(spot.x - _at.x, spot.z - _at.z).length() <= Director.HOLD_M)


func _clear() -> void:
	# Machines still on their way land first.
	await _wait(Director.ARRIVAL + Rhythm.SIGN_S + 0.5)
	for enemy in get_nodes_in_group("enemy"):
		# Only the packs: taking the park's own machines away would open its gates.
		if enemy.has_meta("pack_seq"):
			_game.world.dismiss(enemy)
	await _wait(0.1)


# A way along which a machine further than LOST_M but within ROOM_M is in the picture, as a vector that long.
func _open_way() -> Vector3:
	var camera: Camera3D = root.get_camera_3d()
	var ahead := -camera.global_basis.z
	ahead.y = 0.0
	for far: float in [World.LOST_M + 3.0, World.LOST_M + 5.0, World.LOST_M + 7.0]:
		for k in 33:
			@warning_ignore("integer_division")
			var way: Vector3 = ahead.normalized().rotated(Vector3.UP, 0.05 * ((k + 1) / 2) * (1 if k % 2 == 0 else -1)) * far
			var spot: Vector3 = _game.ctx.terrain.drop_point(_at.x + way.x, _at.z + way.z, 1.5) + Vector3.UP * World.SEEN_AT_M
			if camera.is_position_in_frustum(spot) and Sight.in_the_open(camera, spot):
				return way
	_t.check("a way with a far place in the picture", false, "camera %s, ball %s" % [camera.global_position, _at])
	return ahead.normalized() * (World.LOST_M + 5.0)


# The way to a far place that the player has in the picture and no hill hides.
func _open_place(ahead: Vector3) -> Vector3:
	var camera: Camera3D = root.get_camera_3d()
	for far in range(int(FAR_M) + 40, int(Director.ROOM_M) + 45, -5):
		for turn in [0.0, 0.1, -0.1, 0.2, -0.2, 0.3, -0.3]:
			var way := ahead.rotated(Vector3.UP, turn) * far
			var spot: Vector3 = _game.ctx.terrain.drop_point(_at.x + way.x, _at.z + way.z, 1.5) + Vector3.UP * 2.0
			if camera.is_position_in_frustum(spot) and Sight.in_the_open(camera, spot):
				return way
	_t.check("a far place is in the picture", false)
	return ahead * FAR_M


func _pack(seq: int, way: Vector3, far: float, count: int, mark := "") -> Array:
	var out := []
	var side := way.cross(Vector3.UP).normalized()
	for i in count:
		var spot := _at + way.normalized() * far + side * 5.0 * (i - count * 0.5)
		var enemy: Node3D = _game.ctx.spawner.spawn_enemy("chaser", _game.ctx.terrain.drop_point(spot.x, spot.z, 1.5))
		# Below zero: a machine at a post, of no pack.
		if seq >= 0:
			enemy.set_meta("pack_seq", seq)
		if mark != "":
			enemy.set_meta(mark, true)
		out.append(enemy)
	return out


func _left(pack: Array) -> int:
	return pack.filter(func(enemy) -> bool: return is_instance_valid(enemy) and not enemy.is_queued_for_deletion()).size()


func _wait(seconds: float) -> void:
	for _i in maxi(1, int(seconds * Engine.physics_ticks_per_second)):
		_game.player.reset_to(_at)
		await physics_frame
