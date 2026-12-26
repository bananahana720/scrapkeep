# smoke: fixed-fps=90 timeout=300s args=--table=park
extends "res://tests/support/stay_rig.gd"

# What two jobs in the Pit are worth at its Warden. The camp beaten: nobody sits on his skips or pulls his lid shut, so it
# stays open longer, and the player's pennants hang at the empty seats. The relay held: where he takes two slams he slips half of the way down by himself. Both show at once,
# also in the middle of the fight, a run that is continued finds them so, and without the job nothing is changed.

const ContinuedRun := preload("res://tests/support/continued_run.gd")
const Hoist := preload("res://src/combat/pit_hoist.gd")

const PIT := 3


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _start("pit_help_test")
	var plain := await _fight([], [])
	t.check("without a job: machines sit on both skips", plain.seated == [true, true], str(plain))
	t.eq("without a job: no pennant", plain.pennants, 0)
	var camp := await _fight(["enemy_camp"], [])
	t.check("the camp beaten: nobody sits on a skip", camp.seated == [false, false], str(camp))
	t.eq("the camp beaten: two pennants at each skip", camp.pennants, 4)
	t.near("the camp beaten: he hangs as high as ever", camp.hangs, plain.hangs, 0.01)
	t.near("the camp beaten: his lid stays open four seconds longer", camp.open - plain.open, Hoist.UNMANNED, 0.05)
	t.eq("the camp beaten: it takes as many slams as ever", camp.slams, 2)
	var late := await _fight([], ["enemy_camp"])
	t.check("the camp beaten in the middle of the fight: they leave the skips", late.seated == [false, false], str(late))
	var relay := await _fight(["hold_the_relay"], [])
	t.check("the relay held: he hangs where one slam would have brought him", absf(plain.hangs - relay.hangs - Hoist.LIFT / 2.0) < 0.6, str(relay))
	t.near("the relay held: he stays down as long as ever", relay.open, plain.open, 0.05)
	t.eq("without a job it takes two slams", plain.slams, 2)
	t.eq("the relay held: one slam is enough", relay.slams, 1)
	t.check("the relay held: the machines sit there as ever", relay.seated == [true, true])
	t.eq("the relay held: four pennants on his cage", relay.pennants, 4)
	g.free()
	await _continued()
	quit(t.verdict())


# Every slam is worth the least that a slam is. The second piece is gone, so both skips are taken.
func _fight(before: Array, during: Array) -> Dictionary:
	await _enter(PIT, false)
	for id in before:
		g.events.activity_done.emit(id, Vector3.ZERO)
	g.run.set_max_hp(99999.0)
	var warden = g.flow.warden
	var pit = warden.mount_driver.pit
	var at: Vector3 = pit.rig.global_position
	g.player.reset_to(g.ctx.terrain.drop_point(at.x, at.z - 100.0, 1.5))
	await _ticks(10)
	for left in [3, 2]:
		pit.on_chunk_lost(warden, left)
		await _ticks(5)
	for id in during:
		g.events.activity_done.emit(id, Vector3.ZERO)
	await _ticks(4 * _hz())
	var out := {"seated": [pit.guarded(0), pit.guarded(1)], "hangs": pit.hoist.ride(), "open": 0.0, "slams": 0,
		"pennants": pit.rig.find_children("Pennant*", "MeshInstance3D", true, false).size()}
	while not pit.hoist.is_open() and out.slams < 6:
		pit.hoist.strike(0, 0.0, 1.0, false, pit.hoist.slam_speed())
		out.slams += 1
		for tick in 3 * _hz():
			await physics_frame
			out.open = maxf(out.open, pit.hoist.open_left)
			if pit.hoist.is_open():
				break
	return out


# The game is closed after both jobs and started again.
func _continued() -> void:
	var played := ContinuedRun.new(self, "pit_help_test")
	await played.start(PIT)
	for id in ["enemy_camp", "hold_the_relay"]:
		played.game.events.activity_done.emit(id, played.game.player.shown_position())
	# The game writes a run that goes on every two seconds.
	await played.ticks(3 * _hz())
	t.check("the run is continued", await played.again())
	await played.ticks(20)
	var pit = played.game.flow.warden.mount_driver.pit
	t.check("continued: both are still so", played.game.flow.gate.helps_won() == ["no_crew", "he_slips"] and pit.hoist.slips
		and pit.rig.find_children("Pennant*", "MeshInstance3D", true, false).size() == 8)
	played.close()


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _hz() -> int:
	return Engine.physics_ticks_per_second
