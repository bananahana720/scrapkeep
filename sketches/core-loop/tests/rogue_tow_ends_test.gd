# smoke: solo timeout=600s
extends SceneTree

# The ball tows the crane into the ground of a sleeping Warden, in every park with ground across the edge, at 60, 90 and 120 Hz.
# At the edge the crane lets go: its rope is off the ball and its bar is gone at once, the ball rolls on as fast as with nobody there and
# is not hit, and the crane is solid again and goes home.
# PLANT --plant-tows-on -> [park_dam 60 Hz: at the edge it lets go]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Hitscan := preload("res://src/combat/hitscan.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const ROLL_MPS := 26.0
const BEHIND_M := 9.0
const BEFORE_M := 24.0
const BEYOND_M := 16.0
const BESIDE_M := 22.0
const WAYS := 48
const FARTHEST_M := 700.0
const TRIES := 12
const LEADS_M := [0.0, 20.0, 40.0, 60.0]
# Bumps of the ground on the ball's way: the flattest ways in are tried first.
const STEP_M := 2.0
const LETS_GO_S := 0.1
const SOLID_S := 4.0
const GONE_S := 60.0

var t := T.new("rogue_tow_ends_test")
var game
var hits := []
var only := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1)
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(1.0e6)
	game.events.player_hit.connect(func(_amount: float, by: String): hits.append(by))
	Engine.max_physics_steps_per_frame = 8
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="):
			only = int(arg.get_slice("=", 1))
	var usual := Engine.physics_ticks_per_second
	for stage in range(1, ParkDefs.PARKS.size() + 1):
		if only != 0 and stage != only:
			continue
		for hz in RATES:
			Engine.physics_ticks_per_second = hz
			await _enter(stage)
			# Aerial parks sit over catch_net with open sky around the Warden's deck, so no ground path crosses the edge.
			if game.ctx.terrain.map().air().has("net_y"):
				break
			await _tows_in(stage, hz)
	Engine.physics_ticks_per_second = usual
	game.free()
	quit(t.verdict())


func _enter(stage: int) -> void:
	game.ctx.calm = true
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in 500:
		await physics_frame
		if i > 5 and game.ctx.terrain.rows_ready(stage) and game.ctx.terrain.is_ready(stage) and game.flow.in_play():
			break
	hits.clear()


# Where the ball starts outside, and which way it rolls in: straight at the Warden, the flattest ground first.
# `lead`: that much farther out, where a Warden's ground reaches farther towards a ball that comes fast.
func _ways_in(lead: float) -> Array:
	var beacon: Vector3 = game.ctx.terrain.beacon_point(game.run.stage)
	var middle := Vector2(beacon.x, beacon.z)
	var rect: Rect2 = game.ctx.terrain.map().play_rect
	var space: PhysicsDirectSpaceState3D = game.player.get_world_3d().direct_space_state
	var ways := []
	for k in WAYS:
		var out := Vector2.from_angle(TAU * k / WAYS)
		var edge := FARTHEST_M
		while edge > 0.0 and not game.flow.on_warden_ground(_point(middle + out * edge)):
			edge -= 1.0
		edge += lead
		if edge < BEYOND_M + 20.0 + lead or not rect.grow(-20.0).has_point(middle + out * (edge + BEFORE_M + BEHIND_M)):
			continue
		var bumps := 0.0
		var before := _point(middle + out * (edge + BEFORE_M + BEHIND_M))
		var rise := 0.0
		var far := edge + BEFORE_M + BEHIND_M
		while far > edge - BEYOND_M - 16.0:
			far -= STEP_M
			var at := _point(middle + out * far)
			var now := (at.y - before.y) / STEP_M
			bumps = maxf(bumps, absf(now) + absf(now - rise))
			for side: float in [-6.0, 0.0, 6.0]:
				var lift := Vector3.UP * 2.0 + Vector3(-out.y, 0.0, out.x) * side
				if not space.intersect_ray(PhysicsRayQueryParameters3D.create(before + lift, at + lift, Hitscan.WORLD)).is_empty():
					bumps += 1.0
			rise = now
			before = at
		ways.append({"bumps": bumps, "from": middle + out * (edge + BEFORE_M), "way": Vector3(-out.x, 0.0, -out.y), "behind": middle + out * (edge + BEFORE_M + BEHIND_M)})
	ways.sort_custom(func(a, b): return a.bumps < b.bumps)
	return ways


func _point(at: Vector2) -> Vector3:
	return game.ctx.terrain.drop_point(at.x, at.y, Tuning.RADIUS + 0.05)


func _start(way: Dictionary) -> void:
	game.player.reset_to(_point(way.from), way.way * ROLL_MPS)
	game.camera.snap(way.way)


func _tows_in(stage: int, hz: int) -> void:
	var says := "%s %d Hz: " % [String(game.ctx.terrain.map().park.map), hz]
	var way := {}
	var free := []
	# The first that a free ball really rolls in on, without a wall or a hop.
	for lead: float in LEADS_M:
		for tried: Dictionary in _ways_in(lead).slice(0, TRIES):
			_start(tried)
			free = []
			var outside := 0
			for i in roundi((BEFORE_M + BEYOND_M) / ROLL_MPS * 1.3 * hz):
				await physics_frame
				free.append(game.player.planar_velocity().length())
				outside += int(not game.flow.on_warden_ground(game.player.ball_position()))
			if outside > hz / 2 and outside < free.size() - hz / 4 and free.min() > ROLL_MPS * 0.5:
				way = tried
				break
		if not way.is_empty():
			break
	if not t.check(says + "there is a way in", not way.is_empty()):
		return
	# Rolling in may have woken the Warden.
	await _enter(stage)
	var plan: Dictionary = game.world.rogue_plan
	plan.kind = "rogue_crane"
	plan.place = {}
	game.player.reset_to(_point(plan.at + Vector2(BESIDE_M, 0.0)))
	game.ctx.calm = false
	for i in 30:
		await physics_frame
		if is_instance_valid(game.world.rogue):
			break
	game.ctx.calm = true
	var rogue: Node3D = game.world.rogue
	if not t.check(says + "the crane is met", is_instance_valid(rogue)):
		return
	rogue.started = true
	_start(way)
	rogue.global_position = game.ctx.terrain.drop_point(way.behind.x, way.behind.y, rogue.half_height + 0.2)
	rogue.velocity = Vector3.ZERO
	rogue.lay_hook(game.player.ball_position())
	rogue.begin_act(rogue.Act.STUCK)
	hits.clear()
	# Its rope swings free at its arm before it leaps off. On the ball it must not be.
	var rope := func() -> bool:
		var drawn := rogue.find_child("RivalRope", true, false) as MeshInstance3D
		return drawn != null and drawn.visible and (drawn.global_transform * drawn.get_aabb()).has_point(game.player.ball_position())
	var towed := 0
	var inside := 0
	var late := {}
	var kept := INF
	for i in free.size():
		await physics_frame
		kept = minf(kept, game.player.planar_velocity().length() / free[i])
		if not game.flow.on_warden_ground(game.player.ball_position()):
			towed += int(rogue.act == rogue.Act.TOW)
			continue
		if T.plant_active("--plant-tows-on") and rogue.leaving:
			rogue.fight_on()
			rogue.begin_act(rogue.Act.TOW)
		inside += 1
		if inside > ceili(LETS_GO_S * hz):
			for held: Array in [["towed", rogue.act == rogue.Act.TOW], ["stays", not rogue.leaving], ["rope", rope.call()],
					["bar", game.hud.boss_plate != null and game.hud.boss_plate.rogue()]]:
				if held[1]:
					late[held[0]] = late.get(held[0], 0) + 1
	t.check(says + "it is towed up to the edge", towed > hz / 3, "%d ticks" % towed)
	t.check(says + "at the edge it lets go", inside > ceili(LETS_GO_S * hz) and late.is_empty(), "%d ticks inside, late: %s" % [inside, late])
	t.check(says + "the ball keeps its speed", kept >= 0.95, "%.3f of the free roll at the least" % kept)
	var solid := -1.0
	var gone := false
	var stops: Vector3 = game.player.ball_position()
	for i in roundi(GONE_S * hz):
		game.player.reset_to(stops)
		await physics_frame
		gone = not is_instance_valid(rogue) or rogue.is_queued_for_deletion()
		if gone:
			break
		if solid < 0.0 and not game.player.exceptions.holding(rogue):
			solid = i / float(hz)
		# A crane that never started leaving cannot walk out of sight; no need to spin the full 60 s wait.
		if not rogue.leaving and i >= roundi(SOLID_S * hz):
			break
	t.check(says + "it is solid again, or gone", gone or (solid >= 0.0 and solid <= SOLID_S), "after %.1f s" % solid)
	t.check(says + "it goes home", gone)
	t.check(says + "and the ball is not hit", hits.is_empty(), str(hits))
	game.world.rogue = null
