extends SceneTree

const Game := preload("res://src/game.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const Rival := preload("res://src/combat/rival.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const RogueDirector := preload("res://src/world/rogue_director.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const View := preload("res://src/combat/rival_view.gd")
const Aim := preload("res://src/combat/rival_aim.gd")
const Palette := preload("res://src/core/palette.gd")
const BossPlate := preload("res://src/ui/boss_plate.gd")
const EdgeMarkers := preload("res://src/ui/edge_markers.gd")
const WindupRows := preload("res://src/presentation/windup_rows.gd")
const Brute := preload("res://src/combat/plated_brute.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const T := preload("res://tests/support/t.gd")

# The gate crane's first meeting (combat/rogue_fisher.gd on combat/rival.gd), stepped by hand
# at 60, 90 and 120 Hz: it waits for its place's line, warns at least 1.2 s, opens only for a
# ball in reach and for one run-up of 3 s, loses a piece to every good ram and nothing to a
# soft one, is dragged by a ball that rolls over its rope without costing that ball anything,
# hits a ball that stays on its mark with the push of any heavy hit, which takes no speed from a ball,
# keeps the others from attacking, and leaves at half health. A catch far off is wound in without
# the pull adding up, a cast that lands near the ball takes, the ride ends by itself with the
# crane lying open ahead of the ball, its hull turns and climbs slowly enough for SolidWatch, and it leaps over
# what stands between. It lands where the player's camera shows it, never behind the view, the
# edge of the picture points at it while it fights, and its winch is heard from where it is.
# --plant-lamp-stays-out keeps the glass of its lamp dark, --plant-lamp-always-on keeps it red, --plant-red-core lights the
# core in its back while it warns.

const LEAST_WARNING := 1.2
# Its lamp has this long to turn red.
const LAMP_WITHIN_S := 0.15
# Open, even floor down the canal, for whatever rolls straight and has to be seen: nothing stands on it for 60 m.
const CANAL := Vector3(128.0, 0.0, 34.0)

var failures := 0
var game
var at := Vector3.ZERO


func _initialize() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])


func _run() -> void:
	while game.flow == null:
		await process_frame
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(1)
	await physics_frame
	at = game.ctx.terrain.drop_point(0.0, 0.0, 4.8)
	_is_pointed_at()
	var usual := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		# A body moves by the engine's own tick, whatever step the test hands it.
		Engine.physics_ticks_per_second = hz
		for _i in 600:
			await physics_frame
			if is_equal_approx(root.get_physics_process_delta_time(), 1.0 / hz):
				break
		_check(is_equal_approx(root.get_physics_process_delta_time(), 1.0 / hz), "%d Hz: bodies move at the rate the test steps" % hz)
		_waits(hz)
		_warns(hz)
		_keeps_its_paint(hz)
		_goes_ahead(hz)
		_opens_in_reach(hz)
		_opens_where_a_ball_gets_to(hz)
		_rams(hz)
		_drags(hz)
		_drags_from_afar(hz)
		_near_is_enough(hz)
		_throws_after(hz)
		_lets_a_ball_go(hz)
		await _aims_in_sight(hz)
		_burns_its_lamp(hz)
		_throw_hits(hz)
		_throws_the_ball_off(hz)
		_never_stops_the_ball(hz)
		_throws_nothing_solid(hz)
		_leaves_who_stands_out(hz)
		_slings(hz)
		_walls_have_a_limit(hz)
		_hull_stays_slow(hz)
		_leaps_over(hz)
		_lands_in_view(hz)
		_lands_ahead_of_a_roller(hz)
		_finds_nowhere(hz)
		_makes_room(hz)
		_always_in_full(hz)
		_holds_the_rest(hz)
		_leaves(hz)
	Engine.physics_ticks_per_second = usual
	print("rogue_fisher_test: %s" % ("PASS" if failures == 0 else "FAIL"))
	game.free()
	quit(0 if failures == 0 else 1)


func _crane(place := {}) -> Node3D:
	var rogue = game.ctx.spawner.spawn_enemy("rogue_crane", at)
	rogue.set_physics_process(false)
	rogue.live = func(): return true
	rogue.meet(1)
	rogue.take_place(place)
	return rogue


func _ball_at(rogue: Node3D, metres: float, velocity := Vector3.ZERO) -> void:
	var spot := rogue.global_position + Vector3(metres, 0.0, 0.0)
	game.player.reset_to(game.ctx.terrain.drop_point(spot.x, spot.z, 1.05), velocity)


func _waits(hz: int) -> void:
	var rogue := _crane({"starts_past_z": at.z + 30.0})
	_ball_at(rogue, 20.0)
	for _i in hz * 3:
		rogue.step_sim(1.0 / hz)
	_check(rogue.act == rogue.Act.WAIT, "%d Hz: it stands while the ball is short of its place's line" % hz)
	game.player.reset_to(game.player.ball_position() + Vector3(0.0, 0.0, 40.0))
	rogue.step_sim(1.0 / hz)
	_check(rogue.act == rogue.Act.LEAP, "%d Hz: it starts once the ball is past the line" % hz)
	rogue.free()


# The light a blow leaves on whoever dealt it does not lie on a machine that opens: it opens in its own paint.
# Shut, the same machine shows that the light would be seen here.
func _keeps_its_paint(hz: int) -> void:
	var rogue := _crane()
	_ball_at(rogue, 20.0)
	rogue.begin_act(rogue.Act.OPEN)
	rogue.step_sim(1.0 / hz)
	var before := _paint(rogue)
	rogue.hold_strike_light(0.6)
	var same := before.size() > 0
	for _i in ceili(hz * 0.7):
		rogue.step_sim(1.0 / hz)
		same = same and _paint(rogue) == before
	_check(same and rogue.is_weak(), "%d Hz: open after its blow, it keeps its own paint and texture" % hz)
	rogue.begin_act(rogue.Act.AIM)
	rogue.step_sim(1.0 / hz)
	before = _paint(rogue)
	rogue.hold_strike_light(0.6)
	_check(_paint(rogue) != before, "%d Hz: (control) shut, the light is seen on it" % hz)
	rogue.free()


# Every part but the core, which is meant to light up.
func _paint(body: Node3D) -> Array:
	var out := []
	for part in body.find_children("*", "MeshInstance3D", true, false):
		var mat := part.material_override as StandardMaterial3D
		if mat != null and not String(part.name).contains("Core"):
			out.append([part.name, mat.albedo_color, mat.albedo_texture, mat.emission_enabled, mat.shading_mode])
	return out


# Down the canal of its own place: whatever the ball's speed, it leaves its rim in time to stand ahead of it.
func _goes_ahead(hz: int) -> void:
	var place: Dictionary = RogueDirector.read_sites("park_dam").rogue_places[0]
	for speed in [22.0, 30.0, 38.0]:
		var rogue := _crane(place)
		rogue.global_position = game.ctx.terrain.drop_point(99.0, 0.0, rogue.half_height + 0.1)
		var z := -98.0
		while not rogue.in_flight() and z < 60.0:
			game.player.reset_to(game.ctx.terrain.drop_point(128.0, z, 1.05), Vector3(0.0, 0.0, speed))
			rogue.step_sim(1.0 / hz)
			z += speed / hz
		var spot: Vector3 = rogue.goes_to
		var before: float = rogue.seconds_ahead(spot) if spot.is_finite() else -INF
		_check(rogue.in_flight() and spot.z > z and before >= 1.2, "%d Hz: a ball at %.0f m/s, at z %.0f, sends it to z %.0f, %.1f s before the ball" % [hz, speed, z, spot.z, before])
		# The timber gate at z 100 is taller than it is: behind that nobody sees it wait.
		_check(spot.z < 96.0, "%d Hz: it waits on the near side of the timber gate, at z %.0f" % [hz, spot.z])
		_check(absf(spot.x - 128.0) - Tuning.RADIUS >= 8.0, "%d Hz: %.1f m beside the way of the ball's edge" % [hz, absf(spot.x - 128.0) - Tuning.RADIUS])
		rogue.free()


func _warns(hz: int) -> void:
	for act in ["CAST", "LIFT"]:
		var rogue := _crane()
		_ball_at(rogue, 20.0)
		rogue.started = true
		rogue.begin_act(rogue.Act[act])
		var shown := 0.0
		while rogue.act == rogue.Act[act] and shown < 6.0:
			rogue.step_sim(1.0 / hz)
			shown += 1.0 / hz
		_check(shown >= LEAST_WARNING - 0.001 and shown < 6.0, "%d Hz: %s warns %.2f s before anything flies" % [hz, act.to_lower(), shown])
		rogue.free()


func _opens_in_reach(hz: int) -> void:
	var rogue := _crane()
	rogue.started = true
	_ball_at(rogue, Rival.REACH + 20.0)
	rogue.open_or_follow(rogue.Act.OPEN)
	_check(not rogue.is_weak() and rogue.act == rogue.Act.LEAP, "%d Hz: with the ball out of reach it follows and stays shut" % hz)
	_ball_at(rogue, 20.0)
	rogue.open_or_follow(rogue.Act.OPEN)
	_check(rogue.is_weak(), "%d Hz: with the ball in reach it opens" % hz)
	var open := 0.0
	while rogue.is_weak() and open < 10.0:
		rogue.step_sim(1.0 / hz)
		open += 1.0 / hz
	_check(open >= Rival.RUN_UP_S - 0.001 and open < 10.0, "%d Hz: it stays open %.2f s, one run-up" % [hz, open])
	rogue.open_or_follow(rogue.Act.OPEN)
	_ball_at(rogue, Rival.REACH + 20.0)
	var alone := 0.0
	while rogue.is_weak() and alone < 10.0:
		rogue.step_sim(1.0 / hz)
		alone += 1.0 / hz
	_check(absf(alone - Rival.LOST_S) < 0.1, "%d Hz: it shuts %.2f s after the ball has gone" % [hz, alone])
	rogue.free()


# A block 6 m high on level ground, with a ramp up to it on one side if there is one.
class Block:
	var top := 6.0
	var ramp := false

	func height(x: float, _z: float) -> float:
		if absf(x) < 8.0:
			return 2000.0 + top
		return 2000.0 + (maxf(0.0, top - (x - 8.0) * 0.5) if ramp and x > 0.0 else 0.0)

	func drop_point(x: float, z: float, clearance := 1.8) -> Vector3:
		return Vector3(x, height(x, z) + clearance, z)


# On top of a block it throws, but it stands open only where a ball can roll to it.
func _opens_where_a_ball_gets_to(hz: int) -> void:
	for row in [[6.0, false, false], [0.0, false, true], [6.0, true, true]]:
		var rogue := _crane()
		var ground := Block.new()
		ground.top = row[0]
		ground.ramp = row[1]
		rogue.terrain = ground
		rogue.started = true
		rogue.global_position = ground.drop_point(0.0, 0.0, rogue.half_height + 0.1)
		game.player.reset_to(ground.drop_point(30.0, 0.0, 1.05), Vector3.ZERO)
		rogue.open_or_follow(rogue.Act.OPEN)
		_check(rogue.is_weak() == row[2], "%d Hz: %.0f m up%s it %s" % [hz, row[0], " a ramp" if row[1] else "", "opens" if row[2] else "does not open"])
		rogue.free()


# Hits as the ball deals them: at this speed, through the one door for damage.
func _ram(rogue: Node3D, speed: float) -> float:
	_ball_at(rogue, 5.0, Vector3(-speed, 0.0, 0.0))
	rogue.judge_afresh()
	var before: float = rogue.hp
	game.ctx.spawner.strike(rogue, "ram", speed)
	return before - rogue.hp


func _rams(hz: int) -> void:
	var rogue := _crane()
	rogue.started = true
	rogue.begin_act(rogue.Act.LEAP)
	var pieces: int = rogue.pieces_left()
	var soft := _ram(rogue, Rival.GOOD_RAM - 4.0)
	_check(rogue.pieces_left() == pieces and rogue.good_rams == 0, "%d Hz: a soft ram takes %.0f and tears nothing off" % [hz, soft])
	var shut := _ram(rogue, 22.0)
	_check(rogue.pieces_left() == pieces - 1 and rogue.good_rams == 1, "%d Hz: a good ram on the armour tears one piece off" % hz)
	rogue.begin_act(rogue.Act.OPEN)
	var open := _ram(rogue, 22.0)
	_check(shut > soft and open > shut * 1.5, "%d Hz: a good ram takes %.0f shut and %.0f open" % [hz, shut, open])
	var fast := _ram(rogue, 25.0)
	_check(fast >= open, "%d Hz: a good ram at 25 m/s while it lies open takes %.0f of %.0f" % [hz, fast, rogue.max_hp])
	var half: float = rogue.max_hp * Rival.LEAVE_AT
	_check(half / shut > 6.0 and half / shut < 13.0 and half / open > 3.0 and half / open < 7.0,
		"%d Hz: the first meeting lasts %.1f good rams shut or %.1f open" % [hz, half / shut, half / open])
	rogue.begin_act(rogue.Act.CAST)
	_ram(rogue, 22.0)
	_check(rogue.is_weak() and rogue.telegraph() == null, "%d Hz: a good ram into the wind-up spoils it" % hz)
	rogue.free()


func _drags(hz: int) -> void:
	var rogue := _crane()
	rogue.started = true
	_ball_at(rogue, 24.0, Vector3(0.0, 0.0, 22.0))
	rogue.lay_hook(game.player.ball_position())
	rogue.begin_act(rogue.Act.STUCK)
	rogue.lay_hook(game.player.ball_position() + Vector3(0.0, 0.0, 12.0))
	rogue.step_sim(1.0 / hz)
	_check(rogue.act == rogue.Act.STUCK, "%d Hz: beside the rope nothing happens" % hz)
	rogue.lay_hook(game.player.ball_position())
	rogue.step_sim(1.0 / hz)
	_check(rogue.act == rogue.Act.TOW and rogue.catches == 1, "%d Hz: rolling over the hook catches the ball" % hz)
	var before: Vector3 = game.player.state.velocity
	var start: Vector3 = rogue.global_position
	for _i in hz:
		rogue.step_sim(1.0 / hz)
	_check(game.player.state.velocity == before, "%d Hz: the rope leaves the ball's speed alone" % hz)
	_check(rogue.global_position.distance_to(start) > 3.0, "%d Hz: and drags the crane %.1f m in a second" % [hz, rogue.global_position.distance_to(start)])
	_check(game.player.exceptions.holding(rogue), "%d Hz: the ball passes through what it drags" % hz)
	rogue.free()


func _drags_from_afar(hz: int) -> void:
	var rogue := _crane()
	rogue.started = true
	_ball_at(rogue, 100.0, Vector3(22.0, 0.0, 0.0))
	rogue.lay_hook(game.player.ball_position())
	rogue.begin_act(rogue.Act.STUCK)
	rogue.step_sim(1.0 / hz)
	var peak := 0.0
	for _i in hz * 2:
		if rogue.act != rogue.Act.TOW:
			break
		rogue.step_sim(1.0 / hz)
		peak = maxf(peak, rogue.velocity.length())
	_check(rogue.catches == 1 and peak > 22.0 and peak <= 22.0 + float(rogue.FISH.reel_max) + 10.0, "%d Hz: a catch 100 m off is wound in at %.0f m/s at most" % [hz, peak])
	rogue.free()


# How a whole cast ends for a ball that ends up this far beside the mark.
func _cast_beside(hz: int, metres: float) -> bool:
	var rogue := _crane()
	rogue.started = true
	_ball_at(rogue, 24.0)
	rogue.begin_act(rogue.Act.CAST)
	game.player.reset_to(game.player.ball_position() + Vector3(0.0, 0.0, metres))
	var seconds := 0.0
	while rogue.act in [rogue.Act.CAST, rogue.Act.FLY] and seconds < 6.0:
		rogue.step_sim(1.0 / hz)
		seconds += 1.0 / hz
	var took: bool = rogue.act == rogue.Act.TOW
	rogue.free()
	return took


func _throw_hits(hz: int) -> void:
	for aside in [0.0, 9.0]:
		var rogue := _crane()
		rogue.started = true
		_ball_at(rogue, 24.0)
		var hits := []
		rogue.hit_player.connect(func(amount: float, shove: Vector3): hits.append([amount, shove]))
		rogue.begin_act(rogue.Act.LIFT)
		game.player.reset_to(game.player.ball_position() + Vector3(0.0, 0.0, aside))
		var seconds := 0.0
		while rogue.act in [rogue.Act.LIFT, rogue.Act.THROW] and seconds < 6.0:
			rogue.step_sim(1.0 / hz)
			seconds += 1.0 / hz
		if aside == 0.0:
			_check(hits.size() == 1 and float(hits[0][0]) > 0.0, "%d Hz: its throw hits a ball on the mark once" % hz)
			var push: Vector3 = hits[0][1] if hits.size() == 1 else Vector3.INF
			_check(Vector2(push.x, push.z).length() <= Brute.SLAM_SHOVE + 0.01, "%d Hz: with the push of any heavy hit, %.1f m/s" % [hz, Vector2(push.x, push.z).length()])
			for way in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
				var after: Vector3 = way * 20.0 + DamageRule.shove(way * 20.0, Vector3(9.0, 4.0, 0.0))
				_check(Vector2(after.x, after.z).length() >= 20.0 - 0.01, "%d Hz: and it takes no speed from a ball rolling %s" % [hz, way])
		else:
			_check(hits.is_empty(), "%d Hz: a ball that left the mark goes free" % hz)
		rogue.free()


# The nearer to the middle, the surer the push: right under it, away from the crane, and further out, out of the mark.
func _throws_the_ball_off(hz: int) -> void:
	for off in [Vector3.ZERO, Vector3(0.0, 0.0, 0.5), Vector3(-0.5, 0.0, 0.0), Vector3(0.0, 0.0, 2.0)]:
		var rogue := _crane()
		rogue.started = true
		_ball_at(rogue, 24.0)
		var pushes := []
		rogue.hit_player.connect(func(_amount: float, shove: Vector3): pushes.append(Vector3(shove.x, 0.0, shove.z)))
		rogue.begin_act(rogue.Act.LIFT)
		game.player.reset_to(game.player.ball_position() + off)
		var seconds := 0.0
		while rogue.act in [rogue.Act.LIFT, rogue.Act.THROW] and seconds < 6.0:
			rogue.step_sim(1.0 / hz)
			seconds += 1.0 / hz
		var from_it: Vector3 = game.player.ball_position() - rogue.global_position
		from_it.y = 0.0
		var way: Vector3 = off.normalized() if off.length() > 1.5 else from_it.normalized()
		var push: Vector3 = pushes[0] if pushes.size() == 1 else Vector3.ZERO
		_check(absf(push.length() - 9.0) < 0.01 and push.normalized().dot(way) > 0.99,
			"%d Hz: %.1f m from the middle it gives %d push of %.1f m/s, %s" % [hz, off.length(), pushes.size(), push.length(), "out of the mark" if off.length() > 1.5 else "away from the crane"])
		rogue.free()


# A slow ball that comes straight at it is knocked off its line, never stopped, wherever the blow lands.
func _never_stops_the_ball(hz: int) -> void:
	for off in [Vector3.ZERO, Vector3(0.5, 0.0, 0.0), Vector3(2.0, 0.0, 0.0), Vector3(2.0, 0.0, 2.0)]:
		for speed in [5.0, 2.0]:
			var rogue := _crane()
			rogue.started = true
			_ball_at(rogue, 30.0, Vector3(-speed, 0.0, 0.0))
			var pushes := []
			rogue.hit_player.connect(func(_amount: float, shove: Vector3): pushes.append(shove))
			rogue.begin_act(rogue.Act.LIFT)
			var middle: Vector3 = rogue.telegraph().center
			var rolls := Vector3(-speed, 0.0, 0.0)
			game.player.reset_to(game.ctx.terrain.drop_point(middle.x + off.x, middle.z + off.z, 1.05), rolls)
			var seconds := 0.0
			while rogue.act in [rogue.Act.LIFT, rogue.Act.THROW] and seconds < 6.0:
				rogue.step_sim(1.0 / hz)
				seconds += 1.0 / hz
			var after := rolls + DamageRule.shove(rolls, pushes[0] if pushes.size() == 1 else -rolls)
			var fast := Vector2(after.x, after.z).length()
			_check(pushes.size() == 1 and fast >= speed - 0.01 and after.x <= -speed + 0.01,
				"%d Hz: a ball at %.0f m/s straight at it, hit %.1f m from the middle, rolls on at %.1f m/s" % [hz, speed, off.length(), fast])
			rogue.free()


# A machine it throws never stands in the ball's way: it breaks when it hits, and only then.
func _throws_nothing_solid(hz: int) -> void:
	for aside in [0.0, 9.0]:
		var rogue := _crane()
		rogue.started = true
		_ball_at(rogue, 24.0)
		var thrown = game.ctx.spawner.spawn_enemy("chaser", at + Vector3(0.0, 0.0, -14.0))
		thrown.set_physics_process(false)
		thrown.hp = 500.0
		var layer: int = thrown.collision_layer
		rogue.begin_act(rogue.Act.LIFT)
		_check(rogue.carries() == thrown and game.player.exceptions.holding(thrown), "%d Hz: the ball rolls through what it carries" % hz)
		game.player.reset_to(game.player.ball_position() + Vector3(0.0, 0.0, aside))
		var inside := 0
		var seconds := 0.0
		while rogue.act in [rogue.Act.LIFT, rogue.Act.THROW] and seconds < 6.0:
			rogue.step_sim(1.0 / hz)
			seconds += 1.0 / hz
			if not thrown.is_dead() and thrown.global_position.distance_to(game.player.ball_position()) < 1.0 + thrown.radius:
				inside += 1
		_check(inside <= hz / 10, "%d Hz: the two overlap for %d ticks" % [hz, inside])
		if aside == 0.0:
			_check(thrown.is_dead(), "%d Hz: a machine that hits the ball breaks" % hz)
		else:
			_check(not thrown.is_dead() and thrown.collision_layer == layer, "%d Hz: one that misses it stays whole and solid" % hz)
		thrown.free()
		rogue.free()


# A machine that stands out wears a part the player hunts for. The next one is taken in its place.
func _leaves_who_stands_out(hz: int) -> void:
	var rogue := _crane()
	rogue.started = true
	_ball_at(rogue, 24.0)
	var wearer = game.ctx.spawner.spawn_enemy("chaser", at + Vector3(0.0, 0.0, -10.0))
	var plain = game.ctx.spawner.spawn_enemy("chaser", at + Vector3(0.0, 0.0, -14.0))
	for machine in [wearer, plain]:
		machine.set_physics_process(false)
	wearer.stand_out(true)
	rogue.begin_act(rogue.Act.LIFT)
	_check(rogue.carries() == plain, "%d Hz: it leaves a machine that stands out where it is" % hz)
	rogue.free()
	wearer.free()
	plain.free()


# Nothing is thrown after a ball that drives away. One that hardly rolls gets a throw from as far as
# it reaches, one that comes back does not, and neither does one too far off to be hit.
func _throws_after(hz: int) -> void:
	var rogue := _crane()
	rogue.started = true
	for row in [[80.0, 20.0, false], [80.0, 3.0, true], [80.0, -20.0, false], [130.0, 3.0, false]]:
		_ball_at(rogue, row[0], Vector3(row[1], 0.0, 0.0))
		rogue.look_who_leads()
		_check(rogue.can_throw_after() == row[2], "%d Hz: %.0f m off at %.0f m/s it %s" % [hz, row[0], row[1], "throws after it" if row[2] else "follows first"])
	rogue.free()


func _near_is_enough(hz: int) -> void:
	_check(_cast_beside(hz, 12.0), "%d Hz: a hook aimed 12 m beside the ball takes" % hz)
	_check(not _cast_beside(hz, 18.0), "%d Hz: one aimed 18 m beside it does not" % hz)


# Dragged into a wall at any speed it loses a good ram's worth or two, never the whole meeting.
func _walls_have_a_limit(hz: int) -> void:
	var rogue := _crane()
	var worst: float = float(rogue.FISH.wall_hardest) * float(rogue.FISH.wall_damage)
	rogue.started = true
	rogue.begin_act(rogue.Act.OPEN)
	var before: float = rogue.hp
	rogue.hurt_on_wall(300.0)
	_check(before - rogue.hp > 20.0 and before - rogue.hp <= worst + 0.1 and worst < rogue.max_hp * 0.2, "%d Hz: the hardest wall takes %.0f" % [hz, before - rogue.hp])
	rogue.free()


func _slings(hz: int) -> void:
	var rogue := _crane()
	rogue.started = true
	_ball_at(rogue, 14.0, Vector3(10.0, 0.0, 0.0))
	game.camera.snap(Vector3.RIGHT)
	rogue.lay_hook(game.player.ball_position())
	rogue.begin_act(rogue.Act.STUCK)
	var seconds := 0.0
	while rogue.act != rogue.Act.OPEN and seconds < 12.0:
		rogue.step_sim(1.0 / hz)
		seconds += 1.0 / hz
	var ahead: float = rogue.global_position.x - game.player.ball_position().x
	_check(rogue.is_weak() and ahead > 5.0 and ahead < Rival.REACH, "%d Hz: after %.1f s the ride is over and it lies open %.0f m ahead of the ball" % [hz, seconds, ahead])
	_check(game.player.state.velocity == Vector3(10.0, 0.0, 0.0), "%d Hz: the ball kept its speed all along" % hz)
	rogue.free()


func _hull_stays_slow(hz: int) -> void:
	var rogue := _crane()
	rogue.started = true
	_ball_at(rogue, -20.0)
	rogue.global_position.y -= 2.0
	rogue.begin_act(rogue.Act.CAST)
	var turned := 0.0
	var moved := 0.0
	for _i in hz:
		var yaw: float = rogue.rotation.y
		var was: Vector3 = rogue.global_position
		rogue.step_sim(1.0 / hz)
		turned = maxf(turned, absf(angle_difference(yaw, rogue.rotation.y)) * hz)
		moved = maxf(moved, rogue.global_position.distance_to(was) * Engine.physics_ticks_per_second)
	_check(turned > 0.5 and turned <= Rival.TURN_TOP_RAD + 0.01, "%d Hz: it turns at %.1f rad/s at most" % [hz, turned])
	_check(moved <= Rival.SLIDE_TOP_MPS + 0.1, "%d Hz: it climbs out of the ground at %.0f m/s at most" % [hz, moved])
	rogue.free()


class Ridge:
	var top := 0.0

	func height(x: float, _z: float) -> float:
		return top if absf(x - 30.0) < 6.0 else 0.0


func _leaps_over(hz: int) -> void:
	var rogue := _crane()
	var real = rogue.terrain
	var ridge := Ridge.new()
	rogue.terrain = ridge
	rogue.global_position = Vector3(0.0, rogue.half_height, 0.0)
	var to := Vector3(60.0, rogue.half_height, 0.0)
	var low: float = rogue.seconds_over(to)
	ridge.top = 18.0
	var high: float = rogue.seconds_over(to)
	ridge.top = 0.0
	var far: float = rogue.seconds_over(Vector3(78.0, rogue.half_height, 0.0))
	_check(far > low and 78.0 / far <= 37.0, "%d Hz: a leap of 78 m takes %.2f s, no faster through the air" % [hz, far])
	var apex: float = rogue.half_height + rogue.GRAVITY * high * high / 8.0
	_check(high > low and apex > 18.0 + rogue.half_height, "%d Hz: a leap takes %.2f s on the flat and %.2f s over a ridge of 18 m" % [hz, low, high])
	rogue.terrain = real
	rogue.free()


# Far from the ball the horde moves in a simpler way that would undo a leap.
func _always_in_full(hz: int) -> void:
	var rogue := _crane()
	_check(rogue.is_shadow_caster_kind(), "%d Hz: it keeps its full motion however far the ball is" % hz)
	rogue.free()


# Where it lands, from the ball as it is by then. The ball rolls on at `rolls` all the while.
func _lands(hz: int, look: Vector3, stands: Vector3, rolls := Vector3.ZERO) -> Vector3:
	var rogue := _crane()
	rogue.started = true
	game.player.reset_to(game.ctx.terrain.drop_point(at.x, at.z, 1.05), Vector3.ZERO)
	game.camera.snap(look)
	rogue.global_position = game.ctx.terrain.drop_point(at.x + stands.x, at.z + stands.z, rogue.half_height + 0.1)
	rogue.begin_act(rogue.Act.LEAP)
	var flew := false
	var seconds := 0.0
	while seconds < 12.0 and not (flew and not rogue.in_flight()):
		if rolls != Vector3.ZERO:
			var next: Vector3 = game.player.ball_position() + rolls / hz
			game.player.reset_to(game.ctx.terrain.drop_point(next.x, next.z, 1.05), rolls)
			game.camera.snap(look)
		rogue.step_sim(1.0 / hz)
		flew = flew or rogue.in_flight()
		seconds += 1.0 / hz
	var landed: Vector3 = rogue.global_position - game.player.ball_position() if flew else Vector3.INF
	rogue.free()
	return landed


# The ball stands, the machine comes from behind the player: it has to land in front of them.
func _lands_in_view(hz: int) -> void:
	var worst := INF
	for look in [Vector3.FORWARD, Vector3.BACK, Vector3.RIGHT]:
		var yaw_before: float = atan2(-look.x, -look.z)
		var landed := _lands(hz, look, -look * 30.0)
		var front := landed.dot(look) if landed.is_finite() else -INF
		worst = minf(worst, minf(front, Vector2(landed.x, landed.z).length() - View.OFF_LINE + View.PAST_BALL))
		_check(absf(angle_difference(game.camera.yaw, yaw_before)) < 0.001, "%d Hz: looking %s, the camera stays as it was" % [hz, look])
	_check(worst >= View.PAST_BALL - 1.0, "%d Hz: from behind the player it lands in front of them, %.1f m past the ball at least" % [hz, worst])
	View.plant = "blind"
	var blind := _lands(hz, Vector3.FORWARD, Vector3.BACK * 30.0)
	View.plant = ""
	_check(blind.is_finite() and blind.dot(Vector3.FORWARD) < 0.0, "%d Hz: without the rule it would land %.0f m behind the ball" % [hz, blind.dot(Vector3.BACK)])


# The ball drives off while it holds something up: that drops with one clang, it hangs there and begins
# nothing more, until the ball turns round. Then it warns as long as ever. What already flies flies on.
func _lets_a_ball_go(hz: int) -> void:
	var rogue := _crane()
	rogue.started = true
	_ball_at(rogue, 20.0)
	var clangs := []
	var hits := []
	rogue.clanked.connect(func(spot: Vector3): clangs.append(spot))
	rogue.hit_player.connect(func(_amount: float, _shove: Vector3): hits.append(true))
	rogue.begin_act(rogue.Act.LIFT)
	rogue.step_sim(1.0 / hz)
	_ball_at(rogue, 12.0, Vector3(34.0, 0.0, 0.0))
	rogue.step_sim(1.0 / hz)
	_check(rogue.act == rogue.Act.LIFT, "%d Hz: a ball 12 m past it has not left it behind yet" % hz)
	_ball_at(rogue, 18.0, Vector3(34.0, 0.0, 0.0))
	rogue.step_sim(1.0 / hz)
	_check(rogue.act == rogue.Act.SLUMP and rogue.telegraph() == null and rogue.carries() == null and clangs.size() == 1,
		"%d Hz: 18 m past it, what it lifted drops with %d clang and its mark is gone" % [hz, clangs.size()])
	_ball_at(rogue, 12.0, Vector3(34.0, 0.0, 0.0))
	rogue.step_sim(1.0 / hz)
	_check(rogue.is_left_behind(), "%d Hz: back at 12 m that has not ended, so nothing flickers" % hz)
	var began := false
	for i in hz * 5:
		_ball_at(rogue, 60.0, Vector3(34.0, 0.0, 0.0))
		rogue.step_sim(1.0 / hz)
		began = began or rogue.act in [rogue.Act.LIFT, rogue.Act.THROW, rogue.Act.CAST, rogue.Act.FLY]
	_check(not began and hits.is_empty(), "%d Hz: for 5 s it begins nothing against a ball that drives away" % hz)
	var seconds := 0.0
	var warned := 0.0
	rogue.global_position = game.ctx.terrain.drop_point(CANAL.x, CANAL.z, rogue.half_height + 0.1)
	while not rogue.act in [rogue.Act.THROW, rogue.Act.FLY] and seconds < 12.0:
		game.player.reset_to(game.ctx.terrain.drop_point(CANAL.x, rogue.global_position.z + 30.0, 1.05), Vector3(0.0, 0.0, -8.0))
		game.camera.snap(Vector3(0.0, 0.0, -1.0))
		rogue.step_sim(1.0 / hz)
		seconds += 1.0 / hz
		warned += 1.0 / hz if rogue.act in [rogue.Act.LIFT, rogue.Act.CAST] else 0.0
	_check(seconds < 9.0 and warned >= LEAST_WARNING - 0.001, "%d Hz: the ball turns round and %.1f s later something flies, %.2f s of that shown" % [hz, seconds, warned])
	rogue.free()
	var other := _crane()
	other.started = true
	_ball_at(other, 20.0)
	other.begin_act(other.Act.LIFT)
	for i in hz * 4:
		if other.act != other.Act.LIFT:
			break
		other.step_sim(1.0 / hz)
	_ball_at(other, 40.0, Vector3(30.0, 0.0, 0.0))
	other.step_sim(1.0 / hz)
	_check(other.act == other.Act.THROW, "%d Hz: what is in the air when the ball drives off flies on" % hz)
	other.free()


# A closed gate across the ball's way: the mark lies on the near side of it, and is shown for 0.9 s at the
# least. Too close to the gate for that, it does not throw. Without the rule the mark lies behind it.
func _aims_in_sight(hz: int) -> void:
	var wall := _gate()
	for row in [[44.0, "", true], [28.0, "", true], [44.0, "blind", true], [16.0, "", false]]:
		var rogue := _crane()
		rogue.started = true
		await _rolls_at_a_gate(rogue, wall, row[0])
		View.plant = row[1]
		rogue.begin_act(rogue.Act.AIM)
		var seconds := 0.0
		while rogue.act == rogue.Act.AIM and seconds < 2.0:
			_rolls()
			rogue.step_sim(1.0 / hz)
			seconds += 1.0 / hz
		_check((rogue.act == rogue.Act.LIFT) == row[2], "%d Hz: %.0f m before a gate it %s" % [hz, row[0], "throws" if row[2] else "does not throw"])
		if rogue.act == rogue.Act.LIFT:
			var off: float = wall.global_position.z - 1.0 - rogue.telegraph().center.z
			var warned := 0.0
			while rogue.act in [rogue.Act.LIFT, rogue.Act.THROW] and warned < 6.0:
				rogue.step_sim(1.0 / hz)
				warned += 1.0 / hz
			if row[1] == "":
				_check(off >= 2.0 and warned >= Aim.LEAST_S - 0.001, "%d Hz: its mark lies %.1f m before the gate, shown for %.2f s" % [hz, off, warned])
			else:
				_check(off < 0.0, "%d Hz: (control) without the rule it lies %.1f m behind it" % [hz, -off])
		View.plant = ""
		rogue.free()
	await _waits_for_the_gate(hz, wall)
	wall.free()
	await physics_frame


# Not seen from where it stands, and the gate is shut: it jumps once, then waits there and throws when the gate is open.
func _waits_for_the_gate(hz: int, wall: StaticBody3D) -> void:
	var rogue := _crane()
	rogue.started = true
	await _rolls_at_a_gate(rogue, wall, 16.0)
	View.plant = "nowhere"
	rogue.begin_act(rogue.Act.LEAP)
	var seconds := 0.0
	while rogue.act == rogue.Act.LEAP and seconds < 8.0:
		_rolls()
		rogue.step_sim(1.0 / hz)
		seconds += 1.0 / hz
	var stayed: bool = rogue.act == rogue.Act.AIM
	for _i in int(hz * 2.9):
		_rolls()
		rogue.step_sim(1.0 / hz)
		stayed = stayed and rogue.act == rogue.Act.AIM
	_check(stayed, "%d Hz: with the gate shut it stays and aims, it does not jump again and again" % hz)
	await _rolls_at_a_gate(null, wall, 200.0)
	for _i in hz / 2:
		_rolls()
		if rogue.act == rogue.Act.AIM:
			rogue.step_sim(1.0 / hz)
	_check(rogue.act == rogue.Act.LIFT, "%d Hz: and throws once the gate is open" % hz)
	View.plant = ""
	rogue.free()


func _gate() -> StaticBody3D:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(60.0, 24.0, 2.0)
	wall.add_child(shape)
	root.add_child(wall)
	return wall


func _rolls() -> void:
	game.player.reset_to(game.ctx.terrain.drop_point(CANAL.x, CANAL.z, 1.05), Vector3(0.0, 0.0, 26.0))


# The ball rolls down the canal at 26 m/s, the gate stands `metres` ahead of it, the machine beside its way.
func _rolls_at_a_gate(rogue: Node3D, wall: StaticBody3D, metres: float) -> void:
	_rolls()
	game.camera.snap(Vector3(0.0, 0.0, 1.0))
	wall.global_position = game.ctx.terrain.drop_point(CANAL.x, CANAL.z, 0.0) + Vector3(0.0, 0.0, metres)
	await physics_frame
	await physics_frame
	_rolls()
	if rogue != null:
		rogue.global_position = game.ctx.terrain.drop_point(CANAL.x - 14.0, CANAL.z + 10.0, rogue.half_height + 0.1)


# Whichever side the ball sees it from: while it warns, its lamp burns above everything else on it, and at no other time.
func _burns_its_lamp(hz: int) -> void:
	var rogue := _crane()
	rogue.started = true
	_ball_at(rogue, 20.0)
	for _i in hz / 2:
		rogue.step_sim(1.0 / hz)
	var before := _glass(rogue)
	rogue.begin_act(rogue.Act.LIFT)
	var dark := 0
	var red_core := 0
	var ticks := 0
	while rogue.act in [rogue.Act.LIFT, rogue.Act.THROW] and ticks < hz * 6:
		rogue.step_sim(1.0 / hz)
		ticks += 1
		if not rogue.act in [rogue.Act.LIFT, rogue.Act.THROW]:
			break
		if ticks > hz * LAMP_WITHIN_S and _glass(rogue) < 1.0:
			dark += 1
		var heart := rogue.find_child("GateCraneCore", true, false) as MeshInstance3D
		if T.plant_active("--plant-red-core"):
			heart.material_override = Palette.solid(Palette.HAZARD, 1.0)
		var core := heart.material_override as StandardMaterial3D
		if core.emission_enabled and core.emission.is_equal_approx(Palette.HAZARD):
			red_core += 1
	_check(before == 0.0 and dark == 0 and ticks > hz, "%d Hz: its lamp is out at first and burns from the mark to the blow (%.2f before, %d of %d ticks dark)" % [hz, before, dark, ticks])
	_check(red_core == 0, "%d Hz: nothing but the lamp turns red (%d ticks)" % [hz, red_core])
	for _i in hz:
		rogue.step_sim(1.0 / hz)
	_check(not rogue.lamp_burns() and _glass(rogue) == 0.0, "%d Hz: and goes out when the throw is down" % hz)
	var top := -INF
	var lamp := rogue.find_child("CraneLamp", true, false) as MeshInstance3D
	for part: MeshInstance3D in rogue.find_children("*", "MeshInstance3D", true, false):
		if part != lamp and part.is_visible_in_tree() and lamp.get_parent().is_ancestor_of(part):
			top = maxf(top, (rogue.global_transform.affine_inverse() * part.global_transform * part.get_aabb()).end.y)
	var glass := _glass_box(lamp)
	_check(glass.get_center().y > top and glass.size.y > 0.6, "%d Hz: its glass stands over everything else on it (%.2f m over %.2f m)" % [hz, glass.get_center().y, top])
	rogue.free()


# What the glass of its lamp is told to show: 0 is out, 1 is red.
func _glass(rogue: Node3D) -> float:
	if T.plant_active("--plant-lamp-stays-out"):
		return 0.0
	if T.plant_active("--plant-lamp-always-on"):
		return 1.0
	var lamp := rogue.find_child("CraneLamp", true, false) as MeshInstance3D
	return float(lamp.get_instance_shader_parameter("inst_lamp"))


func _glass_box(lamp: MeshInstance3D) -> AABB:
	for i in lamp.mesh.get_surface_count():
		var paint := lamp.get_surface_override_material(i) as ShaderMaterial
		if lamp.mesh.surface_get_material(i).resource_name == "lamp_glass" and Color(paint.get_shader_parameter("warning")).is_equal_approx(Palette.HAZARD):
			var points: PackedVector3Array = lamp.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			var box := AABB(points[0], Vector3.ZERO)
			for point in points:
				box = box.expand(point)
			return box
	return AABB()


# With no place in sight it does not whirl its hook for ever.
func _finds_nowhere(hz: int) -> void:
	var rogue := _crane()
	rogue.started = true
	_ball_at(rogue, 20.0)
	View.plant = "nowhere"
	rogue.begin_act(rogue.Act.LEAP)
	var seconds := 0.0
	var hung := 0.0
	while not rogue.act in [rogue.Act.LIFT, rogue.Act.THROW] and seconds < 8.0:
		rogue.step_sim(1.0 / hz)
		seconds += 1.0 / hz
		if rogue.act == rogue.Act.AIM and rogue.hook_hangs():
			hung += 1.0 / hz
	var warned := 0.0
	while rogue.act == rogue.Act.LIFT and warned < 6.0:
		rogue.step_sim(1.0 / hz)
		warned += 1.0 / hz
	View.plant = ""
	_check(hung >= 0.5 and hung < 0.8 and warned >= LEAST_WARNING, "%d Hz: its hook hangs for %.2f s first, then the throw warns %.2f s" % [hz, hung, warned])
	_check(seconds < 6.0, "%d Hz: with no place in sight it throws from where it is after %.1f s" % [hz, seconds])
	rogue.free()


func _lands_ahead_of_a_roller(hz: int) -> void:
	for look in [Vector3.FORWARD, Vector3.BACK]:
		var landed := _lands(hz, look, -look * 30.0, look * 15.0)
		_check(landed.is_finite() and landed.dot(look) >= View.PAST_BALL - 1.0,
			"%d Hz: rolling %s at 15 m/s, it lands %.1f m ahead of where the ball is by then" % [hz, look, landed.dot(look)])


func _makes_room(hz: int) -> void:
	var rogue := _crane()
	rogue.started = true
	_ball_at(rogue, 20.0)
	var close = game.ctx.spawner.spawn_enemy("chaser", at + Vector3(0.0, 0.0, 9.0))
	close.set_physics_process(false)
	rogue.begin_act(rogue.Act.OPEN)
	for _i in hz:
		rogue.step_sim(1.0 / hz)
	var spot: Vector3 = rogue.way_out(close.global_position, rogue.global_position)
	_check(close.is_rallying() and Vector2(spot.x - rogue.global_position.x, spot.z - rogue.global_position.z).length() >= Rival.ELBOW_ROOM,
		"%d Hz: whoever stands close is sent off to %.0f m" % [hz, Vector2(spot.x - rogue.global_position.x, spot.z - rogue.global_position.z).length()])
	close.free()
	var there = game.ctx.spawner.spawn_enemy("chaser", rogue.global_position + Vector3(0.0, 0.0, 50.0))
	there.set_physics_process(false)
	for _i in hz:
		rogue.step_sim(1.0 / hz)
	_check(not there.is_rallying(), "%d Hz: whoever stands 50 m off stays there" % hz)
	game.camera.snap(Vector3.FORWARD)
	rogue.begin_act(rogue.Act.LEAP)
	var waited := 0
	while not rogue.in_flight() and waited < hz * 3:
		rogue.step_sim(1.0 / hz)
		waited += 1
	var next: Vector3 = rogue.goes_to
	_check(next.is_finite(), "%d Hz: in the air it knows where it comes down" % hz)
	if not next.is_finite():
		print("  after %d ticks: act %s, at %s, ball %s, camera %s looks %s, spot %s" % [waited, rogue.act, rogue.global_position, game.player.ball_position(),
			game.camera.global_position, View.ahead(root.get_camera_3d()), rogue.landing_spot()])
		next = rogue.global_position
	there.global_position = game.ctx.terrain.drop_point(next.x, next.z + 9.0, 1.2)
	_check(rogue.is_crowded(next), "%d Hz: somebody stands 9 m from there" % hz)
	for _i in hz / 3:
		rogue.step_sim(1.0 / hz)
	_check(there.is_rallying(), "%d Hz: and goes before it lands" % hz)
	there.free()
	rogue.free()


func _is_pointed_at() -> void:
	var rogue := _crane()
	var plate := BossPlate.new()
	plate.bind(rogue)
	_check(plate.foe() == null, "nothing points at it before it fights")
	rogue.begin_act(rogue.Act.OPEN)
	_check(plate.foe() == rogue, "the edge of the picture points at it once it fights")
	_check(EdgeMarkers.head_of(rogue) == String(rogue.row.crew), "by the number painted on it: %s" % EdgeMarkers.head_of(rogue))
	rogue.leaving = true
	_check(plate.foe() == rogue, "and still on its way out, until it is gone")
	var cue := WindupRows.row("rogue_crane", rogue, "E34")
	_check(cue.get("sound") == "warn_winch" and cue.get("heard_from_body") == true, "its winch is heard from where it is")
	plate.free()
	rogue.free()


func _holds_the_rest(hz: int) -> void:
	var rogue := _crane()
	rogue.started = true
	_ball_at(rogue, 20.0)
	var near = game.ctx.spawner.spawn_enemy("chaser", at + Vector3(0.0, 0.0, 30.0))
	var far = game.ctx.spawner.spawn_enemy("chaser", at + Vector3(0.0, 0.0, Rival.STAGE + 40.0))
	for one in [near, far]:
		one.set_physics_process(false)
		one.remove_meta(AttackBudget.CLOCKED_OUT_META)
	rogue.step_sim(1.0 / hz)
	_check(AttackBudget.clocked_out(near) and not AttackBudget.clocked_out(far), "%d Hz: whoever is near may not attack, whoever is far may" % hz)
	_check(not AttackBudget.ask_elite(near, 1.2) and AttackBudget.ask_elite(far, 1.2), "%d Hz: and an elite near it keeps its second strike too" % hz)
	AttackBudget.forget(far)
	for one in [near, far, rogue]:
		one.free()


func _leaves(hz: int) -> void:
	var rogue := _crane()
	rogue.started = true
	var gone := []
	rogue.left.connect(func(_where: Vector3, wound: String): gone.append(wound))
	_ball_at(rogue, 20.0)
	rogue.begin_act(rogue.Act.OPEN)
	for _i in 12:
		_ram(rogue, 24.0)
	_check(rogue.leaving and is_equal_approx(rogue.hp, rogue.max_hp * Rival.LEAVE_AT), "%d Hz: at half health it leaves, never beaten" % hz)
	_check(rogue.wound() == Rival.RAMMED, "%d Hz: it keeps how it was hurt: %s" % [hz, rogue.wound()])
	var seconds := 0.0
	while is_instance_valid(rogue) and not rogue.is_queued_for_deletion() and seconds < 30.0:
		rogue.step_sim(1.0 / hz)
		seconds += 1.0 / hz
	_check(gone == [Rival.RAMMED], "%d Hz: it is gone after %.1f s" % [hz, seconds])
	if is_instance_valid(rogue):
		rogue.free()
