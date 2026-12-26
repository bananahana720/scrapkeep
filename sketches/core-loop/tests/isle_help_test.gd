# smoke: fixed-fps=90 timeout=300s args=--table=park
extends "res://tests/support/stay_rig.gd"

# What the relay of the Islands is worth at its Warden. Held, one of his ropes is cut half through and wears the player's
# pennants. In the second round he throws that rope first, it snaps, and he comes down without a climb. The other two rounds
# are as ever, and without the job no rope snaps. A ball that has cut the frayed rope itself finds another one frayed.

const Islands := preload("res://src/combat/warden_islands.gd")

const ISLANDS := 5
const JOB := "hold_the_relay"
# Longer than any two blows are apart.
const WAIT_S := 14.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _start("isle_help_test")
	var plain := await _fight([], [], 0)
	t.eq("without the job: no pennant", plain.flags, 0)
	t.check("without the job: no rope snaps by itself", plain.cuts == [1, 1] and plain.plucks > 0, str(plain))
	var held := await _fight([JOB], [], 0)
	t.eq("the relay held: six pennants on a rope he still has", [held.flags, held.frayed], [6, 2])
	t.check("the relay held: the rope he throws in the second round snaps", held.cuts == [1, 2], str(held))
	t.eq("the relay held: it is the first one he throws", held.plucks, 1)
	t.check("the relay held: then he comes down and can be rammed", held.stood, str(held))
	t.eq("the relay held: no rope of the third round is frayed", [held.frayed_after, held.flags_after], [-1, 0])
	t.eq("the relay held: the job is told as a rope to cut or a Warden to ram, nothing new", held.jobs, plain.jobs)
	var own := await _fight([JOB], [], 2)
	t.check("the player cut the frayed one: another is frayed and snaps", own.frayed == 1 and own.cuts == [1, 2], str(own))
	var late := await _fight([], [JOB], 0)
	t.check("the relay held in the middle of the fight: the rope snaps too", late.cuts == [1, 2] and late.flags == 6, str(late))
	g.free()
	quit(t.verdict())


# The first rope is cut and the Warden struck by the test. Then the ball lies in the bowl.
func _fight(before: Array, during: Array, first: int) -> Dictionary:
	await _enter(ISLANDS, false)
	for i in 10 * _hz():
		if g.ctx.terrain.is_ready(ISLANDS) and g.flow.warden.mount_driver is Islands:
			break
		await physics_frame
	for id in before:
		g.events.activity_done.emit(id, Vector3.ZERO)
	g.run.set_max_hp(99999.0)
	var warden = g.flow.warden
	var fight = warden.mount_driver
	await _lie(0.2)
	fight.cut(warden, first, fight.rope_middle(first, 84.0), Vector3(0.0, 0.0, 24.0))
	fight.hits = 1
	for id in during:
		g.events.activity_done.emit(id, Vector3.ZERO)
	await _lie(0.2)
	var out := {"frayed": fight.frayed(), "flags": _flags(fight), "cuts": [fight.cuts()], "plucks": 0, "stood": false, "jobs": fight.plate_reading(warden).job}
	for i in int(WAIT_S * _hz()):
		await _lie(0.0)
		if fight.cuts() > 1:
			break
	out.plucks = fight.plucks
	out.cuts.append(fight.cuts())
	for i in 6 * _hz():
		if fight.stands_ready():
			out.stood = true
			break
		await _lie(0.0)
	out["frayed_after"] = fight.frayed()
	out["flags_after"] = _flags(fight)
	return out


func _flags(fight) -> int:
	return fight.view().find_children("Pennant*", "MeshInstance3D", true, false).filter(func(node): return node.visible).size()


# The ball lies on the floor of the bowl, one tick or so many seconds. It is put there once.
func _lie(seconds: float) -> void:
	for i in maxi(1, int(seconds * _hz())):
		if g.player.shown_position().distance_to(Islands.CENTRE) > 90.0:
			g.player.reset_to(g.ctx.terrain.drop_point(20.0, Islands.CENTRE.z, 1.3))
		await physics_frame


func _hz() -> int:
	return Engine.physics_ticks_per_second
