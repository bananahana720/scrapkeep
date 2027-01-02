extends SceneTree
# In the furnace phase two dangers share the floor and never the same spot at once. A crate goes to the next place
# where no iron burns as it lands, he pours nothing over a ring that is shown, and he still throws in every gap: no crate lands while a ring burns.
# PLANT --plant-onto-iron -> [90 Hz no crate lands where iron burns or is about to]
# PLANT --plant-held-back -> [90 Hz a crate that finds iron moves aside and is not left out]
# PLANT --plant-far-throw -> [90 Hz a crate moves no farther than it has to]
# PLANT --plant-nowhere -> [with iron everywhere the crate stays on the deck, and the next one comes]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const Works := preload("res://src/boss/brindle_works.gd")
const Toss := preload("res://src/boss/crate_toss.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")
const RIDE_S := 40.0
const DamageRule := preload("res://src/core/damage_rule.gd")

var _t := T.new("brindle_crate_iron_test")
var _game
var _boss
var _hits := 0


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.ctx.calm = true
	Harness.start_run(_game)
	@warning_ignore("unsafe_method_access")
	_game.events.player_hit.connect(func(_amount: float, _source: String) -> void: _hits += 1)
	for hz in [60, 90, 120]:
		_ride(hz)
	_nowhere()
	_game.free()
	quit(_t.verdict())


func _planted(hz: int, flag: String) -> bool:
	return hz == Engine.physics_ticks_per_second and T.plant_active(flag)


func _enter() -> void:
	Harness.enter(_game, Vector3.RIGHT * 18.0)
	_boss = _game.boss
	_boss.set_physics_process(false)
	_boss.jump_to_phase(2)


# The rings of iron as they will lie once they have stopped sliding, and the one his deck announces. Iron that is out
# before the crate comes down in `left` seconds is no second danger.
func _bands(left: float) -> Array:
	var rings: Array = _boss.active_hazards().filter(func(h): return h.attack_id.begins_with("slag_ring") and not h.aiming())
	rings = rings.filter(func(h): return h.warn_seconds + h.live_seconds - h.age >= left)
	if _boss.reprise_preview() != null:
		rings.append(_boss.reprise_preview())
	return rings.map(func(h): return Vector2(h.r_in, h.r_out))


# Does iron burn anywhere under a ring at this spot? In a quarter whose valve is open it is cold.
func _touch(at: Vector3, bands: Array) -> bool:
	var r: float = _boss.arena.radius_of(at)
	if not bands.any(func(b): return r + Toss.RADIUS > b.x + 0.05 and r - Toss.RADIUS < b.y - 0.05):
		return false
	for i in 48:
		var spot := at + Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 16.0) * (Toss.RADIUS - 0.05) * (1.0 - floorf(i / 16.0) * 0.3)
		var out: float = _boss.arena.radius_of(spot)
		if bands.any(func(b): return out > b.x and out < b.y) and not _boss.works.cooled(spot):
			return true
	return false


func _ride(hz: int) -> void:
	var dt := 1.0 / hz
	var thrown := 0
	var touched := 0
	var moved := 0
	var far := 0
	var due := 0
	var hits := 0
	for radius in [14.0, 18.5, 22.0, 26.0, 31.0, 36.0, 41.0, 47.0]:
		_enter()
		_hits = 0
		var angle := 0.4
		var known := {}
		var flying := []
		for i in roundi(RIDE_S * hz):
			angle += 14.0 / radius * dt
			var ball: Vector3 = _boss.arena.point_at(angle, radius, Tuning.RADIUS)
			Harness.put_ball(_game, ball)
			_game.player.state.velocity = _boss.arena.tangent(angle) * 14.0
			_game.run.heal(1000.0)
			_boss.advance(dt)
			if _boss.phase != 2:
				break
			for h in _boss.active_hazards():
				if h.attack_id != Toss.ATTACK:
					continue
				var at: Vector3 = h.centre
				var bands := _bands(maxf(h.seconds_until_live(), 0.0))
				if _planted(hz, "--plant-onto-iron") and not bands.is_empty():
					at = _boss.arena.point_at(angle, (bands[0].x + bands[0].y) * 0.5)
				touched += 1 if _touch(at, bands) else 0
				if h.aiming() or known.has(h.get_instance_id()):
					continue
				known[h.get_instance_id()] = true
				# The ball rides a circle, so his forecast lies on its tangent.
				flying.append({"h": h, "at": h.centre, "want": Works.ahead(_boss.arena, ball, _game.player.state.velocity, h.seconds_until_live()), "bands": bands.duplicate()})
			# He knows what he pours before the crate is down. So it is judged at the landing, by all that was shown until then.
			for row in flying:
				for b in _bands(maxf(row.h.seconds_until_live(), 0.0) if is_instance_valid(row.h) else 0.0):
					if not row.bands.has(b):
						row.bands.append(b)
				if is_instance_valid(row.h) and not row.h.is_live() and not row.h.is_done():
					continue
				row.landed = true
				if not _touch(row.want, row.bands):
					continue
				moved += 1
				var shift := absf(_boss.arena.radius_of(row.want) - _boss.arena.radius_of(row.at))
				var room := INF
				for r in range(12, 57):
					if not _touch(_boss.arena.point_at(_boss.arena.angle_of(row.want), r), row.bands):
						room = minf(room, absf(r - _boss.arena.radius_of(row.want)))
				# He keeps the side he began with while the edge slides, which may be the longer one by a little.
				far += 1 if shift + (30.0 if _planted(hz, "--plant-far-throw") else 0.0) > room + 8.0 else 0
			flying = flying.filter(func(row): return not row.has("landed"))
		thrown += known.size()
		# A ring holds his arm while it burns and just before. Over a ride that costs him less than two fifths of that for each crate.
		hits += _hits
		due += floori((RIDE_S - 6.0) / (Toss.PAUSE + 0.1 + (Rules.SLAG_LIVE + _boss.CRATE_BEFORE_IRON_S) * 0.4))
	if _planted(hz, "--plant-held-back"):
		thrown -= moved
	# After each hit he spares the ball and waits with the next crate. Every pause spent on that is a crate less.
	due -= ceili(hits * (DamageRule.BOSS_SPARES_S - Toss.WARN) / Toss.PAUSE)
	_t.check("%d Hz no crate lands where iron burns or is about to" % hz, touched == 0, "%d steps" % touched)
	_t.check("%d Hz a crate that finds iron moves aside and is not left out" % hz, moved >= 5 and thrown >= due, "%d of %d, %d moved, %d hits" % [thrown, due, moved, hits])
	_t.check("%d Hz a crate moves no farther than it has to" % hz, far == 0, "%d of %d" % [far, moved])


func _nowhere() -> void:
	_enter()
	var toss := Toss.new()
	var all: Array[Vector2] = [Vector2(0.0, 70.0)]
	if T.plant_active("--plant-nowhere"):
		all = [Vector2(0.0, 40.0)]
	var want: Vector3 = _boss.arena.point_at(0.3, 30.0)
	var spot := toss.place(_boss.arena, want, func(_at): return true, all, func(_at): return false)
	toss.open(1.0)
	toss.skip(1.0)
	_t.check("with iron everywhere the crate stays on the deck, and the next one comes", spot == Vector3.INF and not toss.due(2.0)
		and toss.due(1.0 + Toss.PAUSE), "%s" % spot)
	toss.free()
