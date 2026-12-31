# smoke: solo timeout=360s
extends SceneTree

# Next to a Warden no other machine has a bar or a fight (world.gd _warden_is_next). In every park the player gets, at
# 60, 90 and 120 Hz: the roaming rogue that followed a ball onto the ground of its sleeping Warden takes its bar down at
# once, never strikes again, keeps clear of the ball, and is gone only where the player does not see it go. It pays
# nothing for that. A blow it had begun is over, and its mark goes. Back at its own place it is met again with what it
# had lost, its phase and its pieces too. A Warden still far off sends nobody home. A Warden's fight that began sends it
# home the same way, and one the ball follows home fights on there. One that stands in the way of a rolling ball costs
# that ball no speed. Where its place is on another island it goes over the rim.
# PLANT --plant-stays -> [park_dam 60 Hz: and it is gone], [park_dam 60 Hz: beside the Warden it is not met]
# PLANT --plant-whole -> [park_dam 60 Hz: with what it had lost]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const Hitscan := preload("res://src/combat/hitscan.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")
const Shares := preload("res://tests/support/shares.gd")

# The parks up to these stages are played by the first and the second file, all later ones by the last.
const FILES := ["rogue_warden_ground_test", "rogue_warden_ground_middle_test", "rogue_warden_ground_late_test"]
const UP_TO := [2, 4]

# These begin the fight with a ball that only stands in the yard.
const YARD_WAKES := ["park_pit"]
const RATES := [60, 90, 120]
# The crane leaves by itself at half its health; the others have a second phase there.
const LOST := {"rogue_crane": 0.3, "rogue_skip": 0.55, "rogue_tender": 0.55}
const BESIDE_M := 22.0
# The ball stays this long in the yard and looks at the rogue, not at the Warden.
const WATCH_S := 14.0
const GONE_WITHIN_S := 60.0
const TOO_SMALL_M := 255.0
const MARK_GOES_S := 1.0
# From here a Warden is too far off to be the next fight.
const FAR_M := 230.0
# Rock all round the skip, and the ball before the way out.
const CORNERS := {"park_sinkhole": {"ball": Vector2(-42.4, -42.4), "rogue": Vector2(-26.9, -58.0)}}
const OUT_OF_CORNER_S := 15.0
const OVER_THE_RIM_S := 15.0
# Level ground in the Dam, on the way into the yard.
const ROLL_FROM := Vector2(0.0, 450.0)
const ROLL_MPS := 25.0
const AHEAD_M := 45.0
const ROLL_S := 8.0

var t := T.new(Shares.suite(self))
var game
var source := Intent.Scripted.new()
var hits := []
var only := 0
var stays: bool = T.plant_active("--plant-stays")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _start()
	await _parks()
	game.free()
	quit(t.verdict())


func _start() -> void:
	seed(1)
	var share := Shares.mine(self, FILES)
	if share == 0:
		Shares.all_there(t, FILES)
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = source
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(1.0e6)
	game.events.player_hit.connect(func(_amount: float, by: String): hits.append(by))
	Engine.max_physics_steps_per_frame = 8


func _parks() -> void:
	var usual := Engine.physics_ticks_per_second
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="):
			only = int(arg.get_slice("=", 1))
	for stage in range(1, ParkDefs.PARKS.size() + 1):
		var its_share := UP_TO.filter(func(last: int) -> bool: return stage > last).size()
		if stage != only if only != 0 else its_share != share:
			continue
		for hz in RATES:
			Engine.physics_ticks_per_second = hz
			await _enter(stage)
			await _follows_to_the_warden(hz)
			await _enter(stage)
			await _far_from_the_warden(hz)
			if CORNERS.has(_map()):
				await _enter(stage)
				await _out_of_a_corner(hz)
			if game.ctx.terrain.map().sky_below() > -INF:
				await _enter(stage)
				await _over_the_rim(hz)
			if stage == 1:
				await _enter(stage)
				await _warden_wakes(hz)
				for kind in Rogue.ROWS:
					await _enter(stage)
					await _gives_way(hz, kind)
	Engine.physics_ticks_per_second = usual


func _enter(stage: int) -> void:
	game.ctx.calm = true
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in 3000:
		await physics_frame
		if i > 5 and game.ctx.terrain.rows_ready(stage) and game.ctx.terrain.is_ready(stage) and game.flow.in_play():
			break
	hits.clear()


func _map() -> String:
	return String(game.ctx.terrain.map().park.map)


func _put(at: Vector2, look := Vector3.FORWARD) -> void:
	game.player.reset_to(game.ctx.terrain.drop_point(at.x, at.y, Tuning.RADIUS + 0.05))
	game.camera.snap(look)


func _bar_up() -> bool:
	return game.hud.boss_plate != null and game.hud.boss_plate.rogue()


# The rogue of the park, woken by the world itself at its own place.
func _wake() -> Node3D:
	var plan: Dictionary = game.world.rogue_plan
	if plan.is_empty():
		return null
	_put(plan.at + Vector2(BESIDE_M, 0.0))
	game.ctx.calm = false
	for i in 30:
		await physics_frame
		if is_instance_valid(game.world.rogue):
			break
	game.ctx.calm = true
	return game.world.rogue


func _fights(rogue: Node3D) -> void:
	if rogue.has_method("begin_act"):
		rogue.begin_act(rogue.Act.OPEN)
	rogue.take_damage(rogue.max_hp * LOST[rogue.kind])
	if rogue.has_method("pieces_left"):
		rogue.tear_off(Vector3.UP)
	game.world.rogue_changed.emit()


func _follows_to_the_warden(hz: int) -> void:
	var says := "%s %d Hz: " % [_map(), hz]
	var rogue: Node3D = await _wake()
	if not t.check(says + "the park's own rogue is met", is_instance_valid(rogue)):
		return
	_fights(rogue)
	t.check(says + "and has its bar", _bar_up())
	var had := _what_is_left(rogue)
	t.eq(says + "and is in the phase it has by now", rogue.phase, 1 if rogue.kind == "rogue_crane" else 2)
	var scrap: int = game.run.scrap
	var fallen := []
	rogue.died.connect(func(_at, _scrap): fallen.append(true))
	# The ball rolls into the yard with the rogue on its heels, and the player looks back at it.
	var beacon: Vector3 = game.ctx.terrain.beacon_point(game.run.stage)
	var yard := Vector2(beacon.x, beacon.z - maxf(55.0, game.ctx.terrain.map().reach_m + 15.0))
	_put(yard)
	# Where the yard ends at a rim it stands on the Warden's side of the ball.
	var heels := yard.y - BESIDE_M
	if game.ctx.terrain.height(yard.x, heels) < game.ctx.terrain.map().sky_below():
		heels = yard.y + BESIDE_M
	rogue.global_position = game.ctx.terrain.drop_point(yard.x, heels, rogue.half_height + 0.2)
	rogue.velocity = Vector3.ZERO
	hits.clear()
	if rogue.has_method("begin_act"):
		rogue.begin_act(rogue.Act.LIFT)
	else:
		rogue.begin_attack_seq(game.player.ball_position() - rogue.global_position, 0)
	var mark: Node3D = rogue.telegraph()
	t.check(says + "and has a blow under way", mark != null)
	await physics_frame
	await physics_frame
	var marked := 0
	var walls := 0
	var barred := 0
	var struck := 0
	var closest := INF
	var last := Vector3.INF
	var seen_go := false
	var gone_after := -1.0
	for i in roundi(GONE_WITHIN_S * hz):
		if stays and is_instance_valid(rogue) and rogue.get("leaving") == true:
			rogue.fight_on()
		# Some yards slope down to the Warden: the ball stays where the player stopped it.
		_put(yard)
		await physics_frame
		barred += int(_bar_up())
		if not is_instance_valid(rogue) or rogue.is_queued_for_deletion():
			gone_after = i / float(hz)
			seen_go = _sees(last)
			break
		last = rogue.global_position
		struck += int(rogue.telegraph() != null)
		marked += int(is_instance_valid(mark) and not mark.is_queued_for_deletion())
		walls += int(rogue.has_method("in_flight") and rogue.in_flight() and range(rogue.get_slide_collision_count()).any(
			func(k): return absf(rogue.get_slide_collision(k).get_normal().y) < 0.7))
		if i > hz * 2 and rogue.is_on_floor():
			closest = minf(closest, last.distance_to(game.player.shown_position()) - rogue.radius - Tuning.RADIUS)
		if stays and i > WATCH_S * hz:
			break
	var woke: bool = game.flow.big_fight_on()
	t.eq(says + "the Warden sleeps, or its yard wakes it", woke, _map() in YARD_WAKES)
	t.eq(says + "on the Warden's ground no rogue has a bar", barred, 0)
	t.check(says + "nor a blow under way, and none lands", struck == 0 and hits.is_empty(), "%d ticks marked, hits %s" % [struck, hits])
	t.check(says + "and the mark of its blow goes", marked < MARK_GOES_S * hz, "%d ticks" % marked)
	t.check(says + "it flies into no wall", walls <= 2, "%d ticks" % walls)
	t.check(says + "it was there to be watched", last.is_finite())
	t.check(says + "and it is gone", gone_after >= 0.0, "after %.1f s, last seen %.0f m off" % [gone_after, last.distance_to(game.player.shown_position())])
	t.check(says + "but not before the player's eyes", not seen_go, "at %s" % last)
	t.check(says + "on its way it leaves the ball room", closest > 2.0, "%.1f m" % closest)
	t.check(says + "it was not beaten and pays nothing", fallen.is_empty() and game.run.scrap == scrap and not game.ctx.given.taken("rogue"))
	game.ctx.calm = false
	for i in 20:
		await physics_frame
	game.ctx.calm = true
	t.check(says + "beside the Warden it is not met", not is_instance_valid(game.world.rogue))
	if woke:
		game.flow.unseal()
	await _met_again(says, had)


func _what_is_left(rogue: Node3D) -> Dictionary:
	return {"health": snappedf(rogue.hp / rogue.max_hp, 0.001), "phase": rogue.phase, "pieces": rogue.pieces_left() if rogue.has_method("pieces_left") else 0}


# The Warden is announced from far away in some parks. That far from him the rogue goes on fighting.
func _far_from_the_warden(hz: int) -> void:
	var says := "%s %d Hz, the Warden %d m off: " % [_map(), hz, int(FAR_M)]
	var plan: Dictionary = game.world.rogue_plan
	var beacon: Vector3 = game.ctx.terrain.beacon_point(game.run.stage)
	var middle := Vector2(beacon.x, beacon.z)
	if plan.is_empty() or plan.place.has("ends_past_z") or middle.distance_to(plan.at) <= FAR_M:
		return
	var rogue: Node3D = await _wake()
	if not t.check(says + "the rogue is met", is_instance_valid(rogue)):
		return
	_fights(rogue)
	# Where a place says how far it follows, still on its ground: past that it goes home, Warden or not.
	@warning_ignore("unsafe_method_access")
	var ground := float(plan.place.get("lets_go_m", INF)) - BESIDE_M
	var spot: Vector2 = middle + middle.direction_to(plan.at) * maxf(FAR_M, middle.distance_to(plan.at) - ground)
	_put(spot)
	rogue.global_position = game.ctx.terrain.drop_point(spot.x + BESIDE_M, spot.y, rogue.half_height + 0.2)
	for i in hz:
		await physics_frame
	t.check(says + "it stays and fights", is_instance_valid(rogue) and not rogue.leaving and _bar_up())
	rogue.queue_free()
	game.world.rogue = null


func _out_of_a_corner(hz: int) -> void:
	var says := "%s %d Hz, in a corner: " % [_map(), hz]
	var rogue: Node3D = await _wake()
	if not t.check(says + "the rogue is met", is_instance_valid(rogue)):
		return
	_fights(rogue)
	var beacon: Vector3 = game.ctx.terrain.beacon_point(game.run.stage)
	var ball: Vector2 = Vector2(beacon.x, beacon.z) + CORNERS[_map()].ball
	var corner: Vector2 = Vector2(beacon.x, beacon.z) + CORNERS[_map()].rogue
	_put(ball)
	rogue.global_position = game.ctx.terrain.drop_point(corner.x, corner.y, rogue.half_height + 0.2)
	rogue.velocity = Vector3.ZERO
	var ticks := 0
	while is_instance_valid(rogue) and not rogue.is_queued_for_deletion() and ticks < GONE_WITHIN_S * hz:
		var look: Vector3 = rogue.global_position - game.player.shown_position()
		_put(ball, Vector3(look.x, 0.0, look.z).normalized())
		await physics_frame
		ticks += 1
	t.check(says + "it finds a way out", ticks < OUT_OF_CORNER_S * hz, "after %.1f s" % (ticks / float(hz)))
	game.world.rogue = null


# Its place is on another island and no bridge leads there. It goes over the rim, does not come back up, and is gone
# under the net, also when the player looks down after it the whole time.
func _over_the_rim(hz: int) -> void:
	var says := "%s %d Hz, over the rim: " % [_map(), hz]
	var home: Vector2 = game.world.rogue_plan.get("at", Vector2.ZERO)
	var rogue: Node3D = await _wake()
	if not t.check(says + "the rogue is met", is_instance_valid(rogue)):
		return
	_fights(rogue)
	var sky: float = game.ctx.terrain.map().sky_below()
	var beacon: Vector3 = game.ctx.terrain.beacon_point(game.run.stage)
	var rim := Vector2(beacon.x, beacon.z - maxf(55.0, game.ctx.terrain.map().reach_m + 15.0))
	var out: Vector2 = rim.direction_to(home)
	_put(rim)
	while game.ctx.terrain.height(rim.x, rim.y) >= sky and rim.distance_to(home) > 1.0:
		rim += out
	var before := rim - out * BESIDE_M
	rogue.global_position = game.ctx.terrain.drop_point(before.x, before.y, rogue.half_height + 0.2)
	rogue.velocity = Vector3.ZERO
	var looks := Camera3D.new()
	root.add_child(looks)
	looks.global_position = Vector3(rim.x + 3.0, sky + 150.0, rim.y)
	looks.make_current()
	var under := false
	var back := false
	var ticks := 0
	while is_instance_valid(rogue) and not rogue.is_queued_for_deletion() and ticks < GONE_WITHIN_S * hz:
		looks.look_at(rogue.global_position)
		await physics_frame
		ticks += 1
		if is_instance_valid(rogue):
			under = under or rogue.global_position.y < sky
			back = back or (under and rogue.global_position.y >= sky)
	t.check(says + "it goes down and stays down", under and not back)
	t.check(says + "and it is gone, watched or not", ticks < OVER_THE_RIM_S * hz, "after %.1f s" % (ticks / float(hz)))
	game.camera.cam.make_current()
	looks.free()
	game.world.rogue = null


# The rogue stands between the ball and the Warden, right in the ball's way: the ball rolls through and keeps its speed.
func _gives_way(hz: int, kind: String) -> void:
	var says := "%s %d Hz, %s ahead of the ball: " % [_map(), hz, kind]
	game.world.rogue_plan.kind = kind
	var rogue: Node3D = await _wake()
	if not t.check(says + "it is met", is_instance_valid(rogue)):
		return
	_fights(rogue)
	var speeds := []
	var through := true
	for blocked in [true, false]:
		var from: Vector3 = game.ctx.terrain.drop_point(ROLL_FROM.x, ROLL_FROM.y, Tuning.RADIUS + 0.05)
		if blocked:
			rogue.global_position = game.ctx.terrain.drop_point(ROLL_FROM.x, ROLL_FROM.y + AHEAD_M, rogue.half_height + 0.2)
			rogue.velocity = Vector3.ZERO
		elif is_instance_valid(rogue):
			rogue.free()
		game.player.reset_to(from, Vector3.BACK * ROLL_MPS)
		game.camera.snap(Vector3.FORWARD)
		source.hold["move"] = Vector2.ZERO
		var slowest := INF
		var ticks := 0
		while game.player.ball_position().z < ROLL_FROM.y + AHEAD_M + 12.0 and slowest > 2.0 and ticks < ROLL_S * hz:
			await physics_frame
			ticks += 1
			slowest = minf(slowest, game.player.planar_velocity().length())
		speeds.append(slowest)
		through = through and ticks < ROLL_S * hz
	t.check(says + "the ball keeps its speed", through and speeds[0] >= speeds[1] * 0.95, "%.1f m/s at the slowest, %.1f with nobody there" % speeds)
	t.check(says + "and is not hit", hits.is_empty(), str(hits))
	game.world.rogue = null


func _sees(at: Vector3) -> bool:
	var cam: Camera3D = game.camera.cam
	return at.distance_to(game.player.shown_position()) < TOO_SMALL_M and cam.is_position_in_frustum(at) \
		and cam.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, at, Hitscan.WORLD)).is_empty()


func _met_again(says: String, had: Dictionary) -> void:
	var again: Node3D = await _wake()
	if not t.check(says + "back at its place it is met again", is_instance_valid(again)):
		return
	if T.plant_active("--plant-whole"):
		again.hp = again.max_hp
	t.eq(says + "with what it had lost", _what_is_left(again), had)
	again.queue_free()
	game.world.rogue = null


# A Warden struck awake from afar, with the rogue still at its place: it stops there too. Its bar is his. Beaten or not,
# a ball that is back by the rogue finds the same machine in the fight again.
func _warden_wakes(hz: int) -> void:
	var says := "%s %d Hz, the Warden wakes: " % [_map(), hz]
	var rogue: Node3D = await _wake()
	if not t.check(says + "the rogue is met", is_instance_valid(rogue)):
		return
	_fights(rogue)
	game.flow.open_warden_fight()
	for i in 3:
		await physics_frame
	t.check(says + "the rogue goes home and the bar is not its", rogue.leaving and rogue.sent_home and not _bar_up())
	var health: float = rogue.hp
	rogue.take_damage(50.0)
	t.check(says + "it cannot be hurt on its way", rogue.hp == health)
	game.flow.unseal()
	var ticks := 0
	# Its bar waits until the line that says the Warden is beaten is gone.
	while is_instance_valid(rogue) and (rogue.leaving or not _bar_up()) and ticks < hz * 10:
		await physics_frame
		ticks += 1
	t.check(says + "with that over, the same machine fights on at its place", is_instance_valid(rogue) and not rogue.leaving and rogue.hp == health and _bar_up(),
		"%d ticks" % ticks)
