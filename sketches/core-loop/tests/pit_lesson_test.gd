# smoke: timeout=200s fixed-fps=60 (the real Pit, the real ball, headless)
extends "res://tests/pit_reads_test.gd"

# The hoist shows once what a blow on the marked skip does: ore drops on it, the lid comes up, the Warden is seen, the
# lid shuts. Never a second time, never after a slam, never near the ball, and it takes nothing from anybody.
# `60`, `90` or `120` after `--` asks at that rate alone.

const Lesson := preload("res://src/combat/pit_lesson.gd")

# A ball that is not on a ramp: metres from the middle, on which side in degrees from north, metres a second across.
const ROUND_ABOUT := [[20.0, 225.0, 0.0], [45.0, 200.0, 0.0], [60.0, 45.0, 0.0], [30.0, 225.0, 24.0], [55.0, 225.0, 24.0]]


func _initialize() -> void:
	t = T.new("pit_lesson_test")
	await _open()
	if t.check("the Pit's Warden rides the hoist", pit != null):
		game.events.world_fact.connect(func(kind: String, _at: Vector3): heard.append(kind))
		var rate := Engine.physics_ticks_per_second
		var parts := OS.get_cmdline_user_args()
		for hz: int in RATES:
			if not parts.is_empty() and not str(hz) in parts:
				continue
			Engine.physics_ticks_per_second = hz
			print("physics steps a second: %d" % Engine.physics_ticks_per_second)
			await _shown_once(hz)
			await _harms_nobody(hz)
			await _not_near(hz)
			await _slam_takes_over(hz)
			await _touch_does_not(hz)
			await _not_after_a_slam(hz)
		Engine.physics_ticks_per_second = rate
	quit(t.verdict())


# A stage of its own, with a hoist that has shown nothing yet and a ball `out_m` out on ramp 0's line.
func _anew(hz: int, out_m: float) -> void:
	await _again(hz)
	player.source.hold = {}
	_put(out_m)
	heard.clear()


func _put(out_m: float, up := 1.05) -> void:
	var out: Vector3 = pit.rig.bearings[0]
	var at: Vector3 = pit.rig.global_position + out * out_m
	at.y = pit.rig.ground.height(at.x, at.z) + up
	player.reset_to(at)
	game.camera.snap(-out)


func _shown_once(hz: int) -> void:
	await _anew(hz, 100.0)
	var hp: float = game.run.hp
	var chunks: int = warden.chunks_left()
	var lifts := 0
	var up := false
	var level := 0.0
	var opened := false
	var whats := {}
	var rings := {}
	var from: Vector3 = player.shown_position()
	var moved := 0.0
	var turned := 0.0
	var look: Vector3 = -game.camera.global_basis.z
	for i in roundi(30.0 * hz):
		await physics_frame
		level += 1.0 / hz if pit.hoist.height >= Hoist.LEVEL - 0.01 else 0.0
		if (pit.hoist.height > 1.0) != up:
			up = not up
			lifts += int(up)
		opened = opened or warden.staggered() or pit.hoist.is_open() or warden.harpoon_anchor
		for mark in pit.targets(warden):
			whats[mark["what"]] = true
			rings[pit.mark_on.held] = true
		if up:
			game.ctx.spawner.strike(warden, "ram", 40.0)
			moved = maxf(moved, player.shown_position().distance_to(from))
			turned = maxf(turned, look.angle_to(-game.camera.global_basis.z))
		else:
			from = player.shown_position()
			look = -game.camera.global_basis.z
	t.eq("it shows it once, at %d Hz" % hz, lifts, 1)
	t.check("the lid stays up long enough to be seen, at %d Hz" % hz, level >= 2.0 and level <= 3.5, "%.1f s" % level)
	t.eq("nothing opens, no piece goes even when struck, and the ball is not hurt, at %d Hz" % hz, [opened, warden.chunks_left(), game.run.hp], [false, chunks, hp])
	t.eq("the mark stays on that one ramp, at %d Hz" % hz, [whats.keys(), rings.keys()], [["skip"], [pit.lesson.skip]])
	t.check("ball and view stay the player's, at %d Hz" % hz, moved < 0.5 and turned < 0.05, "%.2f m, %.3f rad" % [moved, turned])
	t.check("the load is heard as it lands, at %d Hz" % hz, "hoist_struck" in heard)


# Wherever a ball stands or rolls outside the ramps, the load comes down far from it, costs it nothing and wakes nobody.
func _harms_nobody(hz: int) -> void:
	for row: Array in ROUND_ABOUT:
		await _anew(hz, 100.0)
		var out := Vector3.FORWARD.rotated(Vector3.UP, -deg_to_rad(row[1]))
		var across: Vector3 = out.cross(Vector3.UP)
		var from: Vector3 = pit.rig.global_position + out * row[0] - across * row[2]
		from.y = pit.rig.ground.height(from.x, from.z) + 1.05
		player.reset_to(from, across * row[2])
		var hp: float = game.run.hp
		var nearest := INF
		var came := false
		var woke := false
		for i in roundi(9.0 * hz):
			var fell: bool = pit.lesson.stage == Lesson.Stage.FALLS
			await physics_frame
			woke = woke or pit.awake()
			if fell and pit.lesson.stage == Lesson.Stage.SHOWS:
				came = true
				nearest = (player.shown_position() - pit.rig.skip_mark(pit.lesson.skip)).slide(Vector3.UP).length()
		var id := "a ball %.0f m from the middle at %.0f m/s, at %d Hz" % [row[0], row[2], hz]
		t.check("%s: the load comes down away from it" % id, came and nearest >= Lesson.CLEAR, "came %s, %.1f m" % [came, nearest])
		t.eq("%s: it costs it nothing and wakes nobody" % id, [game.run.hp >= hp, pit.ore.hits, woke], [true, 0, false])


# A ball under it makes it wait. Gone far enough, it comes.
func _not_near(hz: int) -> void:
	await _anew(hz, 33.0)
	var early := false
	for i in roundi(6.0 * hz):
		_put(33.0)
		await physics_frame
		early = early or pit.lesson.busy()
	_put(100.0)
	var came := false
	for i in roundi(2.0 * hz):
		await physics_frame
		came = came or pit.lesson.busy()
	t.eq("no ore drops while the ball is on the skip, and it does once it is away, at %d Hz" % hz, [early, came], [false, true])
	var at := Vector3.ZERO
	t.eq("a fast ball needs more room than a slow one", [Lesson.clear_of(at, Vector3(20, 0, 0), 0.0), Lesson.clear_of(at, Vector3(20, 0, 0), 20.0), Lesson.clear_of(at, Vector3(14, 0, 0), 0.0)], [true, false, false])


func _raised_by_ore(hz: int) -> bool:
	await _anew(hz, 100.0)
	for i in roundi(6.0 * hz):
		await physics_frame
		if pit.hoist.height > 2.0:
			return true
	return false


func _slam_takes_over(hz: int) -> void:
	var raised := await _raised_by_ore(hz)
	_put(40.0, 6.0)
	var opened := false
	for i in roundi(2.5 * hz):
		player.source.hold = {"brake_held": true}
		await physics_frame
		opened = opened or warden.staggered()
	t.eq("a slam while it is shown opens it in earnest, at %d Hz" % hz, [raised, opened], [true, true])


func _touch_does_not(hz: int) -> void:
	var raised := await _raised_by_ore(hz)
	_put(34.0, 3.0)
	var opened := false
	for i in roundi(4.0 * hz):
		player.source.hold = {}
		await physics_frame
		opened = opened or warden.staggered()
	t.eq("a mere touch while it is shown does not, at %d Hz" % hz, [raised, opened], [true, false])


func _not_after_a_slam(hz: int) -> void:
	await _anew(hz, 40.0)
	_put(40.0, 6.0)
	for i in roundi(1.5 * hz):
		player.source.hold = {"brake_held": true}
		await physics_frame
	player.source.hold = {}
	_put(100.0)
	var came := false
	for i in roundi(20.0 * hz):
		await physics_frame
		came = came or pit.lesson.busy()
	t.eq("whoever has slammed is shown nothing, at %d Hz" % hz, [pit.slams > 0, came], [true, false])
