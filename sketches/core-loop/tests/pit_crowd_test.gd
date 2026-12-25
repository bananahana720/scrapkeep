# smoke: timeout=300s (the real Pit, the real crews, headless)
extends SceneTree

# How crowded the Pit's Warden fight gets: with the park's own crews about, no more than TOP machines stay near the hoist
# in any part of the fight, no two red marks lie on one place, and the crews come again once the ball has left.
# `-- keep_crews` plants the fault: the crews are not held back, and the count must turn red.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Fight := preload("res://src/combat/pit_fight.gd")

const TOP := 10
const NEAR := 70.0
const CIRCLE := 48.0
# Where the ball waits for the park's own packs.
const OUTSIDE := 145.0
const PHASE_SECONDS := 20.0
# Crews that stood here when the Warden woke get this long to roll off.
const LEAVE_SECONDS := 6.0
const TOUCH := 0.05

var t := T.new("pit_crowd_test")
var game
var player
var warden
var pit
var turn := 0.0


func _initialize() -> void:
	await _open()
	if t.check("the Pit's Warden rides the hoist", pit != null):
		_mark_gaps()
		var before := await _crews_first()
		t.check("the park's crews are about before the fight", before > 0, "%d" % before)
		await _wake()
		for phase in 3:
			if phase > 0:
				pit.on_chunk_lost(warden, 4 - phase)
			var saw := await _circle(phase)
			t.check("part %d has at most %d machines near the hoist" % [phase + 1, TOP], saw["alive"] <= TOP, str(saw))
			t.eq("part %d never puts two red marks on one place" % [phase + 1], saw["crossed"], 0)
		await _leaves()
	quit(t.verdict())


func _open() -> void:
	seed(1)
	StageLocks.active = false
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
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
	warden = game.flow.warden
	pit = warden.mount_driver.pit if is_instance_valid(warden) and warden.mount_driver != null else null
	if pit != null:
		warden.mount_driver.pit.begin_with_cage(warden, false)


func _mark_gaps() -> void:
	var at: Vector3 = pit.rig.global_position + Vector3(400.0, 0.0, 0.0)
	var ring: Node3D = Telegraph.ring(game, game.ctx.terrain, Telegraph.Threat.Type.INSTANT, at, 5.0)
	var lane: Node3D = Telegraph.lane(game, game.ctx.terrain, Telegraph.Threat.Type.INSTANT, at, Vector3.FORWARD, 20.0, 4.0)
	t.check("a ring tells how far off a point is", ring.gap_to(at) == 0.0 and is_equal_approx(ring.gap_to(at + Vector3.RIGHT * 8.0), 3.0))
	t.check("so does a lane, along its side and past its end", is_equal_approx(lane.gap_to(at + Vector3(5.0, 0.0, -10.0)), 3.0)
		and is_equal_approx(lane.gap_to(at + Vector3.FORWARD * 25.0), 3.0))
	ring.free()
	lane.free()


func _stand(r: float, speed := 0.0) -> void:
	var out := Vector3(cos(turn), 0.0, sin(turn))
	var at: Vector3 = pit.rig.global_position + out * r
	at.y = pit.rig.ground.height(at.x, at.z) + 2.0
	player.reset_to(at, out.cross(Vector3.UP) * speed)


# The park sends its own packs before the ball has gone to the Warden.
func _crews_first() -> int:
	_stand(OUTSIDE)
	for i in roundi(12.0 * Engine.physics_ticks_per_second):
		await physics_frame
	return _crews().size()


func _crews() -> Array:
	return get_nodes_in_group("enemy").filter(func(e): return e.has_meta("pack_seq") and not e.is_dead())


# The ball goes up a ramp, and then rounds the hoist.
func _wake() -> void:
	var asleep: bool = not game.flow.engaged()
	var up: Vector3 = pit.rig.global_position + pit.rig.bearings[1] * CIRCLE
	up.y = pit.rig.ground.height(up.x, up.z) + 1.05
	player.reset_to(up, -pit.rig.bearings[1] * 12.0)
	for i in 4:
		await physics_frame
	t.check("the ball on its way up a ramp wakes the Warden", asleep and game.flow.engaged())
	_stand(CIRCLE, 12.0)
	for i in roundi(LEAVE_SECONDS * Engine.physics_ticks_per_second):
		await physics_frame


func _circle(phase: int) -> Dictionary:
	var saw := {"alive": 0, "marks": 0, "crossed": 0, "kinds": {}}
	for i in roundi(PHASE_SECONDS * Engine.physics_ticks_per_second):
		if i % 360 == 0:
			turn += 1.3
			_stand(CIRCLE, 12.0)
		if "keep_crews" in OS.get_cmdline_user_args():
			game.world.director.paused = false
			game.flow.gate = null
		await physics_frame
		if i % 15 != 0:
			continue
		var kinds := {}
		var alive := 0
		for enemy in get_nodes_in_group("enemy"):
			if enemy == warden or enemy.is_dead() or _off(enemy.global_position) > NEAR:
				continue
			alive += 1
			kinds[enemy.get("kind")] = int(kinds.get(enemy.get("kind"), 0)) + 1
		if alive > saw["alive"]:
			saw["alive"] = alive
			saw["kinds"] = kinds
		var marks := get_nodes_in_group(Telegraph.Threat.GROUP).filter(func(m): return m is Telegraph and not m.is_queued_for_deletion())
		saw["marks"] = maxi(saw["marks"], marks.size())
		saw["crossed"] = maxi(saw["crossed"], _crossed(marks))
	return saw


static func _crossed(marks: Array) -> int:
	var count := 0
	for a in marks:
		for b in marks:
			if a != b and a.shape == Telegraph.Shape.RING and b.gap_to(a.center) < a.radius - TOUCH:
				count += 1
	return count


func _off(at: Vector3) -> float:
	return Vector2(at.x - pit.rig.global_position.x, at.z - pit.rig.global_position.z).length()


func _leaves() -> void:
	t.check("the park sends nobody while the ball is at the hoist", game.world.director.paused)
	_stand(Fight.CREWS_BACK + 20.0)
	for i in 10:
		await physics_frame
	t.check("the crews may come again once the ball has left", not game.world.director.paused)
	_stand(CIRCLE, 12.0)
	for i in 10:
		await physics_frame
	t.check("and stay away again when it comes back", game.world.director.paused)
	warden.queue_free()
	for i in 4:
		await physics_frame
	t.check("the crews come back when the Warden is gone", not game.world.director.paused)
