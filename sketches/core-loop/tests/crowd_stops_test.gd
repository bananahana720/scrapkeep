extends SceneTree

# A player who beats few machines used to meet more and more of them. The crowd stops growing at a number, and from
# then on a pack that is far away and out of the picture leaves before the next one comes.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Director := preload("res://src/world/director.gd")
const Cards := preload("res://src/world/director_cards.gd")
const Parks := preload("res://src/core/park_defs.gd")

const MOST := 64
# The same for the harder grades a player can pick: a quarter to not quite half more, as their card says.
const MOST_BY_GRADE := [64, 80, 83, 86, 90, 93]
const FAR_M := 200.0
const NEAR_M := 50.0
# Longer than the rest a start gives, in which nobody comes and nobody leaves.
const WAIT_S := 13.0

var _t := T.new("crowd_stops_test")
# Puts the pack that must stay in the picture behind the camera as well.
var _plant := T.plant_active("--plant-unseen")
var _game
var _at := Vector3.ZERO


func _initialize() -> void:
	_limit()
	_run.call_deferred()


func _limit() -> void:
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
			_t.eq("%s, tier %d: a crowd that may still grow sends nobody away" % [row.map, tier], _sends_away(d, 0.0), false)
			_t.eq("%s, tier %d: a crowd that may not grow does" % [row.map, tier], _sends_away(d, 900.0), true)
	_t.check("machines called for by Overtime still find room", Cards.horde_cap_for(1, 1.0 + 900.0 * Cards.ELAPSED_COEFF_RATE) > MOST)


# Whether a full crowd makes room at some step of the next ten seconds.
func _sends_away(d: Director, from_s: float) -> bool:
	d.stage_time = from_s
	d.arrivals.clear()
	var hz := Engine.physics_ticks_per_second
	for _i in 10 * hz:
		d.advance(1.0 / hz, d.cap(), Vector2.ZERO, Vector2.ZERO, Vector2(0.0, 1.0))
		if d.needs_room(d.cap()):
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
	_game.world.director.paused = true
	_game.world.director.stage_time = 600.0
	# Every step of the clock sends one machine of its own. Let those of the skipped minutes land first.
	await _wait(Director.ARRIVAL + 0.5)
	for enemy in get_nodes_in_group("enemy"):
		if enemy.has_meta("pack_seq"):
			_game.world.dismiss(enemy)
	var ahead: Vector3 = _game.ctx.heading()
	var away := _pack(9001, -ahead, FAR_M, 3)
	var seen := _pack(9002, -ahead if _plant else ahead, FAR_M, 3)
	var elite := _pack(9003, -ahead, FAR_M + 20.0, 2, "elite_pack")
	var called := _pack(9004, -ahead, FAR_M + 20.0, 2, "called_by")
	var close := []
	var n := 0
	while n < MOST and _game.world.director_held() < MOST:
		close.append_array(_pack(9100 + n, Vector3(cos(n * 2.4), 0.0, sin(n * 2.4)), NEAR_M, 1))
		n += 1
	_game.world.director.paused = false
	var most := 0
	for _i in int(WAIT_S * Engine.physics_ticks_per_second):
		await _wait(0.0)
		most = maxi(most, _game.world.director_held())
	_t.eq("a far pack nobody sees leaves", _left(away), 0)
	_t.eq("one in the picture stays", _left(seen), 3)
	_t.eq("an elite one stays", _left(elite), 2)
	_t.eq("one that was called for stays", _left(called), 2)
	_t.eq("those near the ball stay", _left(close), close.size())
	_t.check("new ones came in its place, and never more than %d" % MOST, _game.world.director_held() > MOST - 3 and most <= MOST,
		"%d now, %d at most" % [_game.world.director_held(), most])
	_game.free()
	quit(_t.verdict())


func _pack(seq: int, way: Vector3, far: float, count: int, mark := "") -> Array:
	var out := []
	var side := way.cross(Vector3.UP).normalized()
	for i in count:
		var spot := _at + way.normalized() * far + side * 5.0 * (i - count * 0.5)
		var enemy: Node3D = _game.ctx.spawner.spawn_enemy("chaser", _game.ctx.terrain.drop_point(spot.x, spot.z, 1.5))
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
