# smoke: timeout=600s fixed-fps=60 (the real Pit, the real ball, headless)
extends SceneTree

# The Hoist Warden's solid body and the skips never jump: from the first step he stands there, through his whole fight,
# after a hard blow, a kill from any height, a pause and a retry, no step is longer than the machine's own speed gives.
# A solid that is put somewhere in one step hits what lies on its way with all of that speed, so he is not solid yet
# while he is put in his place. And he stops over a ball that lies under him, which stays where it is.
# `60`, `90` or `120` after `--` runs that rate alone.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Hoist := preload("res://src/combat/pit_hoist.gd")
const Fight := preload("res://src/combat/pit_fight.gd")

const RATES := [60, 90, 120]
# What a player can see come and get away from, in metres a second. Not read from the machine: it must keep to them.
const DOWN := 20.0
const UP := 30.0
const SKIP := 20.0
const SLACK := 0.01
const REST := 1.05
const HARD := 120.0

var t := T.new("pit_body_step_test")
var game
var player
var warden
var pit
var at := {}
# The longest step of each part so far, as a share of what it may be, and where it was.
var worst := {}
var struck := 0.0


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
	var parts := OS.get_cmdline_user_args()
	var rate := Engine.physics_ticks_per_second
	for hz: int in RATES:
		if parts.is_empty() or str(hz) in parts:
			Engine.physics_ticks_per_second = hz
			await _whole_fight(hz)
			await _killed_early(hz)
			await _hard_blow(hz)
			await _ball_under(hz)
	Engine.physics_ticks_per_second = rate
	game.free()
	quit(t.verdict())


func _stage(retry := false) -> bool:
	at = {}
	if retry:
		game.flow.retry_stage()
	else:
		game.flow.enter_stage(3, Vector3.ZERO, false)
	pit = null
	for i in 2000:
		await _step()
		if i > 40 and pit != null and game.ctx.terrain.is_ready(3):
			break
	game.run.set_max_hp(99999.0)
	if t.check("he hangs in the player's Pit", pit != null and pit.cage_first):
		pit.wake(warden)
		_put(110.0)
		return true
	return false


# On the way in, or under him with 0.
func _put(out: float) -> void:
	var spot: Vector3 = pit.rig.global_position + pit.rig.bearings[0] * out
	if out > 0.0:
		spot.y = pit.rig.ground.height(spot.x, spot.z)
	player.reset_to(spot + Vector3.UP * REST, Vector3.ZERO)


func _step() -> void:
	await physics_frame
	var now := {}
	var w = game.flow.warden
	if is_instance_valid(w) and not w.is_dead():
		if w != warden:
			at = {}
		warden = w
		pit = w.mount_driver.pit if w.mount_driver != null else null
		if w.collision_layer != 0:
			now["he"] = w.global_position
			struck = maxf(struck, PhysicsServer3D.body_get_state(w.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY).length())
	if pit != null and is_instance_valid(pit.rig):
		for i in pit.rig.skips.size():
			now["skip %d" % i] = pit.rig.skips[i].global_transform * (pit.rig.bearings[i] * 40.0)
	for part: String in now:
		if at.has(part):
			var way: Vector3 = now[part] - at[part]
			var may := SKIP if part != "he" else (DOWN if way.y < 0.0 else UP)
			var share := way.length() * Engine.physics_ticks_per_second / may
			if share > worst.get(part, [0.0])[0]:
				worst[part] = [share, "%.2f m in one step, %.1f m/s, %s, phase %d" % [way.length(), way.length() * Engine.physics_ticks_per_second,
					"down" if way.y < 0.0 else "up", pit.hoist.phase]]
	at = now


func _run(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await _step()


func _judge(what: String, hz: int) -> void:
	for part: String in worst:
		t.check("[%s, %d Hz] %s moves no faster than it may" % [what, hz, part], worst[part][0] <= 1.0 + SLACK, worst[part][1])
		print("STEP %s, %d Hz, %s: %s" % [what, hz, part, worst[part][1]])
	t.check("[%s, %d Hz] nothing would be struck by a solid that was put somewhere" % [what, hz], struck <= UP * (1.0 + SLACK), "%.0f m/s" % struck)
	worst = {}
	struck = 0.0


func _state() -> String:
	return "phase %d, height %.1f, speed %.1f, %.1f m up, blocked %s" % [pit.hoist.phase, pit.hoist.height, pit.hoist.speed, pit.hoist.ride(), pit.hoist.blocked]


func _slam() -> void:
	game.events.slammed.emit(pit.rig.skip_mark(maxi(0, pit.mark_on.held)), 1.0, 1.0)


func _whole_fight(hz: int) -> void:
	if not await _stage():
		return
	t.check("[%d Hz] he is solid once he hangs there" % hz, warden.get_collision_layer_value(3))
	pit.lesson.end()
	warden.lose_piece()
	await _run(3.0)
	for left in [2, 1]:
		var came := false
		for i in 9 * hz:
			if i % hz == 0 and left == 2:
				_slam()
			elif i % hz == 0:
				pit.hoist.strike(0, 0.0, 1.0, false, pit.hoist.slam_speed())
			await _step()
			came = came or pit.hoist.is_open()
			if came:
				break
		t.check("[%d Hz] blows open him with %d left" % [hz, left + 1], came)
		paused = true
		for i in 20:
			await process_frame
		paused = false
		await _run(0.5)
		warden.lose_piece()
		await _run(3.0)
	t.check("[%d Hz] his rope is gone" % hz, pit.hoist.hanging())
	for i in Hoist.PROP_CHIPS:
		pit.hoist.hit_prop(1.0, 1.0)
		await _run(1.0)
	await _run(4.0)
	t.check("[%d Hz] he lies beaten where he was thrown" % hz, pit.hoist.settled())
	_judge("the whole fight", hz)


func _killed_early(hz: int) -> void:
	for left in [4, 3]:
		if not await _stage(left == 3):
			return
		if left == 3:
			warden.lose_piece()
			await _run(2.0)
		pit.hoist.lose_chunk(0)
		for i in 5 * hz:
			if pit.hoist.settled():
				break
			await _step()
		var from_shaft: float = (warden.global_position - pit.rig.hole()).slide(Vector3.UP).length()
		t.check("[%d Hz] with %d left he ends clear of his shaft, and nothing can run into him" % [hz, left],
			pit.hoist.settled() and from_shaft > pit.rig.DECK_RADIUS and warden.collision_layer == 0, "%s, %.1f m from it" % [_state(), from_shaft])
		_judge("killed with %d left" % left, hz)


func _hard_blow(hz: int) -> void:
	if not await _stage():
		return
	pit.lesson.end()
	warden.lose_piece()
	await _run(2.0)
	pit.hoist.strike(0, HARD, 6.0)
	await _run(1.5)
	t.check("[%d Hz] the hardest blow opens him, and not before he is there" % hz, pit.hoist.is_open() and absf(pit.hoist.ride() - Hoist.LEVEL) < 0.1, _state())
	_judge("the hardest blow", hz)


func _ball_under(hz: int) -> void:
	if not await _stage():
		return
	pit.lesson.end()
	warden.lose_piece()
	await _run(2.0)
	_put(0.0)
	await _run(1.0)
	var lay: Vector3 = player.shown_position()
	var gap := INF
	pit.hoist.strike(0, HARD, 6.0)
	for i in 3 * hz:
		await _step()
		gap = minf(gap, warden.global_position.y - warden.HALF_HEIGHT - player.shown_position().y - 1.0)
	var moved: float = player.shown_position().distance_to(lay)
	t.check("[%d Hz] he stops over a ball under him" % hz, gap > 0.0 and gap < 2.0, "%.2f m" % gap)
	t.check("[%d Hz] and leaves it where it lies" % hz, moved < 0.1, "%.2f m" % moved)
	_put(110.0)
	await _run(1.5)
	t.check("[%d Hz] and comes down when it is gone" % hz, pit.hoist.is_open(), "%.1f m up" % pit.hoist.ride())
	_judge("a ball under him", hz)
