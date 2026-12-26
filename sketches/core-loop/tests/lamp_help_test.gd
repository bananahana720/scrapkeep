# smoke: fixed-fps=90 timeout=300s args=--table=park
extends "res://tests/support/stay_rig.gd"

# What the hauler of the Sinkhole is worth at the Lamp Warden. Stopped, the player's pennants hang on his cage, and in the
# first round the blow on the plate brings him down in front of the ball: it only has to roll on to take the first piece.
# Missed, the round goes on with its tube. The other rounds are as ever, and without the job nothing is changed.
# PLANT --plant-held -> [the job done: a ball that rolls on over the plate takes the first piece]

const Fight := preload("res://src/combat/caisson_fight.gd")

const SINKHOLE := 4
const JOB := "hauler_bounty"
const RATES := [60, 90, 120]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _start("lamp_help_test")
	var rate := Engine.physics_ticks_per_second
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		var plain := await _fight([], [], 4)
		t.eq("%d Hz, without the job: no pennant" % hz, plain.flags, 0)
		t.check("%d Hz, without the job: the plate lights a tube and he stays up" % hz, plain.left == 4 and plain.lit >= 0 and plain.job == "ride_tube", str(plain))
		for angle: float in [0.0, 1.9, 4.0]:
			var won := await _fight([JOB], [], 4, angle)
			t.eq("%d Hz, the job done: three pennants on his cage" % hz, won.flags, 3)
			t.check("%d Hz, the job done: a ball that rolls on over the plate takes the first piece" % hz, won.left == 3, str(won))
			t.check("%d Hz, and is not hurt on the way" % hz, won.hurt == 0.0, str(won))
	Engine.physics_ticks_per_second = rate
	var missed := await _fight([JOB], [], 4, 0.0, true)
	t.check("missed: he goes up again and the tube calls", missed.left == 4 and missed.lit >= 0 and missed.job == "ride_tube", str(missed))
	var last := await _fight([JOB], [], 1)
	t.check("in the last round the plate calls its tube as ever", last.left == 1 and last.lit == Fight.LONG and last.job == "ride_tube", str(last))
	var late := await _fight([], [JOB], 4)
	t.check("the job done in the middle of the fight: he drops too", late.left == 3 and late.flags == 3, str(late))
	g.free()
	quit(t.verdict())


# The ball is rolled over the plate and keeps its way, or is put aside as he comes down.
func _fight(before: Array, during: Array, left: int, angle := 0.0, aside := false) -> Dictionary:
	await _enter(SINKHOLE, false)
	for id in before:
		g.events.activity_done.emit(id, Vector3.ZERO)
	g.run.set_max_hp(99999.0)
	var warden = g.flow.warden
	for i in 10 * _hz():
		if warden.mount_driver.caisson != null:
			break
		await physics_frame
	var fight = warden.mount_driver.caisson
	var out := Vector3.BACK.rotated(Vector3.UP, angle)
	var start: Vector3 = g.ctx.terrain.drop_point(fight.centre.x + out.x * 24.0, fight.centre.z + out.z * 24.0, 1.1)
	await _keep(start, 0.5)
	if left < 4:
		fight.lose(left)
	for id in during:
		g.events.activity_done.emit(id, Vector3.ZERO)
	await _keep(start, 1.0)
	if T.plant_active("--plant-held"):
		fight.drops = false
	var hp: float = g.run.hp
	g.player.reset_to(start, -out * 18.0)
	for i in 6 * _hz():
		if aside and fight.flying >= 0:
			g.player.reset_to(start)
		if warden.chunks_left() < left:
			break
		await physics_frame
	return {"left": warden.chunks_left() if left == 4 else left, "lit": fight.lit, "job": fight.job(), "hurt": hp - g.run.hp,
		"flags": fight.cage.find_children("Pennant*", "MeshInstance3D", true, false).size() if is_instance_valid(fight.cage) else -1}


func _keep(at: Vector3, seconds: float) -> void:
	for i in int(seconds * _hz()):
		g.player.reset_to(at)
		await physics_frame


func _hz() -> int:
	return Engine.physics_ticks_per_second
