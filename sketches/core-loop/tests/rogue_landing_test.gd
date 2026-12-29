# smoke: solo timeout=300s
extends "res://tests/rogue_locked_test.gd"

# The crane comes down with weight. At 60, 90 and 120 Hz, in its fight and on its way home: after a leap it stands for
# 0.4 s before the next one, its tower presses down and its leaf swings, and what it shows of its foot stays within 0.4 m of
# its solid. A ball it comes down on rolls on, and a ball that runs into it in that time hits it.
# PLANT --plant-bounces -> [60 Hz: on its way home it stands after each leap]

const STANDS_S := 0.35
const LANDINGS := 3
const BESIDE_SOLID_M := 0.4
const UNDER_MPS := 20.0
const HEAD := Vector3(0.0, 3.5, 0.0)
# The corners of its foot as drawn, from the middle of the model.
const FOOT := [Vector3(1.93, -3.6, 2.18), Vector3(-1.93, -3.6, 2.18), Vector3(1.93, -3.6, -2.18), Vector3(-1.93, -3.6, -2.18)]


func _initialize() -> void:
	t = T.new("rogue_landing_test")
	super._initialize()


func _goes_home(hz: int, kind: String) -> void:
	if kind != "rogue_crane":
		return
	var says := "%d Hz: " % hz
	game.world.rogue_plan.kind = kind
	var plan: Dictionary = game.world.rogue_plan
	# Wake from the clear landing zone past z=34 (before z=34 holds the gift prop at z=25.5).
	game.player.reset_to(game.ctx.terrain.drop_point(plan.at.x, plan.at.y + 50.0, Tuning.RADIUS + 0.05))
	game.ctx.calm = false
	for i in 30:
		await physics_frame
		if is_instance_valid(game.world.rogue):
			break
	game.ctx.calm = true
	var rogue: Node3D = game.world.rogue
	if not t.check(says + "it is met", is_instance_valid(rogue)):
		return
	rogue.begin_act(rogue.Act.LEAP)
	var fight := await _lands(rogue, "beside")
	t.check(says + "in its fight it comes down and gives", fight.landed and fight.sank > 0.3 and fight.swung > 0.1, str(fight))
	t.check(says + "in its fight its foot is drawn where it is solid", fight.off <= BESIDE_SOLID_M, "%.2f m" % fight.off)
	rogue.begin_act(rogue.Act.LEAP)
	var under := await _lands(rogue, "under")
	t.check(says + "a ball it comes down on rolls on", under.landed and under.kept >= 0.95, "%.2f of its speed" % under.kept)
	rogue.begin_act(rogue.Act.LEAP)
	var ram := await _lands(rogue, "ram")
	t.check(says + "a ball that runs into it while it stands there hits it", ram.landed and ram.hit, str(ram))
	# Far from its place, so that it needs more than one leap, and watched, or it would be gone after the first.
	rogue.global_position = game.ctx.terrain.drop_point(OPEN_GROUND.x, OPEN_GROUND.y, rogue.half_height + 0.1)
	_watches(rogue)
	game.flow.open_warden_fight()
	var stood := []
	for k in LANDINGS:
		var home := await _lands(rogue, "stands")
		if not home.landed:
			break
		stood.append(home.stood)
	t.check(says + "on its way home it stands after each leap", stood.size() >= 1 and stood.min() >= STANDS_S, str(stood))
	if is_instance_valid(rogue):
		rogue.queue_free()
	game.world.rogue = null


func _watches(rogue: Node3D) -> void:
	game.player.reset_to(game.ctx.terrain.drop_point(rogue.global_position.x, rogue.global_position.z + BESIDE_M, Tuning.RADIUS + 0.05))
	game.camera.snap(Vector3.FORWARD)


# Waits for its next landing and watches it stand there. `ball` says what the ball does meanwhile.
func _lands(rogue: Node3D, ball: String) -> Dictionary:
	var out := {"landed": false, "sank": 0.0, "swung": 0.0, "off": 0.0, "kept": INF, "hit": false, "stood": 0.0}
	var flew := false
	var hz := Engine.physics_ticks_per_second
	var put := false
	for i in 8 * hz:
		await physics_frame
		if not is_instance_valid(rogue):
			return out
		flew = flew or rogue.in_flight()
		if ball == "stands" and flew:
			_watches(rogue)
		var ground: float = game.ctx.terrain.height(rogue.global_position.x, rogue.global_position.z)
		if ball == "under" and flew and not put and rogue.velocity.y < 0.0 and rogue.global_position.y - rogue.half_height - ground < 3.0:
			put = true
			game.player.reset_to(game.ctx.terrain.drop_point(rogue.global_position.x, rogue.global_position.z - 2.0, Tuning.RADIUS + 0.05), Vector3.BACK * UNDER_MPS)
		if flew and not rogue.in_flight():
			out.landed = true
			break
	if not out.landed:
		return out
	if ball == "ram":
		var from := rogue.global_position + Vector3(0.0, 0.0, -6.0)
		game.player.reset_to(game.ctx.terrain.drop_point(from.x, from.z, Tuning.RADIUS + 0.05), Vector3.BACK * RAM_MPS)
	var rig := rogue.find_child("Skeleton3D", true, false) as Skeleton3D
	var leaf := rig.find_bone("CraneLeaf")
	var health: float = rogue.hp
	deflected = 0
	for i in 2 * hz:
		if T.plant_active("--plant-bounces"):
			break
		if rogue.in_flight():
			break
		out.stood = i / float(hz)
		if out.stood > 0.8:
			break
		for corner: Vector3 in FOOT:
			var drawn: Vector3 = rig.global_transform * corner
			var gap: float = Footprint.gap(rogue, drawn)
			if ball == "beside":
				out.off = maxf(out.off, gap)
		out.sank = maxf(out.sank, (rogue.global_transform * (HEAD * rogue.site_scale)).y - (rig.global_transform * HEAD).y)
		out.swung = maxf(out.swung, rig.get_bone_pose_rotation(leaf).get_angle())
		if ball == "under" and i < 0.4 * hz:
			out.kept = minf(out.kept, game.player.planar_velocity().length() / UNDER_MPS)
		out.hit = (rogue.hp < health or deflected > 0) and rogue.is_settling() or out.hit
		await physics_frame
		if not is_instance_valid(rogue):
			break
	return out
