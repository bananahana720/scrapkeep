# smoke: timeout=1800s fixed-fps=60 (the real Pit, the real ball, headless)
extends "res://tests/pit_wake_test.gd"

# The Hoist Warden's first step as the stage has it: his cage hangs outside, on the way in, and a ram on it takes the first
# piece. Somebody who only holds forward gets it. The ball is never slowed, nothing red comes near it, and every ram has
# one answer. Then he pulls the cage up to him, out of every ball's reach, and a slam on a ramp brings both down.
# From the timbers on the fight is in pit_cage_end_test.gd.
# `60`, `90` or `120` after `--` runs that rate alone, and a name out of parts() that part alone.

const CageOut := preload("res://src/combat/pit_cage_out.gd")
const Harness := preload("res://src/combat/pit_harness.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

const PARTS := ["forward_only", "nobody_steers", "turns_back", "each_ram", "he_answers", "waits_beside", "each_slam", "past", "wrong_first", "sign_in_time", "second_step", "slam_on_the_way", "led_round", "beside_the_plate", "one_mark", "single_slams", "safe_plate", "counts", "own_shares", "fresh_ramp", "stamped", "too_late", "marked_way", "way_out", "first_rocks", "last_seconds", "lens_in_cage"]
const FROM := 110.0
const ARRIVALS := [0.0, 55.0, -55.0]
const FIRST_PIECE := 60.0
const SIDES := [-88.0, -55.0, -27.5, 27.5, 55.0, 88.0]
const LOOKS := {0.25: 15.0, 0.5: 30.0}  # seconds between two looks, and the seconds the first ram may take
# The slowest ram that springs it is the one that is a ram everywhere in this fight.
const CAGE_RAMS := [[4.0, "hoist_cage_dull"], [7.0, "hoist_cage_dull"], [10.0, "hoist_cage_rung"], [14.0, "hoist_cage_rung"], [22.0, "hoist_cage_rung"], [34.0, "hoist_cage_rung"]]
const CAGE := ["hoist_cage_dull", "hoist_cage_rung"]
const OTHER := ["hoist_struck", "hoist_weak", "hoist_tap", "hoist_miss"]
# From when he has been jerked up, and until when it has to be seen, in seconds after the ram.
const SEEN := Vector2(0.15, 1.0)
const FREE_AT_LEAST := 0.6
# How fast a ball goes on from its ram to the ramp, and for how long the lit plate is ahead of it at least, up to this speed.
const ONWARD := [10.0, 17.0, 23.0, 30.0]
const READS := 1.5
const READS_UP_TO := 23.0
const BASKET_TALL := 3.6
# How fast somebody goes at the timbers who steers against their drift.
const RUN_UP := 20.0
# Half the height of his lamp's housing, and how far under the floor of his cage the top of him is.
const LAMP_HALF := 2.1
const HIVE_UNDER := 1.0
const MOVES := ["hoist_cage_hauled", "hoist_cage_down", "hoist_cage_stopped"]

# How many throws ended by the ball's touch, and how many alone.
var touched := {}


# Another machine that lies open far off.
class Other extends Node3D:
	signal arrived
	signal died
	var row := {"crew": "31"}
	var hp := 10.0
	var max_hp := 10.0
	func is_dead() -> bool: return false
	func is_weak() -> bool: return true
	func in_the_fight() -> bool: return true
	func break_off() -> void: pass


var heard: Array[String] = []


func _initialize() -> void:
	t = T.new((get_script() as Script).resource_path.get_file().get_basename())
	seed(1)
	StageLocks.active = false
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = true
	player = game.player
	player.source = Intent.Scripted.new()
	game.events.world_fact.connect(func(id: String, _at: Vector3) -> void: heard.append(id))
	game.flow.press_start()
	game.flow.choose_class(0)
	var asked := OS.get_cmdline_user_args()
	var rates := RATES.filter(func(hz: int) -> bool: return str(hz) in asked)
	var wanted := parts().filter(func(part: String) -> bool: return part in asked)
	var rate := Engine.physics_ticks_per_second
	for hz: int in RATES:
		if rates.is_empty() or hz in rates:
			Engine.physics_ticks_per_second = hz
			print("physics steps a second: %d" % Engine.physics_ticks_per_second)
			await _anew()
			if t.check("the stage begins with the cage outside", pit != null and pit.cage_first and pit.out.stage == CageOut.Stage.OUT):
				for part: String in parts():
					if wanted.is_empty() or part in wanted:
						await call("_" + part, hz)
	Engine.physics_ticks_per_second = rate
	quit(t.verdict())


func parts() -> Array:
	return PARTS


# The fight as the stage's row has it.
func _anew() -> void:
	await _again()
	if pit != null:
		pit.begin_with_cage(warden, true)
	player.source.hold = {}
	heard.clear()


func _cage() -> Vector3:
	return pit.rig.global_position + pit.rig.bearings[0] * pit.rig.CageYard.AT


# The ball so far from the cage, `deg` round from the way in, with the camera on the cage.
func _before(deg: float, far: float, speed: float) -> Vector3:
	var out: Vector3 = pit.rig.bearings[0].rotated(Vector3.UP, deg_to_rad(deg))
	var at: Vector3 = _cage() + out * far
	at.y = pit.rig.ground.height(at.x, at.z) + REST
	player.reset_to(at, -out * speed)
	game.camera.snap(-out)
	return -out


func _heard(ids: Array) -> int:
	return heard.filter(func(id: String) -> bool: return id in ids).size()


# How many skips the machine names as things to slam: the key in the world asks for these.
func _asked_to_slam() -> int:
	return warden.mount_driver.plate_targets(warden).filter(func(target): return target["what"] == "skip").size()


func _red() -> int:
	return get_nodes_in_group(Threat.GROUP).filter(func(mark) -> bool: return not mark.is_queued_for_deletion()).size()


# Only the forward key and the mouse. From the way in one look a second is enough. From the side the ball swings wide of the
# cage and has to be turned back, so there it depends on how often the player looks: a hand on a mouse looks all the time.
# Four looks a second and two have to do
# in good time. With one a second it may take longer, but the piece goes from every side within a minute.
func _forward_only(hz: int) -> void:
	var straight := await _ride(0.0, 1.0, FIRST_PIECE, true, hz)
	t.check("%s: the first piece goes within a minute" % straight["id"], straight["piece"] >= 0.0, "%.1f s" % straight["piece"])
	for every: float in LOOKS:
		for deg: float in SIDES:
			var ride := await _ride(deg, every, FIRST_PIECE, true, hz)
			t.check("%s: the first piece goes within a minute" % ride["id"], ride["piece"] >= 0.0, "%.1f s" % ride["piece"])
			t.check("%s: the first ram comes within %.0f s" % [ride["id"], LOOKS[every]],
				ride["ram"] >= 0.0 and ride["ram"] <= LOOKS[every], "%.1f s, nearest %.1f m" % [ride["ram"], ride["nearest"]])
	for deg: float in SIDES:
		var slow := await _ride(deg, 1.0, FIRST_PIECE, true, hz)
		t.check("%s: the first piece goes within a minute" % slow["id"], slow["piece"] >= 0.0, "%.1f s" % slow["piece"])


# One ride from rest, a look at the cage every so many seconds, until the ram or, `on`, until the first piece is gone.
func _ride(deg: float, every: float, limit: float, on: bool, hz: int, checked := true) -> Dictionary:
	await _anew()
	_before(deg, FROM, 0.0)
	player.source.hold = {"move": Vector2(0.0, 1.0)}
	var hp: float = game.run.hp
	var red := 0
	var named := -1.0
	var rammed := -1.0
	var piece := -1.0
	var nearest := INF
	var jobs := {}
	var slams_asked := 0
	for i in roundi(limit * hz):
		if i % maxi(1, roundi(every * hz)) == 0:
			game.camera.snap((_cage() - player.shown_position()).slide(Vector3.UP).normalized())
		await physics_frame
		var now := float(i) / hz
		nearest = minf(nearest, (_cage() - player.shown_position()).slide(Vector3.UP).length())
		red = maxi(red, _red())
		if named < 0.0 and game.flow.engaged():
			named = now
		if rammed < 0.0 and _heard(CAGE) > 0:
			rammed = now
		if warden.chunks_left() < 4:
			piece = now
		else:
			jobs[pit.job(warden)] = true
			slams_asked = maxi(slams_asked, _asked_to_slam())
		if piece >= 0.0 or (rammed >= 0.0 and not on):
			break
	var id := "forward alone from %.1f degrees, a look every %.2f s, at %d Hz" % [deg, every, hz]
	print("ARRIVAL %s%s: fight on at %.1f s, first ram %.1f s, first piece %.1f s, nearest %.1f m" % [
		id, "" if checked else " (no check)", named, rammed, piece, nearest])
	jobs.erase("")
	t.eq("%s: until the first piece is off the cage is the one job" % id, [jobs.keys(), slams_asked], [["ram_cage"], 0])
	if checked:
		if rammed >= 0.0:
			t.check("%s: the fight is on before the first ram" % id, named >= 0.0 and named < rammed - 1.0, "%.1f s, ram %.1f s" % [named, rammed])
		t.eq("%s: nothing red and no harm" % id, [red, game.run.hp >= hp], [0, true])
	return {"id": id, "ram": rammed, "piece": piece, "nearest": nearest}


# The same key with nobody at the mouse: a number to read, no check. A player who sees the cage to one side turns to it.
func _nobody_steers(hz: int) -> void:
	for deg: float in ARRIVALS:
		await _anew()
		_before(deg, FROM, 0.0)
		player.source.hold = {"move": Vector2(0.0, 1.0)}
		var nearest := INF
		for i in 15 * hz:
			await physics_frame
			nearest = minf(nearest, (_cage() - player.shown_position()).slide(Vector3.UP).length())
			if _heard(CAGE) > 0:
				break
		print("UNSTEERED from %.0f degrees at %d Hz: nearest %.1f m to the cage, rams %d" % [deg, hz, nearest, _heard(CAGE)])


# From the side, a rider who after the first ram steers back with the four keys, as a hand does it, against the way the ball
# still runs: whatever the first ram was worth, no rule may keep them from the piece for a minute.
func _turns_back(hz: int) -> void:
	for deg: float in [88.0, -88.0, 55.0, -55.0]:
		await _anew()
		_before(deg, FROM, 0.0)
		player.source.hold = {"move": Vector2(0.0, 1.0)}
		var came := 0.0
		var speed := 0.0
		var first := -1.0
		var second := -1.0
		for i in 60 * hz:
			if i % maxi(1, hz / 4) == 0:
				var way: Vector3 = (_cage() - player.shown_position()).slide(Vector3.UP).normalized()
				game.camera.snap(way)
				if first >= 0.0:
					var wants: Vector3 = way * 20.0 - player.planar_velocity()
					var keys := Vector2(wants.dot(way.cross(Vector3.UP)), wants.dot(way)).normalized()
					player.source.hold = {"move": Vector2(roundf(keys.x), roundf(keys.y)).normalized()}
			speed = player.planar_velocity().length()
			await physics_frame
			if first < 0.0 and _heard(CAGE) > 0:
				first = float(i) / hz
				came = speed
			if warden.chunks_left() < 4:
				second = float(i) / hz
				break
		print("BACK from %.0f degrees at %d Hz: the first ram at %.1f s came at %.1f m/s and was %s, the piece went %.1f s after it" % [
			deg, hz, first, came, heard.filter(func(id: String) -> bool: return id in CAGE).slice(0, 1), second - first if second >= 0.0 else -1.0])
		t.check("steered back from %.0f degrees the first piece goes within a minute, at %d Hz" % [deg, hz], second >= 0.0, "%.1f s" % second)


# Each at its own speed straight at the cage: what it is worth, what is heard, and that the ball rolls on as it came.
func _each_ram(hz: int) -> void:
	for row: Array in CAGE_RAMS:
		await _anew()
		pit.wake(warden)
		var way := _before(0.0, 12.0, row[0])
		var before := 0.0
		var least := INF
		var near := false
		for i in roundi(2.5 * hz + 12.0 / row[0] * hz):
			var speed: float = player.planar_velocity().dot(way)
			await physics_frame
			if near:
				least = minf(least, player.planar_velocity().dot(way) - before)
				before = player.planar_velocity().dot(way)
			elif _heard(CAGE) > 0:
				near = true
				before = player.planar_velocity().dot(way)
				least = before - speed
			if near and (player.shown_position() - _cage()).slide(Vector3.UP).length() > 12.0:
				break
		var id := "a ram at %.0f m/s at %d Hz" % [row[0], hz]
		t.eq("%s has one answer and no other beside it" % id, [heard.filter(func(fact: String) -> bool: return fact in CAGE), _heard(OTHER)], [[row[1]], 0])
		t.check("%s: no step takes speed from the ball" % id, near and least > -0.5, "%.2f m/s in the worst step" % least)
		t.eq("%s: the piece goes when it rings, not before" % id, warden.chunks_left(), 3 if row[1] == CAGE[1] else 4)
	await _anew()
	pit.wake(warden)
	var struck_at: Vector3 = warden.global_position
	var drawn: Vector3 = warden.look_node().global_position
	var up := 0.0
	var aside := 0.0
	var late := 0.0
	var body_off := 0.0
	for k in 2:
		_before(0.0, 12.0, 7.0)
		for i in roundi(4.0 * hz):
			await physics_frame
			if k == 0:
				var off: Vector3 = warden.look_node().global_position - drawn
				up = maxf(up, off.y)
				aside = maxf(aside, off.slide(Vector3.UP).length())
				late = off.length() if pit.out.since_ram > 2.5 else 0.0
				body_off = maxf(body_off, warden.global_position.distance_to(struck_at))
			if warden.chunks_left() < 4:
				break
	t.check("a soft ram jerks him up and sets him swinging, at %d Hz" % hz, up > 2.8 and aside > 2.4, "%.1f m up, %.1f m aside" % [up, aside])
	t.check("he has rung out soon, and what he can be struck on never moved, at %d Hz" % hz, late < 0.2 and body_off < 0.01, "%.2f m, body %.2f m" % [late, body_off])
	t.eq("two soft rams do what one ram does, at %d Hz" % hz, [heard.filter(func(fact: String) -> bool: return fact in CAGE), warden.chunks_left()], [CAGE, 3])
	# Straight on from a soft one, without first rolling off: a ram never has to wait for more than a blink.
	await _anew()
	pit.wake(warden)
	_before(0.0, 12.0, 7.0)
	for i in 4 * hz:
		await physics_frame
		if _heard(CAGE) > 0:
			break
	_before(0.0, 7.5, 0.0)
	for i in hz:
		await physics_frame
	_before(0.0, 7.5, 10.0)
	for i in 2 * hz:
		await physics_frame
	t.eq("a ram counts for a ball that never went far from the cage after a soft one, at %d Hz" % hz, [heard.filter(func(fact: String) -> bool: return fact in CAGE), warden.chunks_left()], [CAGE, 3])
	await _anew()
	pit.wake(warden)
	_before(0.0, 6.0, 14.0)
	for i in hz:
		await physics_frame
		if _heard(CAGE) > 0:
			break
	_before(180.0, 46.0, 0.0)
	var near_off := 0.0
	for i in 2 * hz:
		await physics_frame
		if i > 1:
			near_off = maxf(near_off, (warden.look_node().global_position - warden.global_position - drawn + struck_at).length())
	t.check("with a ball near enough to strike him he is drawn where he can be struck, at %d Hz" % hz, _heard(CAGE) > 0 and near_off < 0.5, "%.2f m" % near_off)
	for speed: float in [14.0, 22.0]:
		await _anew()
		_before(0.0, 100.0, speed)
		var named := -1
		var rammed := -1
		for i in roundi(12.0 * hz):
			await physics_frame
			named = i if named < 0 and game.flow.engaged() else named
			if _heard(CAGE) > 0:
				rammed = i
				break
		print("EARLY %.0f m/s at %d Hz: fight on %.1f s before the ram" % [speed, hz, float(rammed - named) / hz])
		t.check("rolling in at %.0f m/s at %d Hz his fight is on before the ram" % [speed, hz], named >= 0 and rammed - named > hz, "%d, %d" % [named, rammed])


# What he does about a ram has to be in the picture: for a second the struck cage is not between the lens and his lamp, and
# the lamp, after its glance at the ball, looks at the ramp. After a hard ram the cage goes up to him: he is free for less long.
func _he_answers(hz: int) -> void:
	for beside: float in [0.0, 3.0, -3.0]:
		for speed: float in [7.0, 14.0, 22.0]:
			await _anew()
			pit.wake(warden)
			var way := _before(0.0, 20.0, speed)
			player.reset_to(player.shown_position() + way.cross(Vector3.UP) * beside, way * speed)
			var hidden := 0
			var first := -1.0
			var up := INF
			var off_ramp := INF
			for i in 6 * hz:
				await physics_frame
				var since: float = pit.out.since_ram
				if since > SEEN.y + 1.0:
					if since < INF:
						break
					continue
				if since >= SEEN.x and since <= SEEN.y:
					up = minf(up, pit.rig.rider_shift().y)
					if _cage_between(game.camera.cam.global_position, pit.rig.eye_at()):
						hidden += 1
						first = since if first < 0.0 else first
				if pit.out.sees_ramp():
					off_ramp = minf(off_ramp, pit.rig.eye_off(pit.rig.plate_mark(0)))
			var id := "%.0f m/s, %.0f m beside, at %d Hz" % [speed, beside, hz]
			print("SEEN %s: the cage hides him in %d steps of the first second, first at %.2f s" % [id, hidden, first])
			t.check("nothing hides his answer for long enough, %s" % id, up < INF and (hidden == 0 or (speed >= CageOut.HARD and first >= FREE_AT_LEAST)),
				"%d steps, first at %.2f s" % [hidden, first])
			t.check("he stays up that long, %s" % id, up > 1.5 and up < INF, "%.1f m" % up)
			t.check("then his lamp looks at the ramp, %s" % id, off_ramp < 0.12, "%.2f rad off" % off_ramp)


# A ball that has rammed it from one side and then stands there, or where it came from: the cage swings away from it, never
# comes back onto it, and nothing moves the ball.
func _waits_beside(hz: int) -> void:
	for stands: Vector2 in [Vector2(0.0, 9.1), Vector2(9.1, 0.0), Vector2(-9.1, 0.0), Vector2(6.4, 6.5)]:
		await _anew()
		pit.wake(warden)
		var way := _before(0.0, 14.0, 7.0)
		var side := way.cross(Vector3.UP)
		player.reset_to(player.shown_position() + side * 3.0 * signf(stands.x), way * 7.0)
		for i in 2 * hz:
			await physics_frame
			if _heard(CAGE) > 0:
				break
		var at: Vector3 = _cage() + side * stands.x - way * stands.y
		at.y = pit.rig.ground.height(at.x, at.z) + REST
		player.reset_to(at, Vector3.ZERO)
		var onto := 0
		var nearest := INF
		for i in 9 * hz:
			await physics_frame
			var ball: Vector3 = player.shown_position()
			onto += int(pit.rig.in_cage_out(ball))
			nearest = minf(nearest, (pit.rig.cage.global_position - ball).slide(Vector3.UP).length())
		var id := "%.1f m beside and %.1f m before it, at %d Hz" % [stands.x, stands.y, hz]
		t.eq("a ball that waits %s never has it on it, and is one ram" % id, [onto, _heard(CAGE)], [0, 1])
		t.check("a ball that waits %s stays where it is" % id, player.shown_position().distance_to(at) < 1.0, "%.2f m, cage %.1f m off at the nearest" % [player.shown_position().distance_to(at), nearest])


# Whether the basket of the cage outside is on the line between two points.
func _cage_between(from: Vector3, to: Vector3) -> bool:
	var into: Transform3D = pit.rig.cage.global_transform.affine_inverse()
	var a := into * from
	var b := into * to
	for k in 400:
		var at := a.lerp(b, k / 800.0)
		if Vector2(at.x, at.z).length() < pit.rig.HATCH and at.y > -0.4 and at.y < BASKET_TALL:
			return true
	return false


# The same cage slammed from above with the slam's own key: on its roof, into its drum near the rim, and at rest beside it
# while the slam lands in it. Each is one hard ram, once in a pass.
func _each_slam(hz: int) -> void:
	for row: Array in [["on its roof", 0.0, 13.0], ["into its drum", 2.5, 5.0]]:
		await _anew()
		pit.wake(warden)
		var at: Vector3 = _cage() + pit.rig.bearings[0].cross(Vector3.UP) * row[1]
		at.y = pit.rig.ground.height(at.x, at.z) + row[2]
		player.reset_to(at, Vector3.ZERO)
		player.source.hold = {"brake_held": true}
		var slammed := false
		for i in 2 * hz:
			await physics_frame
			slammed = slammed or player.kit.slamming
		t.eq("a slam from above %s is one hard ram and takes the first piece, at %d Hz" % [row[0], hz],
			[slammed, heard.filter(func(fact: String) -> bool: return fact in CAGE + OTHER), warden.chunks_left()], [true, ["hoist_cage_rung"], 3])
	await _anew()
	pit.wake(warden)
	_before(0.0, 14.0, 0.0)
	for i in 2:
		game.events.slammed.emit(_cage() + Vector3.UP * (pit.rig.ground.height(_cage().x, _cage().z) + REST - _cage().y), 1.0, 1.0)
	await physics_frame
	t.eq("a slam that lands in it is one hard ram, told once, at %d Hz" % hz, [heard.filter(func(fact: String) -> bool: return fact in CAGE + OTHER), warden.chunks_left()], [["hoist_cage_rung"], 3])


# With no key, along the way in and by the cage: how far the air beside the way carries the ball aside.
func _past(hz: int) -> void:
	for beside: float in [0.0, 8.0, -8.0]:
		await _anew()
		var way := _before(0.0, 45.0, 17.0)
		var side := way.cross(Vector3.UP)
		player.reset_to(player.shown_position() + side * beside, way * 17.0)
		var from: Vector3 = player.shown_position()
		var aside := 0.0
		var lifted := 0.0
		for i in roundi(5.0 * hz):
			await physics_frame
			var off: float = (player.shown_position() - from).dot(side)
			aside = off if absf(off) > absf(aside) else aside
			lifted = maxf(lifted, player.shown_position().y - pit.rig.ground.height(player.shown_position().x, player.shown_position().z) - REST)
			if (player.shown_position() - _cage()).dot(way) > 0.0:
				break
		print("DRIFT %.0f m beside the way at %d Hz: %.2f m aside, %.2f m up" % [beside, hz, aside, lifted])
		t.check("with no key the ball comes to the cage's side where it was sent, %.0f m beside, at %d Hz" % [beside, hz], absf(aside) < 2.5, "%.2f m" % aside)


# Blows elsewhere in the first step: answered, and led to the cage.
func _wrong_first(hz: int) -> void:
	await _anew()
	pit.wake(warden)
	_before(0.0, 30.0, 0.0)
	for i in hz:
		await physics_frame
	t.check("the sign is a ram on the cage, the ramps' plates lie there unlit, and only the cage is bright, at %d Hz" % hz, pit.job(warden) == "ram_cage"
		and pit.where_sign(warden).get("head", "") == "ram" and pit.mark_on.at.distance_to(pit.rig.cage_mark(player.shown_position())) < 1.0
		and pit.rig.plates_shown() and pit.rig.cream_of(0) + pit.rig.cream_of(1) == 0.0 and pit.rig.cage_bright())
	t.check("the cables run from the ramps to him from the start, at %d Hz" % hz, pit.rig.harnessed())
	t.eq("nothing asks for a slam yet, at %d Hz" % hz, [_asked_to_slam(), pit.takes_slam(pit.rig.skip_mark(0)), pit.takes_slam(pit.rig.skip_mark(0), true)], [0, false, false])
	heard.clear()
	game.events.slammed.emit(pit.rig.skip_mark(0), 1.0, 1.0)
	await physics_frame
	t.eq("a slam on a ramp takes nothing and moves nothing yet, at %d Hz" % hz, [heard, warden.chunks_left(), pit.hoist.height], [["hoist_miss"], 4, 0.0])
	for i in hz:
		await physics_frame
	t.check("the sign is back at the cage a second later, at %d Hz" % hz, pit.mark_on.at.distance_to(pit.rig.cage_mark(player.shown_position())) < 1.0)


# The slam's sign and the lit plate are there in the step of the ram itself, and stay ahead of a ball that rolls on.
func _sign_in_time(hz: int) -> void:
	for speed: float in ONWARD:
		await _anew()
		pit.wake(warden)
		_before(0.0, 14.0, speed)
		player.source.hold = {"move": Vector2(0.0, 1.0)}
		var rammed := -1
		var lit := -1
		var dark := 0
		var plate := -1
		var out: Vector3 = pit.rig.bearings[0]
		for i in 8 * hz:
			await physics_frame
			rammed = i if rammed < 0 and _heard(CAGE) > 0 else rammed
			var shows: bool = pit.where_sign(warden).get("head", "") == "slam" and pit.rig.cream_of(0) >= 1.0 \
				and pit.mark_on.at.distance_to(pit.rig.plate_mark(0)) < 0.5 and pit.rig.harnessed() and _asked_to_slam() == 1
			lit = i if lit < 0 and shows else lit
			dark += int(lit >= 0 and not shows)
			if (player.shown_position() - pit.rig.global_position).dot(out) <= pit.rig.PLATE_AT:
				plate = i
				break
		var reads := float(plate - lit) / hz
		print("SIGN %.0f m/s at %d Hz: lit %d steps after the ram, for %.2f s before the ball is at the plate" % [speed, hz, lit - rammed, reads])
		t.check("the plate, its sign and the cables are there in the ram's own step, %.0f m/s at %d Hz" % [speed, hz], rammed >= 0 and lit >= 0 and lit <= rammed and dark == 0,
			"ram in step %d, lit in %d, out again for %d" % [rammed, lit, dark])
		t.check("and the ball has it ahead for long enough, %.0f m/s at %d Hz" % [speed, hz], plate > 0 and (reads >= READS or speed > READS_UP_TO), "%.2f s" % reads)


# He pulls it up, no ball reaches it there, and the slam brings it down.
func _second_step(hz: int) -> void:
	await _anew()
	pit.wake(warden)
	_before(0.0, 12.0, 22.0)
	var hauled := -1
	var home := -1
	var signless := 0
	for i in 8 * hz:
		await physics_frame
		if i == hz:
			_before(0.0, 60.0, 0.0)
		hauled = i if hauled < 0 and "hoist_cage_hauled" in heard else hauled
		if pit.out.on_its_way():
			signless += int(pit.where_sign(warden).get("head", "") != "slam" or _asked_to_slam() != 1)
		if pit.out.stage == CageOut.Stage.HOME:
			home = i
			break
	t.check("he pulls the cage up to him, at %d Hz" % hz, hauled > 0 and home > hauled, "%d, %d" % [hauled, home])
	t.eq("while it travels the slam's sign stands already, at %d Hz" % hz, signless, 0)
	await physics_frame
	var floor_up: float = pit.rig.cage.global_position.y - pit.rig.global_position.y
	t.check("it hangs out of reach, and he under it over the deck, at %d Hz" % hz, floor_up > 19.0
		and warden.global_position.y - pit.rig.global_position.y > 11.0, "%.1f m, he %.1f m" % [floor_up, warden.global_position.y - pit.rig.global_position.y])
	t.eq("its start and its rest are told once each, at %d Hz" % hz, heard.filter(func(id: String) -> bool: return id in MOVES), ["hoist_cage_hauled", "hoist_cage_stopped"])
	pit.lesson.end()
	heard.clear()
	for from: Array in [[_cage() - pit.rig.global_position + Vector3(0.0, 0.0, -14.0), Vector3(0.0, 0.0, 30.0)], [Vector3(-31.0, 0.0, 0.0), Vector3(30.0, 0.0, 0.0)]]:
		var at: Vector3 = pit.rig.global_position + from[0]
		await _roll(Vector2(at.x, at.z), Vector2(from[1].x, from[1].z), 1.2)
	t.eq("no ball reaches it there, at %d Hz" % hz, [_heard(CAGE), warden.chunks_left(), pit.hoist.is_open()], [0, 3, false])
	_before(0.0, 20.0, 0.0)
	for i in 3 * hz:
		await physics_frame
	t.check("the sign is the slam on a ramp now, and the ramp has its plate, at %d Hz" % hz, pit.where_sign(warden).get("head", "") == "slam"
		and pit.job(warden) == "slam_skip" and pit.rig.plates_shown() and not pit.rig.cage_bright())
	t.eq("and the slam key may ask for that ramp, at %d Hz" % hz, [_asked_to_slam(), pit.takes_slam(pit.rig.skip_mark(pit.mark_on.held))], [1, true])
	var held: int = pit.mark_on.held
	var cable: Dictionary = pit.rig.cable(held, 0)
	t.check("cables run from that ramp's plate to him, at rest, at %d Hz" % hz, pit.rig.harnessed() and cable["leap"] == 0.0
		and cable["from"].distance_to(pit.rig.plate_mark(held)) < 10.0 and cable["to"].distance_to(warden.look_node().global_position) < 9.0, str(cable))
	t.check("his lids stand open, at %d Hz" % hz, pit.rig.lids_apart() > 2.0, "%.2f m" % pit.rig.lids_apart())
	# By script, not by name: the fight is begun anew here, and the harness before this one still holds the name when it is built.
	var harnesses: Array = pit.rig.get_children().filter(func(node: Node) -> bool: return node.get_script() == Harness)
	t.eq("nothing of the cables is solid, at %d Hz" % hz, harnesses.map(func(node: Node) -> int: return node.find_children("*", "CollisionObject3D", true, false).size()), [0])
	t.check("his own bars are plain steel while he hangs up there, at %d Hz" % hz, not pit.rig.hive_bright())
	heard.clear()
	game.events.slammed.emit(pit.rig.skip_mark(held), 1.0, 1.0)
	var opened := false
	var leapt := 0.0
	var lids := INF
	for i in 4 * hz:
		await physics_frame
		leapt = maxf(leapt, absf(pit.rig.cable(held, 0)["leap"]))
		lids = minf(lids, pit.rig.lids_apart())
		if pit.hoist.is_open():
			opened = true
			break
	await physics_frame
	t.check("the slam makes the cable leap and him wince, at %d Hz" % hz, leapt > 0.8 and lids < 0.8, "%.2f m, lids %.2f m apart" % [leapt, lids])
	t.check("one slam brings both down and he lies open on the deck, at %d Hz" % hz, opened and warden.staggered()
		and absf(warden.global_position.y - warden.HALF_HEIGHT - pit.rig.global_position.y) < 0.3, "%.1f m" % (warden.global_position.y - pit.rig.global_position.y))
	t.check("his bars are in the colour of a thing to hit, and his lamp is clear over all of him, at %d Hz" % hz, pit.rig.hive_bright()
		and pit.rig.eye_at().y - LAMP_HALF >= pit.rig.cage.global_position.y - HIVE_UNDER, "lamp %.1f m, cage %.1f m up" % [pit.rig.eye_at().y, pit.rig.cage.global_position.y])
	t.eq("the way down is told once, and its end, at %d Hz" % hz, heard.filter(func(id: String) -> bool: return id in MOVES), ["hoist_cage_down", "hoist_cage_stopped"])
	for i in 16 * hz:
		await physics_frame
	t.eq("left alone it goes up again, and each start has its rest, at %d Hz" % hz, heard.filter(func(id: String) -> bool: return id in MOVES),
		["hoist_cage_down", "hoist_cage_stopped", "hoist_cage_hauled", "hoist_cage_stopped"])
	heard.clear()
	game.events.slammed.emit(pit.rig.skip_mark(pit.mark_on.held), 1.0, 1.0)
	for i in hz / 4:
		await physics_frame
	warden.queue_free()
	await physics_frame
	await physics_frame
	t.eq("a way broken off is told as ended, at %d Hz" % hz, heard.filter(func(id: String) -> bool: return id in MOVES), ["hoist_cage_down", "hoist_cage_stopped"])


# A fast ball can be on a ramp before the cage is home. Its slam counts at once: what is left of the way goes in a blink and
# he drops as he does later. Every start still has its rest.
func _slam_on_the_way(hz: int) -> void:
	for after: float in [0.2, 1.5]:
		await _anew()
		pit.wake(warden)
		_before(0.0, 12.0, 22.0)
		for i in 4 * hz:
			await physics_frame
			if pit.out.on_its_way() and pit.out.since_ram >= after:
				break
		var travels: bool = pit.out.on_its_way()
		_before(0.0, 60.0, 0.0)
		game.events.slammed.emit(pit.rig.skip_mark(0), 1.0, 1.0)
		var home := -1.0
		var opened := -1.0
		for i in 20 * hz:
			await physics_frame
			home = float(i + 1) / hz if home < 0.0 and pit.out.stage == CageOut.Stage.HOME else home
			opened = float(i + 1) / hz if opened < 0.0 and pit.hoist.is_open() else opened
		var told := heard.filter(func(id: String) -> bool: return id in MOVES)
		var paired := range(told.size()).all(func(i: int) -> bool: return (told[i] == "hoist_cage_stopped") == (i % 2 == 1))
		var id := "a slam %.1f s after the ram, while the cage still travels, at %d Hz" % [after, hz]
		t.check("%s: the cage is home at once and he drops without a wait" % id, travels and home > 0.0 and home <= 0.35 and opened > 0.0 and opened <= 1.5, "home after %.2f s, open after %.2f s" % [home, opened])
		t.check("%s: each start has its rest" % id, paired and told.size() >= 4 and told.size() % 2 == 0, str(told))


# His cage is up and the slam is next, with the lesson out of the way.
func _to_the_slam() -> void:
	await _anew()
	pit.wake(warden)
	_before(0.0, 12.0, 22.0)
	for i in 8 * Engine.physics_ticks_per_second:
		await physics_frame
		if pit.out.stage == CageOut.Stage.HOME:
			break
	pit.lesson.end()
	heard.clear()


# So far out along the first ramp, so far beside its middle, on whatever is there.
func _by_ramp(r: float, off: float, up := REST) -> Vector3:
	var out: Vector3 = pit.rig.bearings[0]
	var at: Vector3 = pit.rig.global_position + out * r + out.cross(Vector3.UP) * off
	at.y = pit.rig.ground.height(at.x, at.z) + up
	return at


# From behind its crest a ramp shows no plate. The sign there leads round beside it, asks for no slam, and is the slam's
# own, over the plate, for a ball that has followed it.
func _led_round(hz: int) -> void:
	await _to_the_slam()
	for from: Vector2 in [Vector2(12.0, -14.0), Vector2(-18.0, 10.0), Vector2(34.0, -30.0), Vector2(30.0, 34.0)]:
		pit.mark_on.start_at(0)
		player.source.hold = {}
		player.reset_to(_by_ramp(from.x, from.y), Vector3.ZERO)
		for i in hz:
			await physics_frame
		var id := "from %.0f m out and %.0f m beside, at %d Hz" % [from.x, from.y, hz]
		var head: String = pit.where_sign(warden).get("head", "")
		t.eq("%s the sign leads round on the ball's own side and asks for no slam" % id, [head, _asked_to_slam()], ["round_left" if from.y > 0.0 else "round_right", 0])
		player.source.hold = {"move": Vector2(0.0, 1.0)}
		var there := -1.0
		for i in 12 * hz:
			if i % maxi(1, hz / 4) == 0:
				game.camera.snap((pit.mark_on.at - player.shown_position()).slide(Vector3.UP).normalized())
			await physics_frame
			if pit.where_sign(warden).get("head", "") == "slam":
				there = float(i) / hz
				break
		var held: int = pit.mark_on.held
		var r: float = (player.shown_position() - pit.rig.global_position).dot(pit.rig.bearings[held])
		t.check("%s: who follows it has the plate in front of them soon" % id, there >= 0.0 and r > pit.rig.PLATE_AT, "%.1f s, %.0f m out" % [there, r])


# A slam with its own key on the heap beside the plate takes nothing, and says so there: ore breaks loose, one sound of a
# miss, and the sign comes from that spot back to the plate.
func _beside_the_plate(hz: int) -> void:
	for place: Vector2 in [Vector2(54.0, 14.0), Vector2(54.0, -14.0), Vector2(66.0, 0.0)]:
		await _to_the_slam()
		player.reset_to(_by_ramp(place.x, place.y, 12.0), Vector3.ZERO)
		# Being put there stops the ball in one step, which the ramp takes for a ram.
		await physics_frame
		await physics_frame
		heard.clear()
		player.source.hold = {"brake_held": true}
		var stones: int = pit.rig.pieces_flying()
		var loose := 0
		var nearest := INF
		for i in 2 * hz:
			await physics_frame
			loose = maxi(loose, pit.rig.pieces_flying() - stones)
			if "hoist_miss" in heard:
				nearest = minf(nearest, pit.mark_on.at.distance_to(player.shown_position()))
		var id := "a slam %.0f m out and %.0f m beside the middle, at %d Hz" % [place.x, place.y, hz]
		t.eq("%s is a miss, told once, and takes nothing" % id, [heard.count("hoist_miss"), _heard(["hoist_struck", "hoist_weak"]), warden.chunks_left(), pit.hoist.is_open()], [1, 0, 3, false])
		t.check("%s: ore breaks loose there and the sign starts from there" % id, loose >= 9 and nearest < 8.0, "%d pieces, sign %.1f m off" % [loose, nearest])


# While the sign of the ram or the slam is up nothing else marks him: no hook takes him or shows that it would, and no key
# stands on him, from any side and also when his cage is half way down. The moment he is the thing to hit, both do.
func _one_mark(hz: int) -> void:
	await _anew()
	pit.wake(warden)
	var asked := await _marks_on_him()
	t.eq("while the cage is to be rammed nothing marks him, at %d Hz" % hz, asked, {"hook": 0, "key": 0, "ring": 0})
	await _to_the_slam()
	t.eq("while a ramp is to be slammed nothing marks him, at %d Hz" % hz, await _marks_on_him(), {"hook": 0, "key": 0, "ring": 0})
	warden.lose_piece()
	await physics_frame
	t.eq("nor half way down with two pieces left, at %d Hz" % hz, await _marks_on_him(0.8), {"hook": 0, "key": 0, "ring": 0})
	pit.hoist.strike(0, 0.0, 1.0, false, 30.0)
	for i in 4 * hz:
		await physics_frame
		if pit.hoist.is_open():
			break
	var open := await _marks_on_him()
	t.check("the open one takes the hook, at %d Hz" % hz, pit.hoist.is_open() and open["hook"] > 0 and open["key"] > 0, str(open))


# How often a mark stands on him, seen from four sides between the legs of his tower, near and far. `down`: how far his cage is held down meanwhile.
func _marks_on_him(down := -1.0) -> Dictionary:
	var marks := {"hook": 0, "key": 0, "ring": 0}
	for deg: float in [160.0, 200.0, 250.0, 290.0]:
		for far: float in [22.0, 45.0]:
			var out: Vector3 = pit.rig.bearings[0].rotated(Vector3.UP, deg_to_rad(deg))
			var at: Vector3 = pit.rig.global_position + out * far
			at.y = pit.rig.ground.height(at.x, at.z) + REST
			for i in 6:
				if down >= 0.0:
					pit.hoist.height = pit.Hoist.LEVEL * down
				player.reset_to(at, Vector3.ZERO)
				if i == 0:
					game.camera.snap(-out)
				await physics_frame
			var eye: Vector3 = game.camera.cam.global_position
			var aim: Dictionary = game.aim_along(eye, eye.direction_to(warden.global_position))
			marks["hook"] += int(aim.get("body") == warden or aim.get("beyond", {}).get("body") == warden)
			marks["key"] += int(game.hud.key_glyphs.far_machine(9.0).distance_to(warden.global_position) < 1.0)
			marks["ring"] += int(warden.posture() > 0.0 and not warden.staggered())
	return marks


# With two pieces left it takes two good slams, and each keeps what it has won however long the way round to the next one
# takes, also where his small ones sit on the skip. The plate counts them by closing its ring, and the sign goes when he is down.
func _single_slams(hz: int) -> void:
	for wait: float in [12.0, 25.0]:
		for guarded: bool in [false, true]:
			await _to_the_slam()
			warden.lose_piece()
			player.source.hold = {}
			for i in roundi((1.0 if guarded else 0.2) * hz):
				await physics_frame
			var id := "a slam every %.0f s%s, at %d Hz" % [wait, ", crews on both skips" if guarded else "", hz]
			var stood := [pit.hoist.ride()]
			var closed := []
			var slams := 0
			while slams < 6 and not pit.hoist.is_open():
				var i: int = maxi(0, pit.mark_on.held)
				if not guarded:
					for perch in pit.perches:
						if perch != null:
							perch.leave()
				player.reset_to(_by_ramp(100.0, 0.0), Vector3.ZERO)
				game.events.slammed.emit(pit.rig.plate_mark(i) - Vector3.UP * pit.rig.TIP_UP, 1.0, 1.0)
				slams += 1
				var went := 0.0
				for k in roundi(wait * hz):
					await physics_frame
					went += 1.0 / hz
					if pit.hoist.is_open():
						break
				stood.append(pit.hoist.ride())
				closed.append(pit.rig.shares_closed(i) if pit.rig.has_method("shares_closed") else -1)
			print("SLAMS %s: %d slams, open %s, he stood at %s m, plate %s" % [id, slams, pit.hoist.is_open(), stood, closed])
			t.eq("%s: two slams open him and the plate has counted them" % id, [slams, pit.hoist.is_open(), closed], [2, true, [1, 2]])
			t.eq("%s: and then no sign asks for another" % id, [pit.where_sign(warden), _asked_to_slam()], [{}, 0])


# A ball that stands on the plate or rolls up to it for half a minute, with rocks and crews about: nothing red ever touches the
# plate from the ram on, nor for two seconds after a slam. Rocks do come down beside the ramp.
func _safe_plate(hz: int) -> void:
	for left: int in [3, 2]:
		await _to_the_slam()
		if left == 2:
			warden.lose_piece()
		else:
			# The first slam opens him. It is about the time after he has gone up again.
			game.events.slammed.emit(pit.rig.plate_mark(0) - Vector3.UP * pit.rig.TIP_UP, 1.0, 1.0)
			for i in 25 * hz:
				await physics_frame
				if i > hz and pit.where_sign(warden).get("head") == "slam":
					break
		player.source.hold = {}
		var on := {}
		var rocks: int = pit.ore.landed
		var harms := []
		var note := func(_amount: float, _source: String) -> void:
			harms.append(roundf(warden.target.ball_position().distance_to(pit.rig.plate_mark(0))))
		game.events.player_hit.connect(note)
		var slammed := -1
		for i in 30 * hz:
			if i % (6 * hz) == 0:
				player.reset_to(_by_ramp(52.5, 0.0), Vector3.ZERO)
			if i == 27 * hz:
				game.events.slammed.emit(pit.rig.plate_mark(0) - Vector3.UP * pit.rig.TIP_UP, 1.0, 1.0)
				slammed = i
			await physics_frame
			if slammed >= 0 and i - slammed > 2 * hz:
				break
			for k in pit.rig.bearings.size():
				var plate: Vector3 = pit.rig.plate_mark(k)
				for mark in get_nodes_in_group(Threat.GROUP):
					if not mark.is_queued_for_deletion() and mark.has_method("gap_to") and mark.gap_to(plate) < 4.0:
						on[mark.name.rstrip("0123456789@")] = "%.1f m from the middle" % mark.gap_to(plate)
		var id := "with %d pieces left, at %d Hz" % [left, hz]
		game.events.player_hit.disconnect(note)
		print("PLATE %s: %d rocks came down, red on a plate %s, harm so far from it %s" % [id, pit.ore.landed - rocks, on, harms])
		t.eq("nothing red on a plate %s, and no harm there" % id, [on, harms.any(func(m: float) -> bool: return m < 12.0)], [{}, false])
		t.check("rocks still come down beside the ramps %s" % id, pit.ore.landed - rocks >= 3, "%d" % (pit.ore.landed - rocks))


# A blow that is won shows at the sign it was struck at, in that same moment: a mark fills, the sign jumps once, the cage
# jolts and it is heard. The slam that opens him is read there before the sign goes over to him.
func _counts(hz: int) -> void:
	await _to_the_slam()
	warden.lose_piece()
	for i in 4 * hz:
		player.reset_to(_by_ramp(52.5, 0.0), Vector3.ZERO)
		await physics_frame
	for won in [1, 2]:
		var id := "slam %d of 2, at %d Hz" % [won, hz]
		var before: Dictionary = pit.where_sign(warden)
		var stood: Vector3 = pit.where_now(warden)
		heard.clear()
		game.events.slammed.emit(pit.rig.plate_mark(0) - Vector3.UP * pit.rig.TIP_UP, 1.0, 1.0)
		await physics_frame
		await physics_frame
		var after: Dictionary = pit.where_sign(warden)
		t.eq("a mark fills with it, %s" % id, [before.get("marks"), after.get("marks")], [Vector2i(won - 1, 2), Vector2i(won, 2)])
		t.check("it is heard and the cage jolts, %s" % id, _heard(["hoist_struck"]) == 1 and pit.rig.cage_shake().length() > 0.0, "%d heard" % _heard(["hoist_struck"]))
		var jumps := 0
		var most := 0.0
		var was: float = after.get("swell", 0.0)
		for i in roundi(0.5 * hz):
			await physics_frame
			var sign: Dictionary = pit.where_sign(warden)
			var at = pit.where_now(warden)
			if at == null or at.distance_to(stood) > 0.5 or sign.get("marks") != Vector2i(won, 2):
				most = -INF
			var now: float = sign.get("swell", 0.0)
			jumps += int(now > float(before["swell"]) * 1.4 and was <= float(before["swell"]) * 1.4)
			most = maxf(most, now) if most > -INF else most
			was = now
		t.check("the sign jumps once and stays there to be read, %s" % id, jumps == 1 and most > float(before["swell"]) * 1.4 and is_equal_approx(was, before["swell"]), "%d jumps, up to %.2f from %.2f, then %.2f" % [jumps, most, before["swell"], was])
		for i in 2 * hz:
			await physics_frame
	t.check("then nothing is left standing there, at %d Hz" % hz, pit.where_now(warden) == null and pit.mark_on.at.distance_to(warden.strike_point_at()) < 1.0, str(pit.where_now(warden)))
	await _to_the_timbers()
	await _strike_timbers(pit.rig.bearings[0].cross(Vector3.UP), 9.0, 6.0)
	await physics_frame
	t.eq("the sign at the timbers says how many are gone, at %d Hz" % hz, [pit.where_sign(warden).get("marks"), pit.rig.timbers_left()], [Vector2i(1, 3), 2])


# A slam soon after a piece is the first of the next two, however deep he still hangs, and with no slam at all the sign and
# the plate count none.
func _own_shares(hz: int) -> void:
	for after: float in [-1.0, 0.5, 1.0, 1.4, 1.8]:
		await _to_the_slam()
		player.reset_to(_by_ramp(52.5, 0.0), Vector3.ZERO)
		_slam_plate()
		for i in 3 * hz:
			await physics_frame
			if pit.hoist.is_open():
				break
		var id := "%.1f s after the piece, at %d Hz" % [after, hz] if after > 0.0 else "no slam after the piece, at %d Hz" % hz
		if not t.check("he is open to be struck, %s" % id, pit.hoist.is_open()):
			continue
		warden.lose_piece()
		var most := 0
		var shown := 0
		for i in roundi((after if after > 0.0 else 4.0) * hz):
			await physics_frame
			most = maxi(most, maxi(pit.hoist.shares_done(), int(pit.where_sign(warden).get("marks", Vector2i.ZERO).x)))
			shown = maxi(shown, pit.rig.shares_closed(0))
		t.eq("nothing is counted that nobody made, %s" % id, [most, shown], [0, 0])
		if after < 0.0:
			continue
		_slam_plate()
		var opened := false
		for i in 3 * hz:
			await physics_frame
			opened = opened or pit.hoist.is_open()
		t.eq("one slam is one of two, %s" % id, [opened, pit.hoist.shares_done()], [false, 1])
		_slam_plate()
		for i in 3 * hz:
			await physics_frame
			opened = opened or pit.hoist.is_open()
		t.check("and the second brings him down, %s" % id, opened)


func _slam_plate(i := 0) -> void:
	game.events.slammed.emit(pit.rig.plate_mark(i) - Vector3.UP * pit.rig.TIP_UP, 1.0, 1.0)


# Wherever on the ramp a slam that counts lands, its plate springs, goes down and stays bright, and he drops far enough to be
# seen, stops hard and is never drawn far off his place. One that misses moves neither.
func _stamped(hz: int) -> void:
	await _to_the_slam()
	warden.lose_piece()
	for i in 4 * hz:
		player.reset_to(_by_ramp(52.5, 0.0), Vector3.ZERO)
		await physics_frame
	for row: Array in [["beside the ramp", 52.5, 34.0, false], ["on the bare tiles beside the plate", 36.0, 4.0, true], ["on the plate", 52.5, 0.0, true]]:
		var id := "%s, at %d Hz" % [row[0], hz]
		var at := _by_ramp(row[1], row[2], 0.0)
		var hung: float = warden.global_position.y
		var won: int = pit.hoist.shares_done()
		game.events.slammed.emit(at, 1.0, 1.0)
		var top := 0.0
		var down := -1.0
		var dull := 0
		var dips := 0.0
		for i in roundi(1.7 * hz):
			await physics_frame
			var up: float = pit.rig.plate_up(0)
			top = maxf(top, up)
			if down < 0.0 and top > 0.3 and up <= 0.0:
				down = i / float(hz)
			dull += int(i > 1 and i < 0.6 * hz and pit.rig.cream_of(0) < 1.2)
			dips = maxf(dips, -pit.rig.rider_shift().y)
		var drop: float = hung - warden.global_position.y
		print("STAMP %s: plate up to %.2f m and down after %.2f s, dull %d steps, he dropped %.1f m and dipped %.2f m" % [id, top, down, dull, drop, dips])
		if row[3]:
			t.check("a slam that counts stamps its plate, %s" % id, pit.hoist.shares_done() == won + 1 and top > 0.6 and down > 0.0 and down < 0.4 and dull == 0, "%.2f m, down after %.2f s, dull %d steps, %d won" % [top, down, dull, pit.hoist.shares_done() - won])
			t.check("and he drops, stops hard and stays near his place, %s" % id, drop > 4.0 and dips > 0.25 and dips <= 0.451, "%.1f m, dip %.2f m" % [drop, dips])
		else:
			t.check("one that misses stamps nothing, %s" % id, top == 0.0 and drop < 0.1 and pit.hoist.shares_done() == won, "%.2f m, %.1f m" % [top, drop])


# When the piece won on one ramp goes, the sign stands at the other one at once and does not leave it, wherever the ball
# is and goes. Who slams on the used one all the same is counted, and stays there.
func _fresh_ramp(hz: int) -> void:
	for used in 2:
		await _to_the_slam()
		player.reset_to(pit.rig.crest_mark(used) + Vector3.UP * REST, Vector3.ZERO)
		_slam_plate(used)
		for i in 3 * hz:
			await physics_frame
			if pit.hoist.is_open():
				break
		var out: Vector3 = pit.rig.bearings[used]
		var id := "ramp %d used, at %d Hz" % [used, hz]
		warden.lose_piece()
		var first := -1.0
		var wrong := 0
		for i in 4 * hz:
			# Past the used one, slower and slower, and back towards it, as a ball rolls that has just struck him.
			var since := i / float(hz)
			player.reset_to(pit.rig.global_position + out * (20.0 + 20.0 * since - 5.0 * since * since) + Vector3.UP * 12.0, out * (20.0 - 10.0 * since))
			await physics_frame
			var place = pit.where_now(warden)
			if place == null or not place.is_finite():
				continue
			first = i / float(hz) if first < 0.0 else first
			wrong += int(pit.mark_on.held == used or place.distance_to(pit.rig.crest_mark(used)) < place.distance_to(pit.rig.crest_mark(1 - used)))
		t.check("the sign stands at the fresh ramp at once and stays, %s" % id, first >= 0.0 and first < 0.3 and wrong == 0, "after %.2f s, %d steps at the used one" % [first, wrong])
		_slam_plate(used)
		for i in 2 * hz:
			await physics_frame
		t.eq("a slam on the used one counts, and its next is asked for there, %s" % id, [pit.hoist.shares_done(), pit.mark_on.held], [1, used])


# Somebody who has rammed the cage and is still looking for the way to the ramp is threatened soon: the first rock has its red
# mark within some seconds, for as long as ever, never on a ramp, and a ball that rolls on is not hit.
func _first_rocks(hz: int) -> void:
	await _anew()
	_before(0.0, 12.0, 24.0)
	for i in 2 * hz:
		await physics_frame
		if warden.chunks_left() < 4:
			break
	var hp: float = game.run.hp
	var first := -1.0
	var shown := {}
	var on_ramp := 0
	player.source.hold = {"move": Vector2(0.0, 1.0)}
	for i in 24 * hz:
		# Round and round the pit's floor, off the ramps.
		var way: Vector3 = (player.shown_position() - pit.rig.global_position).slide(Vector3.UP)
		var onward := way.normalized().cross(Vector3.UP) + way.normalized() * clampf((62.0 - way.length()) / 10.0, -1.0, 1.0)
		if i % maxi(1, hz / 10) == 0:
			game.camera.snap(onward.normalized())
		await physics_frame
		for fall: Dictionary in pit.ore.falls:
			first = float(i) / hz if first < 0.0 else first
			if not shown.has(fall["at"]):
				shown[fall["at"]] = fall["warn"]
				on_ramp += int(pit.rig.beside_ramps(fall["at"], pit.OreFall.RADIUS) != fall["at"])
	player.source.hold = {}
	print("ROCKS first mark %.1f s after the ram, %d marks in 24 s, at %d Hz" % [first, shown.size(), hz])
	t.check("the first rock is marked 6 to 14 s after the ram on the cage, at %d Hz" % hz, first >= 6.0 and first <= 14.0, "%.1f s" % first)
	t.check("every one is marked a second or more before it lands, at %d Hz" % hz, not shown.is_empty() and shown.values().min() >= pit.OreFall.WARN, str(shown.values().min()))
	t.eq("none is over a ramp and none hits a ball that rolls on, at %d Hz" % hz, [pit.hoist.shares_done(), on_ramp, game.run.hp >= hp], [0, 0, true])


# He says himself that his time runs out: for the last two seconds he jerks at his rope and his bars pale in the same beat, with
# one creak. Before that he hangs still in his full colour.
func _last_seconds(hz: int) -> void:
	await _to_the_slam()
	_slam_plate()
	var still := 0.0
	var pale := 1.0
	var jerks := 0
	var highest := 0.0
	var palest := 1.0
	var was_up := false
	var opened := false
	var creaks := 0
	for i in 16 * hz:
		player.reset_to(_by_ramp(100.0, 40.0), Vector3.ZERO)
		await physics_frame
		if not pit.hoist.is_open():
			if opened:
				break
			continue
		if not opened:
			heard.clear()
		opened = true
		var up: float = pit.rig.cage.position.y - pit.hoist.ride()
		var paint: Color = pit.rig.hive().material_override.albedo_color
		var colour: float = inverse_lerp(pit.Rig.Look.WORN_STEEL.r, pit.Rig.Look.TO_STRIKE.r, paint.r)
		if pit.hoist.open_left > pit.Rig.LAST_SECONDS + 0.1:
			still = maxf(still, up) if pit.hoist.open_left < 5.0 else still
			pale = minf(pale, colour) if pit.hoist.open_left < 5.0 else pale
		elif pit.hoist.open_left < pit.Rig.LAST_SECONDS:
			highest = maxf(highest, up)
			palest = minf(palest, colour)
			jerks += int(up > 0.3 and not was_up)
			was_up = up > 0.3 or (was_up and up > 0.1)
			creaks = _heard([pit.OreFall.CREAK])
	print("LAST at %d Hz: before %.2f m, colour %.2f; in the end %d jerks up to %.2f m, colour down to %.2f, %d creaks" % [hz, still, pale, jerks, highest, palest, creaks])
	t.check("he opened for it, at %d Hz" % hz, opened)
	t.check("before his last seconds he hangs still in full colour, at %d Hz" % hz, still < 0.02 and pale > 0.98, "%.2f m, %.2f" % [still, pale])
	t.check("in them he jerks up four times or more, no further than half a metre, at %d Hz" % hz, jerks >= 4 and highest <= 0.45, "%d, %.2f m" % [jerks, highest])
	t.check("and his bars pale with it, at %d Hz" % hz, palest < 0.4, "%.2f" % palest)
	t.check("the rope creaks, at %d Hz" % hz, creaks >= 1, str(creaks))


# With the lens inside his cage nothing of it is drawn round the lens. From outside all of it is whole.
func _lens_in_cage(hz: int) -> void:
	await _to_the_slam()
	var eye := Camera3D.new()
	root.add_child(eye)
	eye.make_current()
	for row: Array in [[Vector3(0.0, -4.0, 0.0), true], [Vector3(2.0, 3.0, 1.0), true], [Vector3(12.0, -4.0, 0.0), false], [Vector3(0.0, -4.0, -14.0), false]]:
		for i in 4:
			eye.global_position = pit.rig.cage.global_position + row[0]
			await process_frame
		var gone: Array = pit.rig.cage_paints().map(func(paint: StandardMaterial3D) -> float: return paint.distance_fade_min_distance)
		t.check("the lens %s of his cage's floor has %s, at %d Hz" % [row[0], "nothing of it round it" if row[1] else "all of it whole", hz],
			gone.size() >= 4 and (gone.min() > 7.0 if row[1] else gone.max() < 3.0), str(gone))
	eye.free()


# A timber that is struck away goes in short logs. Whole it would stand in the ground like a post while it sinks.
func _logs(hz: int) -> void:
	await _to_the_timbers()
	pit.hoist.chips = pit.Hoist.PROP_CHIPS - 1
	var before: Array = pit.rig.loose_pieces()
	await _strike_timbers(pit.rig.bearings[0].rotated(Vector3.UP, deg_to_rad(270.0)), 11.0, 20.0)
	var longest := 0.0
	var seen := 0
	for i in 3 * hz:
		for node in pit.rig.loose_pieces():
			if not node is MeshInstance3D or node.mesh == null or node in before:
				continue
			var size: Vector3 = node.mesh.get_aabb().size
			if size.y < 3.0 or size.x > 2.5:
				continue
			seen += 1
			longest = maxf(longest, size.y)
		await physics_frame
	t.check("the timbers fly as short logs, at %d Hz" % hz, seen > 0 and longest < 7.0, "%.1f m, %d seen" % [longest, seen])


# However hard the ball comes, one ram takes one timber, the one it met, and the sign stands over those that are left.
func _one_ram_one(hz: int) -> void:
	for speed: float in [8.0, 22.0, 45.0]:
		await _to_the_timbers()
		for blow in pit.Hoist.PROP_CHIPS:
			var out: Vector3 = pit.rig.bearings[0].rotated(Vector3.UP, deg_to_rad([270.0, 180.0, 97.0][blow]))
			var stood: Array = _standing()
			await _strike_timbers(out, 11.0, speed)
			var id := "ram %d at %.0f m/s, at %d Hz" % [blow + 1, speed, hz]
			t.eq("one ram takes one timber, %s" % id, [pit.hoist.chips, pit.rig.timbers_left()], [blow + 1, pit.Hoist.PROP_CHIPS - blow - 1])
			if pit.rig.timbers_left() == 0:
				break
			var left: Array = _standing()
			var gone: Array = stood.filter(func(k: int) -> bool: return not k in left)
			var toward := func(k: int) -> float: return pit.rig.prop_offset(k).dot(out)
			t.check("it is the one the ball met, %s" % id, gone.size() == 1 and left.all(func(k: int) -> bool: return toward.call(gone[0]) >= toward.call(k) - 0.1), "%s went, %s stand" % [gone, left])
			if left.size() == 1:
				# The ball waits in the open, so the sign has nothing to lead round.
				for i in hz:
					player.reset_to(_by_ramp(-24.0, 0.0), Vector3.ZERO)
					await physics_frame
				var sign_at = pit.where_now(warden)
				var timber: Vector3 = pit.rig.global_position + pit.rig.prop_offset(left[0])
				t.check("the sign stands on the last one, %s" % id, sign_at != null and (sign_at - timber).slide(Vector3.UP).length() < 0.2, str(sign_at))


func _standing() -> Array:
	return range(pit.rig.props.size()).filter(func(k: int) -> bool: return is_instance_valid(pit.rig.props[k]))


# Who holds forward and keeps the eye on the sign gets to a timber from every side, also with a drift, and is never led
# into a foot of the tower.
func _run_up(hz: int) -> void:
	for deg in range(0, 360, 30 if hz == 90 else 72):
		for drift: float in [0.0, 12.0]:
			await _to_the_timbers()
			var out: Vector3 = pit.rig.bearings[0].rotated(Vector3.UP, deg_to_rad(deg + 15.0))
			var at: Vector3 = pit.rig.global_position + out * 34.0
			at.y = maxf(pit.rig.ground.height(at.x, at.z), pit.rig.surface(at.x, at.z)) + REST
			# The sign has come to its place before the ball sets off.
			for i in hz:
				player.reset_to(at, Vector3.ZERO)
				await physics_frame
			player.reset_to(at, out.cross(Vector3.UP) * drift)
			player.source.hold = {"move": Vector2(0.0, 1.0)}
			heard.clear()
			var met := -1.0
			var knocks := 0
			var led := 0
			var speed := 0.0
			for i in 12 * hz:
				var place = pit.where_now(warden)
				if i % maxi(1, hz / 10) == 0 and place != null and place.is_finite():
					# As a hand does it: against the drift, not only at the sign.
					var to: Vector3 = (place - player.shown_position()).slide(Vector3.UP).normalized()
					game.camera.snap((to * RUN_UP - warden.target.planar_velocity()).normalized() if warden.target.planar_velocity().length() < RUN_UP * 1.2 else to)
				await physics_frame
				led += int(pit.where_sign(warden).get("head", "") != "ram")
				var now: float = warden.target.planar_velocity().length()
				knocks += int(speed - now > 5.0)
				speed = now
				if _heard(["hoist_prop_crack", "hoist_prop_out"]) > 0:
					met = float(i) / hz
					break
			player.source.hold = {}
			var id := "from %d degrees with %.0f m/s aside, at %d Hz" % [deg + 15, drift, hz]
			print("RUNUP %s: timber after %.1f s, led for %.1f s, %d hard stops" % [id, met, led / float(hz), knocks])
			t.check("who follows the sign meets a timber within 7 s, %s" % id, met >= 0.0 and met <= 7.0, "%.1f s" % met)
			t.eq("and runs into no iron on the way, %s" % id, knocks, 0)


# With one piece left the timbers under him carry the sign and its colour before the blow. A slow blow brings him down a
# clear step. The one that takes the last timber throws him out between the tower's legs, from every side and at every
# speed, into the line the ball rolls in. The ball's own touch breaks him there, and costs it nothing.
func _last_blow(hz: int) -> void:
	await _to_the_timbers()
	var side: Vector3 = pit.rig.bearings[0].cross(Vector3.UP)
	# From here nothing of the tower bars the way to them. Where a foot does, the sign leads round it (run_up).
	for i in roundi(0.5 * hz):
		player.reset_to(_by_ramp(-24.0, 0.0), Vector3.ZERO)
		await physics_frame
	t.eq("the timbers are called before the blow, at %d Hz" % hz, [pit.hoist.hanging(), pit.where_sign(warden).get("head"), pit.rig.props_bright()], [true, "ram", true])
	var marked = pit.where_now(warden)
	t.check("the sign stands at them, at %d Hz" % hz, marked != null and marked.distance_to(pit.rig.prop_mark()) < 0.5, str(marked))
	var high: float = warden.global_position.y
	await _strike_timbers(side, 9.0, 6.0)
	for i in roundi(0.4 * hz):
		await physics_frame
	t.check("a slow blow brings him down a step, at %d Hz" % hz, high - warden.global_position.y >= 2.99, "%.2f m in 0.4 s" % (high - warden.global_position.y))
	var row := 0
	for deg: float in [0.0, 22.5, 60.0, 67.5, 112.5, 135.0, 157.5, 202.5, 247.5, 270.0, 292.5, 337.5]:
		for speed: float in [9.0, 20.0, 30.0, 40.0, 55.0]:
			row += 1
			# Every one of them at one rate, and every fifth at the others.
			if hz == 90 or row % 5 == (row / 5) % 5:
				await _thrown(hz, deg, speed)
	if hz == 90:
		t.check("most balls that are left alone roll into him themselves", touched.get(false, 0) > touched.get(true, 0), str(touched))
	# A slam takes the last timber too, and leaves the ball standing or barely rolling over his shaft.
	for speed: float in [0.0, 2.0]:
		await _thrown(hz, 67.5, speed, true)
		await _stays_up(hz, "after a slam, rolling at %.0f m/s, at %d Hz" % [speed, hz])


# A blow of any kind that beats him while he falls takes his cage and his lamp with him as well.
func _struck_down(hz: int) -> void:
	for kind: String in ["slam", "stomp"]:
		for at_share: float in [0.55, 0.82, 1.0]:
			await _to_the_timbers()
			pit.hoist.chips = pit.Hoist.PROP_CHIPS - 1
			var out: Vector3 = pit.rig.bearings[0].rotated(Vector3.UP, deg_to_rad(270.0))
			await _slam_timbers(out, 0.0)
			for i in 2 * hz:
				await physics_frame
				if pit.hoist.thrown_share() >= at_share:
					break
			await physics_frame
			var id := "by a %s at %.2f of his way, at %d Hz" % [kind, at_share, hz]
			t.check("his cage is still about him, %s" % id, pit.rig.cage.visible)
			warden.fleet.combat.strike(warden, kind, 1000.0)
			var beaten: bool = not is_instance_valid(warden) or warden.is_dead()
			await physics_frame
			await physics_frame
			t.eq("the blow beats him, and neither cage nor lamp stays, %s" % id, [beaten, pit.rig.cage.visible, pit.rig.get_node("Eye").visible], [true, false, false])


# Thrown out, his cage is dark iron until a touch counts. Then it is cream and beats, with no other sign to him, until he breaks.
func _waits_in_cream(hz: int) -> void:
	await _to_the_timbers()
	var bare: Color = pit.rig._frame.material_override.albedo_color
	pit.hoist.chips = pit.Hoist.PROP_CHIPS - 1
	await _slam_timbers(pit.rig.bearings[0].rotated(Vector3.UP, deg_to_rad(270.0)), 0.0)
	var early := 0.0
	var least := 1.0
	var beats := 0
	var up := false
	var marks := 0
	var lit := 0
	for i in 6 * hz:
		player.reset_to(_by_ramp(100.0, 40.0), Vector3.ZERO)
		await physics_frame
		if not is_instance_valid(warden) or warden.is_dead() or pit.hoist.phase != pit.Hoist.Phase.FALLING:
			break
		var paint: Color = pit.rig._frame.material_override.albedo_color
		if pit.hoist.thrown_share() < pit.Hoist.MEETS_FROM - 0.05:
			early = maxf(early, absf(paint.r - bare.r))
		elif pit.hoist.thrown_share() >= 1.0:
			lit += 1
			least = minf(least, paint.r)
			marks += pit.targets(warden).size()
			var high: bool = paint.r > 1.3
			beats += int(high and not up)
			up = high or (up and paint.r > 1.1)
	print("WAITS at %d Hz: dark %.2f off by %.2f before, then %d steps at %.2f or lighter, %d beats, %d marks" % [hz, bare.r, early, lit, least, beats, marks])
	t.check("his cage stays dark until a touch counts, at %d Hz" % hz, early < 0.01 and bare.r < 0.4, "%.2f off" % early)
	t.check("while he lies there it is cream, at %d Hz" % hz, lit > 2 * hz and least > 0.9, "%d steps, %.2f" % [lit, least])
	t.check("and beats, three times or more, at %d Hz" % hz, beats >= 3, str(beats))
	t.eq("with no second sign for it, at %d Hz" % hz, marks, 0)


# The deck over his shaft stays whole for as long as the ball is on it, however far off the eye is.
func _deck_holds(hz: int) -> void:
	await _to_the_timbers()
	pit.hoist.chips = pit.Hoist.PROP_CHIPS - 1
	await _slam_timbers(pit.rig.bearings[0], 0.0)
	for i in 6 * hz:
		await physics_frame
		if not is_instance_valid(warden) or warden.is_dead():
			break
	var eye := Camera3D.new()
	root.add_child(eye)
	eye.global_position = pit.rig.global_position + Vector3(200.0, 40.0, 0.0)
	eye.make_current()
	var at: Vector3 = pit.rig.hole()
	at.y = pit.rig.surface(at.x, at.z) + REST
	for i in hz:
		player.reset_to(at, Vector3.ZERO)
		await physics_frame
	t.eq("with the ball on it the deck holds, the eye being far off, at %d Hz" % hz, [pit.rig.get_viewport().get_camera_3d() == eye, pit.rig.deck != null], [true, true])
	at += pit.rig.bearings[0] * 80.0
	at.y = pit.rig.ground.height(at.x, at.z) + REST
	for i in hz:
		player.reset_to(at, Vector3.ZERO)
		await physics_frame
	t.check("with both well off it falls in, at %d Hz" % hz, pit.rig.deck == null)
	eye.free()


# His mark goes as he breaks. That of another machine, open far behind him, comes only when his moment is over.
func _no_other_mark(hz: int) -> void:
	await _to_the_timbers()
	var other := Other.new()
	root.add_child(other)
	game.world.rogue = other
	pit.hoist.chips = pit.Hoist.PROP_CHIPS - 1
	await _strike_timbers(pit.rig.bearings[0].rotated(Vector3.UP, deg_to_rad(270.0)), 13.0, 20.0)
	for i in 6 * hz:
		if not is_instance_valid(warden) or warden.is_dead():
			break
		await physics_frame
	var early := 0
	var later := 0
	for i in 4 * hz:
		var lens: Camera3D = game.camera.cam
		other.global_position = lens.global_position - lens.global_basis.z * 40.0
		await physics_frame
		var share: float = i / float(hz)
		early += int(share > 0.25 and share < pit.rig.BREAK_HELD - 0.1 and game.hud.boss_spot.shown())
		later += int(share > pit.rig.BREAK_HELD + 0.5 and game.hud.boss_spot.shown())
	t.eq("no other machine is marked while he comes apart, at %d Hz" % hz, early, 0)
	t.check("it is marked once that is over, at %d Hz" % hz, later > 0, "%d steps" % later)
	game.world.rogue = null
	other.free()


func _to_the_timbers() -> void:
	await _to_the_slam()
	warden.lose_piece()
	warden.lose_piece()
	for i in 8 * Engine.physics_ticks_per_second:
		player.reset_to(_by_ramp(100.0, 40.0), Vector3.ZERO)
		await physics_frame
		if pit.hoist.hanging() and i > 4 * Engine.physics_ticks_per_second:
			break


# The ball goes at the timbers this way, from so far, and the answer comes with its blow.
func _strike_timbers(out: Vector3, far: float, speed: float) -> void:
	var at: Vector3 = pit.rig.global_position + out * far
	at.y = pit.rig.ground.height(at.x, at.z) + REST
	for i in Engine.physics_ticks_per_second / 2:
		player.reset_to(at, Vector3.ZERO)
		if i == 0:
			game.camera.snap(-out)
		await physics_frame
	heard.clear()
	player.reset_to(at, -out * speed)
	for i in 3 * Engine.physics_ticks_per_second:
		await physics_frame
		if _heard(["hoist_prop_crack", "hoist_prop_out"]) > 0:
			return


# The ball is slammed down in the middle of the deck over his shaft and goes on at this speed.
func _slam_timbers(out: Vector3, speed: float) -> void:
	var at: Vector3 = pit.rig.hole()
	at.y = pit.rig.surface(at.x, at.z) + REST
	player.reset_to(at, -out * speed)
	game.camera.snap(-out)
	game.events.slammed.emit(at, 1.0, 1.0)


# With him gone the deck still carries a ball that lies on it, and nothing there costs it anything.
func _stays_up(hz: int, id: String) -> void:
	var hp: float = game.run.hp
	var least := INF
	var far := 0.0
	for i in 6 * hz:
		await physics_frame
		var ball: Vector3 = player.shown_position()
		least = minf(least, ball.y - pit.rig.global_position.y)
		far = maxf(far, (ball - pit.rig.global_position).slide(Vector3.UP).length())
	print("RESTS %s: lowest %.2f m over the shaft's edge in 6 s, up to %.1f m from its middle, health %.0f to %.0f" % [id, least, far, hp, game.run.hp])
	t.check("the ball is neither dropped nor hurt there, %s" % id, least > 0.0 and game.run.hp >= hp, "%.2f m, health %.0f to %.0f" % [least, hp, game.run.hp])


func _thrown(hz: int, deg: float, speed: float, slam := false) -> void:
	await _to_the_timbers()
	pit.hoist.chips = pit.Hoist.PROP_CHIPS - 1
	var hp: float = game.run.hp
	var out: Vector3 = pit.rig.bearings[0].rotated(Vector3.UP, deg_to_rad(deg))
	if slam:
		await _slam_timbers(out, speed)
	else:
		await _strike_timbers(out, 13.0, speed)
	var id := "%sfrom %.0f degrees at %.0f m/s, at %d Hz" % ["by a slam, " if slam else "", deg, speed, hz]
	var fell := [Vector3.INF]
	warden.died.connect(func(at: Vector3, _scrap: int) -> void: fell[0] = at)
	var ball = warden.target
	var in_iron := 0
	var after := 0
	var lay := Vector3.INF
	var gap := INF
	var landed := -1.0
	var boxes := 0
	var cam: Camera3D = game.camera.cam
	var steps := 0
	var seen := 0
	var last := false
	var hidden := 0
	var runs: Array[Vector3] = []
	var run: Vector3 = ball.body().linear_velocity
	var start: Vector3 = ball.ball_position()
	var line := run.slide(Vector3.UP).normalized() if run.length() > 1.0 else Vector3.ZERO
	var passed := false
	while after < 6 * hz and is_instance_valid(warden) and not warden.is_dead():
		await physics_frame
		after += 1
		if not is_instance_valid(warden) or warden.is_dead():
			break
		run = ball.body().linear_velocity
		runs.append(run)
		lay = warden.global_position
		gap = _drawn_gap(ball.ball_position()) if pit.rig.fallen_gap(ball.ball_position()) < 4.0 else INF
		# Rolling on in its line it gets to where he lies.
		var gone: Vector3 = ball.ball_position() - start
		passed = passed or (line != Vector3.ZERO and pit.hoist.thrown_share() >= 1.0 and absf(gone.dot(line.cross(Vector3.UP))) < 1.5 and gone.dot(line) >= (lay - start).dot(line))
		var share: float = pit.hoist.thrown_share()
		in_iron += int(share > 0.1 and _in_iron(lay + Vector3.UP * 1.5))
		if landed < 0.0:
			steps += 1
			last = cam.is_position_in_frustum(lay)
			seen += int(last)
			if share > 0.5:
				var ray := PhysicsRayQueryParameters3D.create(cam.global_position, lay + Vector3.UP * 3.0, 1)
				hidden += int(not cam.get_world_3d().direct_space_state.intersect_ray(ray).is_empty())
		landed = after / float(hz) if landed < 0.0 and share >= 1.0 else landed
		boxes += int(not game.ctx.screen_busy.held_back())
	var alone: bool = landed > 0.0 and after / float(hz) - landed > 2.95
	var kept := INF
	var at_iron := false
	var turned := 0.0
	var eye: Vector3 = -game.camera.cam.global_basis.z
	for i in roundi(0.5 * hz):
		var now: Vector3 = ball.body().linear_velocity
		at_iron = at_iron or (i < 4 and _in_iron(ball.ball_position()))
		if i < 4:
			kept = minf(kept, now.length() - run.length())
			if run.length() > 3.0:
				turned = maxf(turned, rad_to_deg(now.slide(Vector3.UP).angle_to(run.slide(Vector3.UP))))
		boxes += int(not game.ctx.screen_busy.held_back())
		await physics_frame
	var swung := rad_to_deg(eye.slide(Vector3.UP).angle_to((-game.camera.cam.global_basis.z).slide(Vector3.UP)))
	print("THROWN %s: down after %.2f s, broken after %.2f s %s, ball %.1f m from what is drawn, in the picture %d%% and hidden %d steps, in iron %d steps, ball lost %.1f m/s and turned %.1f degrees, view turned %.1f" % [id, landed, after / float(hz), "alone" if alone else ("by the ball" if landed > 0.0 else "in the air by the ball"), gap, 100 * seen / maxi(1, steps), hidden, in_iron, -kept, turned, swung])
	touched[alone] = touched.get(alone, 0) + 1
	t.check("he is beaten, %s" % id, fell[0].is_finite())
	t.check("he is in the picture most of the way and where he comes down, %s" % id, last and seen >= 0.6 * steps and hidden <= 0.2 * hz, "%d of %d, last %s, hidden %d" % [seen, steps, last, hidden])
	t.eq("he flies clear of the tower and the ramps, %s" % id, in_iron, 0)
	t.check("a ball that keeps its line and gets there touches him, %s" % id, not (alone and passed), "in the line, passed him: %s" % passed)
	if alone:
		t.check("left alone he breaks after about three seconds, %s" % id, absf(after / float(hz) - landed - 3.0) < 0.1, "%.2f s after he lay there" % (after / float(hz) - landed))
	else:
		t.check("it is the ball's touch that breaks him, %s" % id, gap < 1.6 + speed / hz, "%.1f m" % gap)
	# The turn it was in already, over as many steps, is its own.
	var bent := rad_to_deg(runs[-5].slide(Vector3.UP).angle_to(run.slide(Vector3.UP))) if runs.size() > 4 and run.length() > 3.0 else 0.0
	# What a leg of the tower or a ramp does to it in that same moment is not his doing.
	if not at_iron:
		t.check("it costs the ball no speed and no turn, %s" % id, kept > -1.5 and turned < 2.0 + bent, "%.1f m/s, %.1f degrees, %.1f before" % [kept, turned, bent])
	t.check("it costs no health and no turn of the view, %s" % id, swung < 4.0 and game.run.hp >= hp, "%.1f degrees" % swung)
	t.eq("no box comes up while he falls and breaks, %s" % id, boxes, 0)
	var ends: Vector3 = fell[0]
	t.check("he ends where he lay and not at his shaft, %s" % id, ends.distance_to(lay) < 3.0, "%.1f m from there" % ends.distance_to(lay))
	t.check("no cage is left hanging, %s" % id, not pit.rig.cage.visible and not pit.rig.get_node("Eye").visible)


# How far this place is from what is drawn of him and his cage.
func _drawn_gap(at: Vector3) -> float:
	var nearest := INF
	for view: MeshInstance3D in pit.rig.find_children("*", "MeshInstance3D", true, false) + warden.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null or not view.is_visible_in_tree() or not (pit.rig.cage.is_ancestor_of(view) or view == pit.rig.hive() or warden.is_ancestor_of(view)):
			continue
		var faces := view.mesh.get_faces()
		for k in range(0, faces.size(), 3):
			var a := view.global_transform * faces[k]
			var b := view.global_transform * faces[k + 1]
			var c := view.global_transform * faces[k + 2]
			var up := (b - a).cross(c - a).normalized()
			var foot := at - up * (at - a).dot(up)
			if (b - a).cross(foot - a).dot(up) >= 0.0 and (c - b).cross(foot - b).dot(up) >= 0.0 and (a - c).cross(foot - c).dot(up) >= 0.0:
				nearest = minf(nearest, foot.distance_to(at))
			for pair: Array in [[a, b], [b, c], [c, a]]:
				nearest = minf(nearest, Geometry3D.get_closest_point_to_segment(at, pair[0], pair[1]).distance_to(at))
	return nearest


func _in_iron(at: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = SphereShape3D.new()
	query.shape.radius = 1.5
	query.collision_mask = 1
	query.transform.origin = at
	return pit.rig.get_world_3d().direct_space_state.intersect_shape(query, 8).any(func(got: Dictionary) -> bool:
		var path := str(got["collider"].get_path())
		return "Landmark" in path or "Ramp" in path or "Skip" in path)


# A ram on the shut Warden costs him nothing and answers dull: no light on him, no ring, no shards. A ball that is already on
# its way when his window ends is waited for, and its own motion is left alone.
func _too_late(hz: int) -> void:
	for late: float in [0.15, 0.3, 0.45, 0.8]:
		var id := "a ram %.2f s after his time, at %d Hz" % [late, hz]
		await _to_the_slam()
		pit.hoist.strike(0, 0.0, 1.0, false, 30.0)
		for i in 30 * hz:
			player.reset_to(_by_ramp(52.5, 0.0), Vector3.ZERO)
			await physics_frame
			if pit.hoist.is_open() and pit.hoist.open_left <= 0.5:
				break
		var speed := 24.0
		var side: Vector3 = pit.rig.bearings[0].cross(Vector3.UP).rotated(Vector3.UP, 0.4)
		var aim: Vector3 = warden.strike_point_at()
		var at: Vector3 = aim + side * (speed * (0.5 + late) + warden.RADIUS + 1.0)
		at.y = pit.rig.ground.height(at.x, at.z) + REST
		var left: int = warden.chunks_left()
		var futile := [0]
		var told := [0]
		var note := func(enemy: Node3D, _kind: String, _punch: float, _plating: float) -> void:
			if enemy == warden:
				told[0] += 1
				futile[0] += int(game.ctx.spawner.pending_strike_result(enemy).get("futile", false))
		game.events.strike_deflected.connect(note)
		player.reset_to(at, -side * speed)
		var lit: bool = false
		var slow := INF
		for i in roundi((0.5 + late + 0.35) * hz):
			await physics_frame
			lit = lit or (warden.chunks_left() == left and warden.flash_amount() > 0.0)
			if i < roundi((0.4 + late) * hz):
				slow = minf(slow, player.planar_velocity().length())
		game.events.strike_deflected.disconnect(note)
		var took: bool = warden.chunks_left() < left
		print("LATE %s: took a piece %s, dull answers %d of %d, lit up %s, slowest on the way %.1f m/s" % [id, took, futile[0], told[0], lit, slow])
		if late < 0.6:
			t.check("counts, for the ball was on its way, %s" % id, took and slow > speed * 0.85, "took %s, %.1f m/s" % [took, slow])
		else:
			t.check("takes nothing and answers dull, %s" % id, not took and not lit and told[0] > 0 and futile[0] == told[0], "took %s, lit %s, %d of %d" % [took, lit, futile[0], told[0]])


# A ball that follows the sign, round a ramp and up to its plate, has no red mark on its way and is not hurt there. One that
# stands about is aimed at.
func _marked_way(hz: int) -> void:
	var hurt := [0]
	var note := func(_a = null, _b = null, _c = null) -> void: hurt[0] += 1
	game.events.player_hit.connect(note)
	for from: Vector2 in [Vector2(12.0, -14.0), Vector2(-40.0, 12.0), Vector2(34.0, -30.0), Vector2(30.0, 34.0)]:
		await _to_the_slam()
		warden.lose_piece()
		pit.ore.shake()
		pit.mark_on.start_at(0)
		player.reset_to(_by_ramp(from.x, from.y), Vector3.ZERO)
		player.source.hold = {"move": Vector2(0.0, 1.0)}
		hurt[0] = 0
		var hits: int = pit.ore.hits
		var rocks: int = pit.ore.landed
		var nearest := INF
		var there := -1.0
		for i in 14 * hz:
			var at: Vector3 = pit.mark_on.at
			if at.is_finite() and i % maxi(1, hz / 4) == 0:
				game.camera.snap((at - player.shown_position()).slide(Vector3.UP).normalized())
			await physics_frame
			for fall: Dictionary in pit.ore.falls:
				if not fall["down"] and fall["age"] > 0.1:
					nearest = minf(nearest, pit.ore.way_gap(fall["at"], player.shown_position(), pit.mark_on.at))
			if pit.where_sign(warden).get("head", "") == "slam" and player.shown_position().distance_to(pit.mark_on.at) < 6.0:
				there = i / float(hz)
				break
		var id := "from %.0f m out and %.0f m beside, at %d Hz" % [from.x, from.y, hz]
		print("WAY %s: at the plate after %.1f s, nearest red edge %.1f m from the way, %d rocks, %d hits" % [id, there, nearest, pit.ore.landed - rocks, pit.ore.hits - hits])
		t.check("nothing red on the marked way %s" % id, there > 0.0 and nearest > 0.0 and pit.ore.hits == hits, "%.1f s, %.1f m, %d hits" % [there, nearest, pit.ore.hits - hits])
	player.source.hold = {}
	await _to_the_slam()
	warden.lose_piece()
	var on := false
	for i in 14 * hz:
		player.reset_to(_by_ramp(-30.0, 30.0), Vector3.ZERO)
		await physics_frame
		on = on or pit.ore.falls.any(func(fall: Dictionary) -> bool: return fall["at"].distance_to(player.shown_position()) < pit.OreFall.RADIUS)
	t.check("a ball that stands about is aimed at, at %d Hz" % hz, on)
	game.events.player_hit.disconnect(note)


# The arrows on the ground that lead a stopped ball out from under a hit point to the open Warden, never away from him.
func _way_out(hz: int) -> void:
	await _to_the_slam()
	player.reset_to(_by_ramp(52.5, 0.0), Vector3.ZERO)
	game.events.slammed.emit(pit.rig.plate_mark(0) - Vector3.UP * pit.rig.TIP_UP, 1.0, 1.0)
	var worst := 0.0
	var open := 0
	for i in 5 * hz:
		player.reset_to(_by_ramp(52.5, 0.0), Vector3.ZERO)
		await physics_frame
		if pit.hoist.is_open() and pit.LandingBook.exit_open():
			open += 1
			worst = maxf(worst, absf(angle_difference(pit.LandingBook.exit_yaw(), pit.LandingBook.yaw_to(warden.strike_point_at()))))
	t.check("the way out leads to him, at %d Hz" % hz, open > hz / 2 and rad_to_deg(worst) < 10.0, "%d steps, %.0f degrees off" % [open, rad_to_deg(worst)])
