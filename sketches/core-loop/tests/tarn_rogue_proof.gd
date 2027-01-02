extends "res://tests/machine_falls_on_ball_test.gd"
# smoke: solo fixed-fps=60 timeout=300s

# Is it right to leave? Robots of a fixed kind fight a crowd that is filled up again, as Tarn with today's kit or as the
# rogue (dial tarn.rogue), and the crowd fights back.
# - rogue: goes where the crowd is thick, one blow, and leaves until the next blow is whole.
# - stays: remains in the middle and blows whenever it can.
# - circles: rolls round the crowd at a distance and strikes what comes near. rams: only rams and throws.
# Prints for each what it broke, what it was hit for, how long 80, 90, 100 and 135 health would have lasted without mending,
# and for each visit how long the ball was inside the crowd.
# --mix=guns: machines that shoot and strike more.
# --pack=N: how many stand together. --health=X: their health times this.
# --kit=old|rogue --play=NAME --seconds=N --luck=FIRST_SEED --trials=N --crowd=N
@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast", "unsafe_call_argument")
const AbilityState := preload("res://src/core/ability_state.gd")
const ClassDef := preload("res://src/core/class_def.gd")

const PLAYS := ["rogue", "stays", "circles", "rams"]
const MIX := ["chaser", "chaser", "chaser", "lobber", "chaser", "chaser", "plated_brute", "chaser", "chaser", "lobber"]
# The ones that shoot, throw and strike most.
const GUNS := ["lobber", "chaser", "bola_thrower", "hooker", "mag_trapper", "chaser", "mind_hand", "burrower"]
const HEALTHS := [80.0, 90.0, 100.0, 135.0]
const THINKS_S := 0.1
const HAND_DEG := 4.0
const INSIDE_M := 9.0
const INSIDE_MANY := 2
# Open and nearly level ground.
const FIELD := Vector2(200.0, 80.0)
const FIELD_M := 40.0
# They stand in packs, as in the game.
const PACK_M := 6.0
const SPAWN_M := Vector2(14.0, 36.0)
const CIRCLE_M := 22.0
const OUT_M := 24.0

var _source := Intent.Scripted.new()
var _luck := RandomNumberGenerator.new()
var _rogue := false
var _leaving := false
# The machine it goes for and how far that was a moment ago: past it, a hand strikes anyway.
var _gap_to := {}
var _middle := Vector3.ZERO
var _way_out := Vector3.ZERO
# The kind of the last blow each machine took, and how many each kind broke.
var _last_kind := {}
var _broke_by := {}
var _blew := {"hits": 0, "many": 0, "wind": 0.0}


func _suite() -> String:
	return "tarn_rogue_proof"


func _word(key: String, usual: String) -> String:
	for word in OS.get_cmdline_user_args():
		if word.begins_with(key):
			return word.trim_prefix(key)
	return usual


func _all() -> void:
	Engine.physics_ticks_per_second = 60
	_rogue = _word("--kit=", "rogue") == "rogue"
	ChallengeDials.set_overrides({"tarn.rogue": 1.0 if _rogue else 0.0}, true)
	_game.combat.heft_override = 1.0
	_game.player.source = _source
	var def: Resource = ClassDef.by_id("tarn")
	_game.run.class_def = def
	_game.player.fit_class(def)
	_game.combat.blow_out.blew.connect(func(_at: Vector3, _reach: float, wind: float, hits: int) -> void:
		_blew.many += 1
		_blew.hits += hits
		_blew.wind += wind
		if hits > 0 and wind > 0.5:
			_leaving = true)
	_game.events.enemy_struck.connect(func(enemy: Node3D, kind: String, _force: float) -> void: _last_kind[enemy.get_instance_id()] = kind)
	for who: String in PLAYS:
		if _word("--play=", who) == who:
			await _plays(who)


func _plays(who: String) -> void:
	var trials := int(_word("--trials=", "2"))
	var sum := {"broke": 0, "hits": 0, "hull": 0.0, "speed": 0.0, "visits": [], "lasts": {}, "most": []}
	_blew = {"hits": 0, "many": 0, "wind": 0.0}
	for health: float in HEALTHS:
		sum.lasts[health] = 0.0
	for n in trials:
		await _fight(who, int(_word("--luck=", "100")) + n, sum)
	var per := float(trials)
	var visits: Array = sum.visits
	visits.sort()
	print("TARN %s %s: broke %.1f, hit %.1f times for %.0f, lasts %s, speed %.1f, blows %.1f at wind %.2f for %.1f each, visits %d, half within %.1f s" % [
		"rogue" if _rogue else "old", who, sum.broke / per, sum.hits / per, sum.hull / per,
		", ".join(HEALTHS.map(func(h: float) -> String: return "%.0f: %.1f s" % [h, sum.lasts[h] / per])), sum.speed / per,
		_blew.many / per, _blew.wind / maxf(1.0, _blew.many), _blew.hits / maxf(1.0, _blew.many), visits.size(), visits[visits.size() / 2] if not visits.is_empty() else 0.0])
	print("  broken by ", _broke_by, ", three quarters of the first pack's number after ", sum.most, " s")
	_t.check("%s fought" % who, sum.broke > 0)


static func _stands(enemy: Variant) -> bool:
	return is_instance_valid(enemy) and not enemy.is_dead()


func _fight(who: String, luck_seed: int, sum: Dictionary) -> void:
	_luck.seed = luck_seed
	seed(luck_seed)
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var spot: Vector3 = _game.ctx.terrain.drop_point(FIELD.x, FIELD.y, Tuning.RADIUS + 0.02)
	_middle = spot
	_game.player.reset_to(spot, Vector3(0.0, 0.0, 12.0))
	_game.player.abilities.refill()
	_game.combat.blow_out.reset()
	_leaving = false
	var seconds := float(_word("--seconds=", "40"))
	var pack := int(_word("--pack=", "6"))
	var tough := float(_word("--health=", "1.0"))
	var mix: Array = GUNS if _word("--mix=", "") == "guns" else MIX
	var many := int(_word("--crowd=", "30"))
	var field: Array = []
	var ids: Array[int] = []
	var count := 0
	var hits: Array = []
	var blow := func(row: Dictionary) -> void:
		hits.append([float(Engine.get_physics_frames()), float(row.hull)])
	_game.events.player_blow.connect(blow)
	var began := Engine.get_physics_frames()
	var inside := 0
	var speed := 0.0
	var thought := 0.0
	var fallen := 0
	var ticks := int(seconds * Engine.physics_ticks_per_second)
	for i in ticks:
		while field.size() <= many - pack:
			var heart := _far_spot(spot)
			for member in pack:
				var at := heart + Vector3.BACK.rotated(Vector3.UP, _luck.randf() * TAU) * _luck.randf_range(0.0, PACK_M)
				var kind: String = mix[count % mix.size()]
				count += 1
				field.append(_game.combat.spawn_enemy(kind, Vector3(at.x, _game.ctx.terrain.height(at.x, at.z) + 1.5, at.z), "", Vector3.INF, tough))
				ids.append(field[-1].get_instance_id())
		await physics_frame
		for n in range(field.size() - 1, -1, -1):
			if not _stands(field[n]):
				var how: String = _last_kind.get(ids[n], "other")
				_broke_by[how] = _broke_by.get(how, 0) + 1
				field.remove_at(n)
				ids.remove_at(n)
				sum.broke += 1
				fallen += 1
				if fallen == ceili(pack * 0.75):
					sum.most.append(snappedf((Engine.get_physics_frames() - began) / Engine.physics_ticks_per_second, 0.1))
		thought -= 1.0 / Engine.physics_ticks_per_second
		if thought <= 0.0:
			thought = THINKS_S
			_think(who, field)
			if _word("--trace", "no") != "no":
				var b: Vector3 = _game.player.ball_position() - spot
				print("  %.1f at (%.0f, %.1f, %.0f) %.0f m/s wind %.2f claw %s near %d %s %s" % [i / Engine.physics_ticks_per_second, b.x, b.y, b.z, _game.player.planar_velocity().length(),
					_game.combat.blow_out.wind(), _game.player.abilities.ready(AbilityState.MOVEMENT), _near(field, _game.player.ball_position(), 10.0), "leaves" if _leaving else "comes", _source.press])
		speed += _game.player.planar_velocity().length()
		if _near(field, _game.player.ball_position(), INSIDE_M) >= INSIDE_MANY:
			inside += 1
		elif inside > 0:
			if inside > 6:
				sum.visits.append(inside / Engine.physics_ticks_per_second)
			inside = 0
	_game.events.player_blow.disconnect(blow)
	_source.hold = {}
	sum.speed += speed / ticks
	sum.hits += hits.filter(func(h: Array) -> bool: return h[1] > 0.0).size()
	for health: float in HEALTHS:
		var left := health
		var lasted := seconds
		for h: Array in hits:
			left -= h[1]
			if left <= 0.0:
				lasted = (h[0] - began) / Engine.physics_ticks_per_second
				break
		sum.lasts[health] += lasted
	for h: Array in hits:
		sum.hull += h[1]


func _near(field: Array, at: Vector3, reach: float) -> int:
	return field.filter(func(e: Variant) -> bool: return _stands(e) and (e.global_position - at).slide(Vector3.UP).length() <= reach).size()


# A place for a new pack, never on top of the ball.
func _far_spot(middle: Vector3) -> Vector3:
	var best := middle
	var most := -1.0
	for i in 4:
		var at := middle + Vector3.BACK.rotated(Vector3.UP, _luck.randf() * TAU) * _luck.randf_range(SPAWN_M.x, SPAWN_M.y)
		var far: float = at.distance_to(_game.player.ball_position())
		if far > most:
			most = far
			best = at
	return best


# The machine with the most others round it, the nearer the better.
func _thickest(field: Array, ball: Vector3) -> Node3D:
	var best: Node3D = null
	var most := -INF
	for enemy: Variant in field:
		if not _stands(enemy):
			continue
		var worth := _near(field, enemy.global_position, INSIDE_M) - ball.distance_to(enemy.global_position) * 0.06
		if worth > most:
			most = worth
			best = enemy
	return best


func _think(who: String, field: Array) -> void:
	var player: Variant = _game.player
	var ball: Vector3 = player.ball_position()
	var goal := _thickest(field, ball)
	if goal == null:
		return
	var to := (goal.global_position - ball).slide(Vector3.UP)
	var look := to.normalized()
	var wish := look
	var press := {}
	var rings: bool = _game.combat.machine_throw.ringing != null
	var claw := "harpoon_pressed" if _rogue else "shift_pressed"
	var ready: bool = player.abilities.ready(AbilityState.MOVEMENT)
	var reach: float = _game.combat.blow_out.radius() if _rogue else 5.0
	var close := _near(field, ball, reach * 0.9)
	# A hand waits for the middle of the crowd: as many in reach as stand round the one it goes for.
	var full_house := maxi(2, roundi(_near(field, goal.global_position, reach * 0.9) * 0.8))
	match who:
		"rogue":
			if not _rogue:
				# Today's Tarn has no wind: it leaves after each ram or sweep that had somebody in reach.
				if close >= 2 and not _leaving:
					_leaving = true
					press["fire_pressed"] = true
				elif _leaving and ball.distance_to(goal.global_position) > OUT_M:
					_leaving = false
			elif _leaving and _game.combat.blow_out.wind() >= 1.0:
				_leaving = false
			if _leaving:
				if _way_out == Vector3.ZERO or player.planar_velocity().length() < 6.0:
					_way_out = _gap(field, ball)
				look = _way_out
				wish = look
				if ready:
					press[claw] = true
			else:
				_way_out = Vector3.ZERO
				var was: float = _gap_to.get(goal.get_instance_id(), INF)
				_gap_to = {goal.get_instance_id(): to.length()}
				if _rogue and close >= 1 and (rings or (to.length() < 4.0 and player.state.on_floor()) or to.length() > was):
					press["fire_pressed"] = true
				elif ready and to.length() < 24.0 and to.length() > 7.0:
					press[claw] = true
		"stays":
			if close >= 1 or rings:
				press["fire_pressed"] = true
			if ready and to.length() > 5.0:
				press[claw] = true
		"circles":
			var round := look.cross(Vector3.UP)
			wish = (round + look * clampf((to.length() - CIRCLE_M) / 8.0, -1.0, 1.0)).normalized()
			if close >= 1 or rings:
				press["fire_pressed"] = true
		"rams":
			if rings:
				press["fire_pressed"] = true
	look = look.rotated(Vector3.UP, _luck.randfn(0.0, deg_to_rad(HAND_DEG)))
	_game.camera.snap(look)
	var right := look.cross(Vector3.UP)
	_source.hold = {"move": Vector2(wish.dot(right), wish.dot(look)), "fire_held": not _rogue and who in ["stays", "circles", "rogue"] and close >= 1}
	_source.press = press


# The way with the fewest machines on it, the way the ball rolls already if that is as good.
func _gap(field: Array, ball: Vector3) -> Vector3:
	var best := Vector3.BACK
	var least := INF
	var rolls: Vector3 = _game.player.planar_velocity().normalized()
	for i in 12:
		var way := Vector3.BACK.rotated(Vector3.UP, TAU * i / 12.0)
		var full := -way.dot(rolls) * 1.5
		var ray := PhysicsRayQueryParameters3D.create(ball + Vector3.UP, ball + Vector3.UP + way * OUT_M, 1)
		var wall: Dictionary = _game.player.get_world_3d().direct_space_state.intersect_ray(ray)
		full += maxf(0.0, (ball + way * OUT_M - _middle).slide(Vector3.UP).length() - FIELD_M) * 0.5
		if not wall.is_empty():
			full += 6.0 - ball.distance_to(wall.position) * 0.1
		for enemy: Variant in field:
			if _stands(enemy):
				var to: Vector3 = (enemy.global_position - ball).slide(Vector3.UP)
				if way.dot(to.normalized()) > 0.8:
					full += 1.0 if to.length() < 18.0 else -0.3
		if full < least:
			least = full
			best = way
	return best
