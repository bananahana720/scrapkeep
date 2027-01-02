# smoke: timeout=300s (ten climbs and roll-ins on the real ball; 90 s alone, twice that beside other jobs)
extends SceneTree
# guards: src/combat/warden.gd work
# guards: src/presentation/arena_waking_machine.gd work take_stage drowse _build_hub
# guards: src/presentation/arena_waking_sieve.gd finale_seen

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const BigBlow := preload("res://src/boss/big_blow.gd")
const Floors := preload("res://src/boss/waking_floors.gd")
const Intent := preload("res://src/movement/intent.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const DeathTips := preload("res://src/core/death_tips.gd")
const T := preload("res://tests/support/t.gd")

# Every contact of the Waking on the real rigid ball: the drum, the slab and the broom hurt
# and shove, but never slow the ball, turn it back or touch the aim; the bolt and the ramp keep the roll; the ramp's foot never
# holds a ball; a jump does not void the climb; the rescue does not throw the ball out again.
# --plant-stop=<bite|fall|broom|crack|land|under|slant|ramp|bolt> stops the ball at that contact and must
# turn this suite red.
#
# Evidence limit: contacts are staged (ball and tool set where they meet). No human play.

const SPEEDS := [3.0, 8.0, 14.0, 24.0]
const LOSS := 0.5
# The lift of a fast ball is DamageRule.KEEP_LIFT, less one tick of gravity.
const FELT := DamageRule.KEEP_LIFT - 0.5

var t := T.new("waking_contacts_test")
var game
var boss
var ball
var f: Floors
var _stops := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--plant-stop="):
			_stops = arg.trim_prefix("--plant-stop=")
	_run.call_deferred()


func _run() -> void:
	await _roll()
	await _gauge()
	await _tools()
	await _crack_and_land()
	await _under()
	await _climb()
	await _jump()
	await _foot()
	await _slant()
	await _rescue()
	game.free()
	quit(t.verdict())


func _boot() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	Harness.boot(game)
	Harness.enter_world(game, 2)
	boss = Harness.module(game, 2)
	ball = game.player


# A new fight in the same game. No ride here runs on into the victory.
func _fresh(phase := 1, settle := 3.2) -> void:
	if game == null:
		await _boot()
	else:
		boss.exit_arena()
		boss.enter_arena(Vector3.ZERO)
	game.run.max_hp = 100000.0
	game.run.hp = 100000.0
	f = boss.floors
	if phase > 1:
		boss.jump_to_phase(phase)
	ball.reset_to(_deck(Vector3.RIGHT * 6.0))
	await _seconds(settle)


func _seconds(s: float) -> void:
	for i in ceili(s * Engine.physics_ticks_per_second):
		await physics_frame


func _deck(at: Vector3) -> Vector3:
	var center: Vector3 = boss.arena_center()
	return Vector3(center.x, boss.ground_height_at(center) + 1.0, center.z) + at


func _rel() -> Vector3:
	return ball.shown_position() - boss.arena_center()


func _stop(kind: String) -> void:
	if _stops == kind:
		ball.set_velocity_now(Vector3.ZERO)


# Largest one-tick loss of planar speed, largest loss along its own line, and how hard the blow was felt.
func _watch(kind: String, seconds: float) -> Dictionary:
	var last: Vector3 = ball.planar_velocity()
	var hp: float = game.run.hp
	var out := {"loss": 0.0, "back": 0.0, "felt": 0.0, "hits": 0, "yaw": game.ctx.camera.yaw}
	var before: Vector3 = ball.state.velocity
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame
		if game.run.hp < hp - 0.01:
			hp = game.run.hp
			out.hits += 1
			out.felt = (ball.state.velocity - before).length()
			_stop(kind)
			await physics_frame
		var now: Vector3 = ball.planar_velocity()
		out.loss = maxf(out.loss, last.length() - now.length())
		if last.length() > 1.0:
			out.back = maxf(out.back, last.length() - now.dot(last.normalized()))
		last = now
		before = ball.state.velocity
	out.yaw = absf(angle_difference(out.yaw, game.ctx.camera.yaw))
	return out


# Touching down after the small lift costs any ball about two percent, as after a jump.
func _loss(speed: float) -> float:
	return maxf(LOSS, speed * 0.03)


func _keeps(kind: String, speed: float, seen: Dictionary) -> void:
	t.check("%s at %.0f m/s hurts once, is felt and takes neither speed nor aim" % [kind, speed],
		seen.hits == 1 and seen.felt > FELT and (speed < DamageRule.KEEP_SPEED or (seen.loss < _loss(speed) and seen.back < _loss(speed))) and seen.yaw < 0.001, str(seen))


# Holding the stick alone must be enough to work a leaf. It never reaches the 14 m/s of cruise.
func _roll() -> void:
	await _fresh(1, 0.3)
	var source := Intent.Scripted.new()
	ball.source = source
	game.ctx.camera.snap(Vector3.FORWARD)
	ball.reset_to(_deck(Vector3.BACK * 25.0))
	source.hold = {"move": Vector2(0, 1)}
	var top := 0.0
	for tick in 5 * Engine.physics_ticks_per_second:
		await physics_frame
		top = maxf(top, ball.planar_velocity().length())
	source.hold = {}
	t.check("a plain roll over a ring cracks its leaf", f.leaves[3] == Floors.CRACK, "leaves %s, top speed %.1f" % [f.leaves, top])


# The hidden body has no bar to fill here. Its ring drew a dead gauge round the drum
# and rebuilt a dozen meshes whenever the drum moved.
func _gauge() -> void:
	await _seconds(0.2)
	t.check("no stagger gauge follows the drum", not boss.warden.has_node("WardenRing"))


# After a hit it spares the ball for a while. Here every blow is measured as the first one, and none is the big one.
func _as_first() -> void:
	f.thrown = -INF
	f.big_blow = BigBlow.new()


func _tools() -> void:
	# The first attack waits until the player has met it, nine seconds at the most.
	await _fresh(1, 9.5)
	for speed: float in SPEEDS:
		while f.bite_left > 0.0 or f.bite_rise > 0.0:
			await physics_frame
		_as_first()
		f.next_attack = f.age + 0.05
		await _seconds(1.0)
		t.check("the drum holds its mark", f.bite_left > 0.0, "left %.2f" % f.bite_left)
		# Across the deck, so the roll after the bite does not end on the bank.
		var across := -f.hump.normalized()
		ball.reset_to(_deck(f.hump - across * speed * f.bite_left), across * speed)
		_keeps("bite", speed, await _watch("bite", 0.6))
	await _fresh(2)
	for speed: float in SPEEDS:
		ball.reset_to(_deck(Vector3.BACK * 18.0))
		f.next_attack = f.age + 60.0
		_as_first()
		f.slab_due = true
		await _seconds(0.9)
		t.check("the slab holds its mark", f.debris_left > 0.0, "left %.2f" % f.debris_left)
		ball.reset_to(_deck(f.debris - Vector3.RIGHT * speed * f.debris_left), Vector3.RIGHT * speed)
		_keeps("fall", speed, await _watch("fall", 0.6))
	await _fresh(3, 3.6)
	for speed: float in SPEEDS:
		# In the middle the arm does not reach the ball while it waits.
		_as_first()
		ball.reset_to(_deck(Vector3.ZERO))
		await _seconds(2.1)
		var arm := Vector3.BACK.rotated(Vector3.UP, f.broom)
		var against := -arm.rotated(Vector3.UP, f.direction * PI * 0.5)
		ball.reset_to(_deck(arm * 16.0 - against * 6.0), against * speed)
		_keeps("broom", speed, await _watch("broom", 0.8))


func _crack_and_land() -> void:
	await _fresh()
	for speed: float in [14.5, 24.0]:
		var i := 0 if speed < 20.0 else 3
		var at := Floors.spoke(i) * Floors.RING
		ball.reset_to(_deck(at - Vector3.RIGHT * 7.0), Vector3.RIGHT * speed)
		var loss := 0.0
		var last := speed
		for tick in Engine.physics_ticks_per_second:
			var whole: bool = f.leaves[i] == Floors.WHOLE
			await physics_frame
			if whole and f.leaves[i] == Floors.CRACK:
				_stop("crack")
				await physics_frame
			var now: float = ball.planar_velocity().length()
			loss = maxf(loss, last - now)
			last = now
			if _rel().x > 7.0:
				break
		t.check("a ram cracks a leaf at %.1f m/s and rolls on" % speed, f.leaves[i] == Floors.CRACK and loss < LOSS, "loss %.2f" % loss)
	for speed: float in [8.0, 20.0]:
		await _fresh(1, 0.2)
		boss.jump_to_phase(2)
		ball.reset_to(_deck(Vector3(-10.0, 8.0, 0.0)), Vector3.RIGHT * speed)
		var grounded := 0
		for tick in 3 * Engine.physics_ticks_per_second:
			await physics_frame
			if ball.state.grounded and ball.shown_position().y < _deck(Vector3.ZERO).y + 0.3:
				grounded += 1
				if grounded == 1:
					_stop("land")
			if grounded > 10:
				break
		var after: float = ball.planar_velocity().length()
		t.check("a landing on the next floor keeps %.0f m/s" % speed, grounded > 10 and after > speed * 0.8, "%.2f m/s" % after)


# Steer the ball along the middle of the climb at one speed. Returns what the ride saw.
# The machine of the third floor stands where balls roll. It gets up, and the ball and the eye
# behind it pass below: same speed as over the bare middle of the second floor.
func _under() -> void:
	for speed: float in [14.0, 30.0, 38.0]:
		var out := {}
		var lowest := INF
		for floor_no in [2, 3]:
			await _fresh(1, 0.2)
			boss.jump_to_phase(floor_no)
			await _seconds(0.3)
			f.next_attack = f.age + 60.0
			game.ctx.camera.snap(Vector3.RIGHT)
			ball.reset_to(_deck(Vector3.LEFT * 21.0), Vector3.RIGHT * speed)
			for tick in 3 * Engine.physics_ticks_per_second:
				await physics_frame
				var x := _rel().x
				if absf(x) < 1.0:
					_stop("under")
				# Its body reaches 8 m out. The eye comes 12 m behind the ball.
				if floor_no == 3 and x > -8.0:
					var foot: Node3D = boss.find_child("HubCollarModel", true, false)
					lowest = minf(lowest, foot.global_position.y - boss.ground_height_at(boss.arena_center()))
				if x > 18.0:
					break
			out[floor_no] = ball.planar_velocity().length()
		t.check("the ball passes below the machine at %.0f m/s as over a bare floor" % speed, out[3] > out[2] - LOSS and out[3] > speed * 0.7, str(out))
		t.check("and the machine stands clear of ball and eye at %.0f m/s" % speed, lowest > 5.5, "%.1f m" % lowest)


func _ride(speed: float, jump_at := -1.0) -> Dictionary:
	await _fresh(4, 0.5)
	var at := f.ramp_at(0.12)
	ball.reset_to(boss.arena_center() + at + Vector3.UP, (f.ramp_at(0.14) - at).normalized() * speed)
	var out := {"won": false, "seat": 0.0, "loss": 0.0, "lift": 0.0, "slowest": INF, "arrow": false}
	var arrow: Node3D = boss.find_child("HelpArrow", true, false)
	f.guided = jump_at < 0.0
	var last := speed
	var started := false
	var jumped := false
	for tick in ceili((116.0 / speed + 3.0) * Engine.physics_ticks_per_second):
		await physics_frame
		if boss.seating() > 0.0:
			var now: float = ball.planar_velocity().length()
			if not out.won:
				out.won = true
				_stop("bolt")
				await physics_frame
				now = ball.planar_velocity().length()
				last = speed
			out.loss = maxf(out.loss, last - now)
			out.arrow = out.arrow or arrow.visible
			last = now
			out.seat = boss.seating()
			# Up to the win. After it the game would lead out of the arena.
			if out.seat > 0.35:
				break
			continue
		if not started and f.riding:
			started = true
			_stop("ramp")
			await physics_frame
			await physics_frame
			out.slowest = ball.planar_velocity().length()
		if started:
			out.arrow = out.arrow or arrow.visible
		var here := _rel()
		var a := f.ramp_angle(here)
		out.lift = maxf(out.lift, here.y - f.ramp_height(here)) if a < Floors.RAMP_ARC - 0.2 else out.lift
		var ahead := f.ramp_at(minf(a + 0.16, Floors.RAMP_ARC + 0.05)) - here
		ahead.y = 0.0
		var on := f.ramp_at(minf(a + 0.16, Floors.RAMP_ARC)) - f.ramp_at(minf(a, Floors.RAMP_ARC - 0.1))
		var slope := on.y / Vector2(on.x, on.z).length()
		var flat := ahead.normalized() * speed
		# Setting the velocity skips one tick of gravity in the air. Pay it here.
		var rise: float = ball.state.velocity.y
		if not ball.state.grounded:
			rise -= game.ctx.tuning.f("gravity") / Engine.physics_ticks_per_second
		elif not jumped:
			# On the planks the push goes along them. Keeping the old fall would press the ball
			# into the wood, and it would let go as a loss the moment the pushing stops.
			rise = slope * speed
		if jump_at > 0.0 and a > jump_at and not jumped:
			jumped = true
			rise = game.ctx.tuning.f("jump_speed")
		if started and _stops != "ramp":
			ball.set_velocity_now(Vector3(flat.x, rise, flat.z))
	return out


func _climb() -> void:
	for speed: float in [8.0, 14.0, 26.0]:
		var ride: Dictionary = await _ride(speed)
		t.check("the climb and the bolt keep %.0f m/s" % speed,
			ride.won and ride.slowest > speed * 0.85 and ride.loss < 0.12 * speed, str(ride))
		t.check("no help arrow on the climb or over the finish at %.0f m/s" % speed, not ride.arrow)


func _jump() -> void:
	var ride: Dictionary = await _ride(14.0, 2.0)
	t.check("a jump half way up still seats the bolt", ride.won and ride.lift > 3.2, str(ride))


# Roll under the planks from the high side. The foot must turn the ball aside, never keep it.
func _foot() -> void:
	for speed: float in [6.0, 14.0, 24.0, 36.0]:
		await _fresh(4, 0.5)
		for off: float in [-4.0, -1.0, 1.0, 4.0]:
			# Nobody steers here and four balls roll on one floor, so the slab for whoever stays off the climb is kept away.
			f.stray = -INF
			var from := f.ramp_at(2.3)
			from.y = 0.0
			var to := f.ramp_at(1.3)
			to.y = 0.0
			from = from.normalized() * (Floors.ENTRY + off)
			to = to.normalized() * (Floors.ENTRY + off)
			ball.reset_to(_deck(from), (to - from).normalized() * speed)
			var least := INF
			var free := false
			for tick in ceili((32.0 / speed + 3.0) * Engine.physics_ticks_per_second):
				await physics_frame
				least = minf(least, ball.state.velocity.length())
				var here := _rel()
				if absf(Vector2(here.x, here.z).length() - f.radius_at(f.ramp_angle(here))) > Floors.RAMP_WIDTH * 0.5 + 0.8:
					free = true
					break
			t.check("the foot turns a ball aside at %.0f m/s, %+.0f m off the middle" % [speed, off],
				free and least > (speed * 0.3 if speed > 10.0 else 1.0), "free %s, slowest %.2f, at %s" % [free, least, _rel()])


# Onto the climb at a slant with a boost: the outer wall leads the ball round. It neither goes
# over nor stops, though it slows for a moment while it swings up the wall.
# Up a slope a ball nobody drives slows down by itself, so this one is driven: forward is held and the
# look follows the bend.
func _slant() -> void:
	var source := Intent.Scripted.new()
	ball.source = source
	for speed: float in [16.0, 26.0, 36.0]:
		for slant: float in [20.0, 45.0]:
			await _fresh(4, 0.3)
			var on := ((f.ramp_at(0.02) - f.ramp_at(0.0)) * Vector3(1, 0, 1)).normalized()
			var way := on.rotated(Vector3.UP, 0.0) * cos(deg_to_rad(slant)) + f.ramp_line * sin(deg_to_rad(slant))
			ball.reset_to(_deck(f.ramp_line * (Floors.ENTRY + 4.0) - way * 4.0), way * speed)
			game.ctx.camera.snap(way)
			source.hold = {"move": Vector2(0, 1)}
			var over := false
			var least := INF
			for tick in roundi(1.2 * Engine.physics_ticks_per_second):
				var angle: float = f.ramp_angle(_rel())
				var on_round := f.ramp_line.rotated(Vector3.UP, (angle if angle < 5.0 else 0.0) + 0.35 + PI * 0.5)
				game.ctx.camera.yaw = lerp_angle(game.ctx.camera.yaw, atan2(-on_round.x, -on_round.z), 1.0 - exp(-3.0 / Engine.physics_ticks_per_second))
				await physics_frame
				var here := _rel()
				if tick == 20:
					_stop("slant")
				least = minf(least, ball.state.velocity.length())
				over = over or f.ramp_angle(here) < 3.0 and Vector2(here.x, here.z).length() > f.radius_at(f.ramp_angle(here)) + 10.5
			source.hold = {}
			t.check("the outer wall leads a ball round at %.0f m/s, %.0f degrees aslant" % [speed, slant], not over and least > speed * 0.2, "over %s, slowest %.1f" % [over, least])


func _rescue() -> void:
	await _fresh()
	ball.reset_to(_deck(Vector3.BACK * 37.5 + Vector3.UP * 8.0), Vector3.BACK * 26.0)
	var gone := false
	var back := false
	var again := ""
	for tick in 8 * Engine.physics_ticks_per_second:
		await physics_frame
		var out := Vector2(_rel().x, _rel().z).length()
		gone = gone or out > boss.PAD_RADIUS
		if gone and not back:
			back = out < 30.0
		elif back and again == "" and out > boss.PAD_RADIUS + 0.5:
			again = "tick %d at %s with %s" % [tick, _rel(), ball.state.velocity]
	for source in ["waking_bite", "waking_fall", "waking_broom"]:
		var tip: String = DeathTips.line(source, "", {"who": "the Waking", "punch": 32.0, "plating": boss.live_plating()})
		t.check("the death tip for %s speaks of the attack, not of punch" % source,
			tip != "" and not tip.contains("Punch") and tip.length() <= DeathTips.MAX_CHARS, tip)
	t.check("the rescue returns the ball once, still rolling", back and again == "", "back %s, thrown out again: %s" % [back, again])
