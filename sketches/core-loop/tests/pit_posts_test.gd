# smoke: timeout=300s fixed-fps=90 (the real Pit, the real ball, headless)
extends SceneTree

# Throws the ball at each upright of the hoist's gates, head-on and to both sides of the middle, on its way in, on its way
# out, askew and across the lane, at every tick rate. A run-up is worth its speed here, so a post never takes it: the ball
# keeps SPEED_KEPT of what the same throw keeps where no post stands. The post swings out of its way instead, so the two
# are never drawn in one another, and stands upright again after.
# `60`, `90` or `120` after `--` runs that rate alone.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Rig := preload("res://src/combat/pit_hoist_rig.gd")

const RATES := [60, 90, 120]
const SPEEDS := [17.0, 24.0, 31.0]
# Metres between the ball's path and the middle of the post. They touch inside 1.6.
const BESIDE := [-1.2, -0.6, 0.0, 0.6, 1.2]
# The ball's heading, as shares of the way in and of the way across.
const HEADINGS := {"in": Vector2(1.0, 0.0), "out": Vector2(-1.0, 0.0), "askew": Vector2(0.87, 0.5), "across": Vector2(0.0, 1.0)}
const RUN_UP := 5.0
const BEHIND := 4.0
# Over the bank and clear of the bar. The way out climbs to the crest, so a ball that is to pass the post and not land
# on the lane behind it goes higher.
const UP := {"in": 6.5, "out": 10.5, "askew": 6.5, "across": 6.5}
# The same throw this far over the bar meets nothing.
const FREE := 12.0
const SPEED_KEPT := 0.98
# A ball and a post that touch.
const TOUCHING := 1.05 + Rig.BAIL_THICK
const BACK_SECONDS := 4.0

var t := T.new("pit_posts_test")
var game
var player
var rig
var closest := INF


func _initialize() -> void:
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
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(3, Vector3.ZERO, false)
	for i in 2000:
		await physics_frame
		if i > 40 and game.ctx.terrain.is_ready(3):
			break
	game.run.set_max_hp(99999.0)
	var warden = game.flow.warden
	rig = warden.mount_driver.pit.rig if is_instance_valid(warden) and warden.mount_driver != null else null
	if rig != null:
		warden.mount_driver.pit.begin_with_cage(warden, false)
	if t.check("the Pit stands its hoist", rig != null):
		var parts := OS.get_cmdline_user_args()
		var rate := Engine.physics_ticks_per_second
		for hz: int in RATES:
			if parts.is_empty() or str(hz) in parts:
				Engine.physics_ticks_per_second = hz
				await _posts(hz)
		Engine.physics_ticks_per_second = rate
	quit(t.verdict())


func _posts(hz: int) -> void:
	for speed: float in SPEEDS:
		var worst := {}
		var slowed := []
		var through := []
		for skip in rig.bearings.size():
			for hand in [-1.0, 1.0]:
				for heading: String in HEADINGS:
					var free: float = await _throw(skip, hand, heading, speed, 0.0, FREE)
					for beside: float in BESIDE:
						var kept: float = await _throw(skip, hand, heading, speed, beside, 0.0) / maxf(free, 0.1)
						if closest < TOUCHING - 0.05:
							through.append("skip %d post %+.0f %s %+.1f m: %.2f m" % [skip, hand, heading, beside, closest])
						worst[heading] = minf(worst.get(heading, INF), kept)
						if kept < SPEED_KEPT:
							slowed.append("skip %d post %+.0f %s %+.1f m: %.2f" % [skip, hand, heading, beside, kept])
		print("POSTS %d Hz %.0f m/s keeps at worst %s" % [hz, speed, worst])
		t.check("a post takes no speed from a ball at %.0f m/s, at %d Hz" % [speed, hz], slowed.is_empty(),
			"%d of %d throws slowed: %s" % [slowed.size(), rig.bearings.size() * 2 * HEADINGS.size() * BESIDE.size(), "; ".join(PackedStringArray(slowed.slice(0, 6)))])
		t.check("and swings out of its way at %.0f m/s, at %d Hz" % [speed, hz], through.is_empty(), "%d times drawn in one another: %s" % [through.size(), "; ".join(PackedStringArray(through.slice(0, 6)))])
	for i in roundi(BACK_SECONDS * hz):
		await physics_frame
	t.check("the posts hang straight again, at %d Hz" % hz, rig.posts_lean() < 0.02, "%.3f" % rig.posts_lean())


# The speed along its own path that a ball still has BEHIND the post.
func _throw(skip: int, hand: float, heading: String, speed: float, beside: float, higher: float) -> float:
	var out: Vector3 = rig.bearings[skip]
	var side: Vector3 = out.cross(Vector3.UP)
	var way: Vector3 = (-out * HEADINGS[heading].x + side * HEADINGS[heading].y).normalized()
	var post: Vector3 = rig.global_position + out * Rig.BAIL_R + side * Rig.BAIL_OFF * hand
	post.y = rig.global_position.y + rig.dish_depth + rig.profile(Rig.BAIL_R) + UP[heading] + higher
	player.source.hold = {}
	player.reset_to(post - way * RUN_UP + way.cross(Vector3.UP) * beside, way * speed)
	game.camera.snap(way)
	closest = INF
	var hz := Engine.physics_ticks_per_second
	for i in roundi((RUN_UP + BEHIND) / speed * hz * 1.5):
		await physics_frame
		closest = minf(closest, rig.post_gap(player.shown_position()))
		if (player.shown_position() - post).dot(way) >= BEHIND:
			break
	return maxf(0.0, player.body().linear_velocity.dot(way))
