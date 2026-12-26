# smoke: fixed-fps=90 timeout=300s args=--table=park
extends "res://tests/support/stay_rig.gd"

# What the hauler of the Sinkhole is worth at the Lamp Warden. Stopped, his high tube stands open in every round, always the
# same one, and the player's pennants hang at its mouth. The plate still calls the near tube beside it in the first round.
# Without the job the first and the last round begin dark. It shows at once, also in the middle of the fight.
# PLANT --plant-shut -> [the job done, 1 left: the high tube is lit without the plate]

const Fight := preload("res://src/combat/caisson_fight.gd")

const SINKHOLE := 4
const JOB := "hauler_bounty"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _start("lamp_help_test")
	var plain := await _fight([], [])
	t.eq("without the job: no pennant", plain.pennants, 0)
	t.eq("without the job: the first and the last round begin dark", [plain.lit[4], plain.lit[1]], [[-1, -1], [-1, -1]])
	t.eq("without the job: they ask for the plate", [plain.job[4], plain.job[1]], ["knock_caisson", "knock_caisson"])
	var won := await _fight([JOB], [])
	t.eq("the job done: four pennants", won.pennants, 4)
	for left in [4, 1]:
		t.eq("the job done, %d left: the high tube is lit without the plate" % left, won.lit[left], [Fight.LONG, -1])
		t.eq("the job done, %d left: the way on is the tube" % left, won.job[left], "ride_tube")
	for left in [3, 2]:
		t.check("the job done, %d left: the high tube is one of the two, as ever" % left, Fight.LONG in won.lit[left] and Fight.LONG in plain.lit[left], str(won.lit[left]))
	t.check("the job done: the plate calls the near tube beside it", won.knocked[0] in [0, 1] and won.knocked[1] == Fight.LONG, str(won.knocked))
	t.check("the job done: the Warden's red keeps off the way to the open tube", won.onward == [Fight.LONG], str(won.onward))
	var late := await _fight([], [JOB])
	t.eq("the job done in the middle of the fight: lit in the last round", late.lit[1], [Fight.LONG, -1])
	t.eq("the job done in the middle of the fight: the pennants hang", late.pennants, 4)
	g.free()
	quit(t.verdict())


func _fight(before: Array, during: Array) -> Dictionary:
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
	var out := {"lit": {}, "job": {}, "knocked": [], "onward": []}
	for left in [4, 3, 2, 1]:
		if left < 4:
			fight.lose(left)
		if left == 3:
			for id in during:
				g.events.activity_done.emit(id, Vector3.ZERO)
		if T.plant_active("--plant-shut"):
			fight.stands_open = false
		await _stay(fight, 1.6)
		out.lit[left] = [fight.lit, fight.alternate]
		out.job[left] = fight.job()
		if left == 4 and not before.is_empty():
			out.onward = fight._onward(g.player.shown_position(), Vector3.ZERO)
			g.player.reset_to(fight.centre + Vector3(8.0, 1.6, 0.0), Vector3(-14.0, 0.0, 0.0))
			await _stay(fight, 1.6, false)
			out.knocked = [fight.lit, fight.alternate]
	out["pennants"] = fight.rig.find_children("Pennant*", "MeshInstance3D", true, false).size()
	return out


# The ball lies in the bowl, off the plate and out of the tubes.
func _stay(fight, seconds: float, placed := true) -> void:
	for i in int(seconds * _hz()):
		if placed:
			g.player.reset_to(g.ctx.terrain.drop_point(fight.centre.x + 24.0, fight.centre.z, 1.5))
		await physics_frame


func _hz() -> int:
	return Engine.physics_ticks_per_second
